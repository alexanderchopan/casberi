import SwiftUI
import UIKit

/// **HOME'S CARDS BECOME SEND'S.** Home and a verb's page both show your money
/// as cards on the same edges, and one set faded into the other. Now each card
/// goes to where the page's card stands and turns into it on the way, a card
/// more coming out from under the last; back, they return. Where the two sets
/// are the same (Home on Private) nothing has anywhere to go, and they hold.
///
/// The page is drawn and live under all of it: what moves is cut from two
/// pictures, the screen left (`MoveStage`) and the page, and Core Animation
/// carries it. Reduce Motion and an iPad keep the plain hand-over.
@MainActor
final class CardTravel {
    static let shared = CardTravel()

    enum Kind { case card, chip }

    private let cards = NSHashTable<Mark>.weakObjects()
    private let chips = NSHashTable<Mark>.weakObjects()
    private var left: Scene?
    private weak var flying: UIView?

    private static let time: TimeInterval = 0.42
    private var on: Bool { !DS.isPad && !UIAccessibility.isReduceMotionEnabled }

    // MARK: The cards

    /// A screen as it was drawn, and where its cards stood, top first.
    private struct Scene {
        let picture: UIImage
        let cards: [CGRect]
    }

    /// The screen being left, as `MoveStage` pictured it.
    func leave(_ window: UIWindow, picture: UIImage) {
        left = on ? Scene(picture: picture, cards: standing(in: window)) : nil
    }

