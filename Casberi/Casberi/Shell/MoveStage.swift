import SwiftUI
import UIKit

/// **NOTHING MOVES BETWEEN MOVE AND ITS CARDS.** Send's and Swap's page is a
/// sheet, and building it takes the main thread up to a second the first
/// time. The screen you pressed is held as a picture over the sheet until
/// the page under it is drawn, then let go: the place cards are on the same
/// points in both (`MovePlaceCards`), so they hold still and only what
/// differs changes. Back does the same the other way.
@MainActor @Observable final class MoveStage {
    static let shared = MoveStage()

    private(set) var held: UIImage?
    @ObservationIgnored private var turn = 0

    /// Back's picture, on the window itself: the sheet goes in one frame, and
    /// one that waited for the shell to draw it let Home through first.
    @ObservationIgnored private var cover: UIView?

    /// `leaving`: the sheet is about to go, not to come. `way`: how the cards
    /// go; a turn is one page's own, with nothing raised or put away.
    func hold(leaving: Bool = false, way: CardTravel.Way = .across) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.keyWindow else { return }
        turn += 1
        let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
        cover?.removeFromSuperview()
        if leaving || way == .turn {
            let view = UIImageView(image: picture)
            view.frame = window.bounds
            window.addSubview(view)
            cover = view
        } else {
            held = picture
        }
        CardTravel.shared.leave(window, picture: picture, way: way)
        let mine = turn
        // Never left up, whatever became of the page.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            if turn == mine { release() }
        }
    }

    func release() {
        guard held != nil || cover != nil else { return }
        turn += 1
        let cover = cover
        self.cover = nil
        let travels = CardTravel.shared.arrive {
            self.held = nil
            cover?.removeFromSuperview()
        }
        if travels { return }
        withAnimation(DS.Motion.handOver) { held = nil }
        UIView.animate(withDuration: 0.12, animations: { cover?.alpha = 0 }, completion: { _ in cover?.removeFromSuperview() })
    }
}

/// The held screen, laid on the window's own points wherever this stands.
struct MoveStageHeld: View {
    var body: some View {
        ZStack {
            if let image = MoveStage.shared.held {
                MoveStagePicture(image: image).transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MoveStagePicture: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> Holder { Holder(image) }
    func updateUIView(_ view: Holder, context: Context) { view.picture.image = image }

    final class Holder: UIView {
        let picture: UIImageView
        init(_ image: UIImage) {
            picture = UIImageView(image: image)
            super.init(frame: .zero)
            clipsToBounds = true
            isUserInteractionEnabled = false
            addSubview(picture)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let window else { return }
            picture.frame = convert(window.bounds, from: nil)
        }
    }
}