    /// The page under the held picture is drawn. True when the cards travel;
    /// `uncover` then lets the held picture go at once, behind this one.
    func arrive(uncover: @escaping () -> Void) -> Bool {
        guard on, let left, left.cards.count > 0, let window = Self.window else { self.left = nil; return false }
        self.left = nil
        flying?.removeFromSuperview()
        let stage = UIView(frame: window.bounds)
        stage.isUserInteractionEnabled = false
        stage.accessibilityElementsHidden = true
        stage.addSubview(UIImageView(image: left.picture))
        window.addSubview(stage)
        flying = stage
        uncover()
        Task { @MainActor in
            // The held picture goes in the pass after this one, and the page's
            // list may be a few frames behind the page.
            var now: [CGRect] = []
            for _ in 0..<12 {
                try? await Task.sleep(for: .milliseconds(16))
                let next = standing(in: window)
                if !next.isEmpty, next == now { break }
                now = next
            }
            guard flying === stage else { return }
            guard !now.isEmpty else { Self.fade(stage); return }
            let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                for view in window.subviews where view !== stage {
                    view.drawHierarchy(in: view.frame, afterScreenUpdates: false)
                }
            }
            travel(from: left, to: Scene(picture: picture, cards: now), on: stage)
        }
        return true
    }

    private func travel(from: Scene, to: Scene, on stage: UIView) {
        stage.subviews.forEach { $0.removeFromSuperview() }
        // What is not a card lets go to the live page, whose own lines may
        // still be arriving; only its cards are covered until these land.
        let page = to.cards.first.map { Self.colour(to.picture, at: CGPoint(x: 2, y: $0.midY)) }
        for card in to.cards {
            let cover = UIView(frame: card.insetBy(dx: -2, dy: -2))
            cover.backgroundColor = page
            stage.addSubview(cover)
        }
        let was = UIImageView(image: Self.without(from.cards, from.picture))
        stage.addSubview(was)

        let shared = min(from.cards.count, to.cards.count)
        let all = max(from.cards.count, to.cards.count)
        // One the page has and Home has not comes out from under the last that
        // has a partner. One the page has no place for stays on top, as it
        // lay, and is gone before it lands.
        let more = Array(shared..<all)
        for i in to.cards.count > shared ? more + Array(0..<shared) : Array(0..<all) {
            let start = from.cards[min(i, from.cards.count - 1)], end = to.cards[min(i, to.cards.count - 1)]
            let slab = UIView(frame: start)
            slab.clipsToBounds = true
            slab.layer.cornerRadius = DS.Radius.card
            slab.layer.cornerCurve = .continuous
            let foot = i + 1 < to.cards.count && to.cards[i + 1].minY < end.maxY
            slab.layer.maskedCorners = foot ? [.layerMinXMinYCorner, .layerMaxXMinYCorner]
                : [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            if i < from.cards.count { slab.addSubview(Self.face(start, under: from.cards[(i + 1)...].first, from.picture)) }
            var turned: UIView?
            if i < to.cards.count {
                let face = Self.face(end, under: to.cards[(i + 1)...].first, to.picture)
                face.alpha = i < from.cards.count ? 0 : 1
                slab.addSubview(face)
                turned = face
            }
            stage.addSubview(slab)
            // Quick, so two cards' words are not read at once.
            UIView.animate(withDuration: 0.14, delay: 0.08, options: .curveEaseInOut) { turned?.alpha = 1 }
            if turned == nil { UIView.animate(withDuration: 0.14, delay: 0.04) { slab.alpha = 0 } }
            UIView.animate(withDuration: Self.time, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0) { slab.frame = end }
        }
        UIView.animate(withDuration: 0.2, animations: { was.alpha = 0 })
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.time))
            Self.fade(stage, over: 0.08)
        }
    }

    /// A card's face at its own size, on its own colour past its foot, so a
    /// card that grows never shows an edge.
    private static func face(_ rect: CGRect, under next: CGRect?, _ picture: UIImage) -> UIView {
        // As far as the card over it: a slab that grew showed that one's top.
        var seen = rect
        if let next { seen.size.height = min(rect.height, next.minY - rect.minY) }
        let view = UIView(frame: CGRect(x: 0, y: 0, width: rect.width, height: UIScreen.main.bounds.height))
        view.backgroundColor = colour(picture, at: CGPoint(x: rect.minX + DS.Space.s2, y: rect.minY + min(rect.height, DS.Radius.card * 2) / 2 + DS.Space.s2))
        view.addSubview(UIImageView(image: cut(seen, picture)))
        return view
    }

    private static func cut(_ rect: CGRect, _ picture: UIImage) -> UIImage {
        UIGraphicsImageRenderer(size: rect.size).image { _ in picture.draw(at: CGPoint(x: -rect.minX, y: -rect.minY)) }
    }

    private static func without(_ cards: [CGRect], _ picture: UIImage) -> UIImage {
        guard let first = cards.first else { return picture }
        let page = colour(picture, at: CGPoint(x: 2, y: first.midY))
        return UIGraphicsImageRenderer(size: picture.size).image { context in
            picture.draw(at: .zero)
            page.setFill()
            // Its lit edge stands a hair outside it.
            cards.forEach { context.fill($0.insetBy(dx: -2, dy: -2)) }
        }
    }

    private static func colour(_ picture: UIImage, at point: CGPoint) -> UIColor {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let image = picture.cgImage?.cropping(to: CGRect(x: (point.x * picture.scale).rounded(), y: (point.y * picture.scale).rounded(), width: 1, height: 1)),
              let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .black }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
    }

    /// The cards on the screen in front, each to where the next lies over it,
    /// and clear of what floats at the foot.
    private func standing(in window: UIWindow) -> [CGRect] {
        var top = window.rootViewController
        while let over = top?.presentedViewController, !over.isBeingDismissed { top = over }
        let presented = top !== window.rootViewController
        guard let front = top?.view else { return [] }
        let clear = window.bounds.inset(by: UIEdgeInsets(top: window.safeAreaInsets.top, left: 0,
                                                        bottom: window.safeAreaInsets.bottom + DS.Hit.min * 1.5, right: 0))
        let found = cards.allObjects.filter { $0.window === window && (!presented || $0.isDescendant(of: front)) }
            .map { $0.convert($0.bounds, to: window) }
            .filter { $0.height > DS.Radius.card && $0.width > window.bounds.width / 2 && $0.intersects(clear) }
            .map { $0.intersection(clear) }
            .sorted { $0.minY < $1.minY }
        return found.enumerated().map { i, card in
            guard i + 1 < found.count, found[i + 1].minY < card.maxY else { return card }
            var seen = card
            seen.size.height = min(card.maxY, found[i + 1].minY + DS.Radius.card) - card.minY
            return seen
        }
    }

    // MARK: The pick

    /// What you picked goes up into the line it answers. Asked before the pick
    /// is made, while its row and the open line both stand.
    func pick(_ row: Mark?) {
        guard on, let row, let window = row.window,
              let chip = chips.allObjects.first(where: { $0.open && $0.window === window }) else { return }
        let inset = DS.Space.s3
        let from = row.convert(row.bounds, to: window).insetBy(dx: -inset, dy: 0)
        let stood = chip.convert(chip.bounds, to: window)
        guard from.height > 0, stood.height > 0,
              let slab = window.resizableSnapshotView(from: from, afterScreenUpdates: false, withCapInsets: .zero) else { return }
        let holder = UIView(frame: from)
        holder.clipsToBounds = true
        holder.layer.cornerRadius = DS.Radius.card
        holder.layer.cornerCurve = .continuous
        holder.isUserInteractionEnabled = false
        holder.accessibilityElementsHidden = true
        slab.frame = CGRect(origin: .zero, size: from.size)
        holder.addSubview(slab)
        window.addSubview(holder)
        Task { @MainActor in
            // The line takes its answer's width in the next pass.
            try? await Task.sleep(for: .milliseconds(32))
            let to = chip.window === window ? chip.convert(chip.bounds, to: window) : stood
            UIView.animate(withDuration: 0.36, delay: 0, usingSpringWithDamping: 0.95, initialSpringVelocity: 0) {
                holder.frame = CGRect(x: to.minX, y: to.minY, width: max(to.width, min(from.width, window.bounds.width - to.minX * 2)), height: to.height)
                slab.center.y = to.height / 2
            }
            UIView.animate(withDuration: 0.16, delay: 0.2, options: .curveEaseIn, animations: { holder.alpha = 0 },
                           completion: { _ in holder.removeFromSuperview() })
        }
    }

    // MARK: Where things stand

    fileprivate func stands(_ mark: Mark, as kind: Kind?) {
        switch kind {
        case .card: cards.add(mark)
        case .chip: chips.add(mark)
        case nil: break
        }
    }

    private static func fade(_ view: UIView, over time: TimeInterval = 0.12) {
        UIView.animate(withDuration: time, animations: { view.alpha = 0 }, completion: { _ in view.removeFromSuperview() })
    }

    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.keyWindow
    }

    /// A clear view the size of what it stands behind, asked where it is only
    /// when something is about to move.
    final class Mark: UIView { var open = false }
}

/// Marks a card, or a line of a verb's page (`open` while its question is on).
struct TravelMark: UIViewRepresentable {
    let kind: CardTravel.Kind
    var open = false

    func makeUIView(context: Context) -> CardTravel.Mark {
        let view = CardTravel.Mark()
        view.isUserInteractionEnabled = false
        CardTravel.shared.stands(view, as: kind)
        return view
    }
    func updateUIView(_ view: CardTravel.Mark, context: Context) { view.open = open }
}

/// A row whose tap answers a question: its button's act goes through `go`.
struct TravelRow<Content: View>: View {
    @ViewBuilder let content: (_ go: @escaping (() -> Void) -> Void) -> Content
    @State private var spot = Spot()

    @MainActor final class Spot { weak var mark: CardTravel.Mark? }

    var body: some View {
        content { act in
            CardTravel.shared.pick(spot.mark)
            act()
        }
        .background { SpotMark(spot: spot) }
    }

    private struct SpotMark: UIViewRepresentable {
        let spot: Spot
        func makeUIView(context: Context) -> CardTravel.Mark {
            let view = CardTravel.Mark()
            view.isUserInteractionEnabled = false
            spot.mark = view
            return view
        }
        func updateUIView(_ view: CardTravel.Mark, context: Context) { spot.mark = view }
    }
}
