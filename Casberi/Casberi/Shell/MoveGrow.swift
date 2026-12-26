import SwiftUI
import UIKit

/// **THE BUBBLE BECOMES THE PAGE (owner, 2026-12-17: "i like the bubble
/// continuous motion idea").** A verb on Move's screen grew nothing: its page
/// slid up from the foot over the cards, a second place arriving. Now the
/// tapped bubble grows to fill the screen, its grey going to the page's black
/// and its word rising to where the page's title stands, and the page is put
/// in under it with no slide of its own. Back runs it the other way: the page
/// is taken away with no slide, and the same black shrinks back into the
/// bubble, the word with it.
///
/// Drawn on Move's screen, never across the sheet: Apple's zoom transition
/// for sheets is out since a device-only crash. The sheet is shown
/// and taken away with its animation off, so its frame never moves while
/// this one does. Under Reduce Motion, or with no bubble to grow from (a
/// door elsewhere), Move opens and closes as it did.
///
/// **CORE ANIMATION, NOT SWIFTUI (measured 2026-12-17).** The page takes about
/// 0.3 s of the main thread to draw its first frame; a SwiftUI growth stood
/// still for those frames, and one run after the page held a black screen
/// as long. Run on the render server (`MoveGrowCanvas`), the growth goes on
/// while the page is built under it, asked for part way (`askAt`).
@MainActor @Observable final class MoveGrow {
    static let shared = MoveGrow()

    enum Phase { case none, growing, grown, shrinking }

    private(set) var verb: MoveMenu.Verb?
    private(set) var phase: Phase = .none
    /// One more for each growth or shrink the canvas is to play.
    private(set) var run = 0

    /// Each verb's bubble on the screen, as last laid out.
    var bubbles: [MoveMenu.Verb: CGRect] = [:]
    /// The page's title on the screen (never the sheet's own space), as last
    /// laid out at full height.
    @ObservationIgnored var title: CGRect?

    static let growTime = 0.36
    static let shrinkTime = 0.32
    /// When the page is asked for, into the growth: it comes as it ends.
    static let askAt = 0.06

    /// A bubble tapped: grow it, then put its page in under the black.
    func open(_ v: MoveMenu.Verb, _ chrome: ShellChrome, reduceMotion: Bool) {
        guard !chrome.moveTray, phase == .none else { return }
        // Their cards stand on Move's own points, so they stay put.
        if Self.holds(v) { hold(v, chrome); return }
        guard !reduceMotion, bubbles[v] != nil else { MoveMenu.pick(v, chrome); return }
        DSHaptic.selection()
        verb = v
        phase = .growing
        run += 1
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.askAt))
            guard phase == .growing else { return }
            chrome.moveAsk = v.rawValue
            chrome.moveTall = true
            // Its own size, under its word: no slide of its own.
            Self.still { chrome.moveTray = true }
            try? await Task.sleep(for: .seconds(Self.growTime))
            guard phase == .growing else { return }
            phase = .grown
            // The cards go once the page covers them (`MoveMenu.pick`'s wait).
            try? await Task.sleep(for: .milliseconds(300))
            chrome.moveMenu = false
        }
    }

    /// The sheet comes up under the picture of this screen (`MoveStage`).
    private func hold(_ v: MoveMenu.Verb, _ chrome: ShellChrome) {
        DSHaptic.selection()
        MoveStage.shared.hold()
        chrome.moveAsk = v.rawValue
        chrome.moveTall = true
        Self.still { chrome.moveTray = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            // Back already: Move's screen is the one showing.
            if chrome.moveTray { chrome.moveMenu = false }
        }
    }

    /// Every verb but Buy, whose first page has no cards to hold still.
    private static func holds(_ v: MoveMenu.Verb) -> Bool { v != .buy }

    /// Back from one of them: Move's screen stands under the picture.
    private func letGo(_ chrome: ShellChrome) {
        MoveStage.shared.hold()
        verb = nil
        phase = .shrinking
        Self.still {
            chrome.moveMenu = true
            chrome.moveTray = false
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            MoveStage.shared.release()
            if phase == .shrinking { end() }
        }
    }

    /// Back from a verb's page at full height: take the page away with no
    /// slide, the screen black under it, and shrink the black into the
    /// bubble. False where it cannot (Reduce Motion, a short sheet).
    func close(_ v: MoveMenu.Verb, _ chrome: ShellChrome, reduceMotion: Bool) -> Bool {
        if Self.holds(v), chrome.moveTall, phase == .none { letGo(chrome); return true }
        guard !reduceMotion, chrome.moveTall, phase == .none else { return false }
        verb = v
        phase = .shrinking
        Self.still {
            chrome.moveMenu = true
            chrome.moveTray = false
        }
        Task { @MainActor in
            // The cards laid out under the black, so the bubble is measured.
            try? await Task.sleep(for: .milliseconds(50))
            guard phase == .shrinking, bubbles[v] != nil else { return end() }
            run += 1
            try? await Task.sleep(for: .seconds(Self.shrinkTime))
            if phase == .shrinking { end() }
        }
        return true
    }

    /// A presentation change with no motion of its own, SwiftUI's or
    /// UIKit's: the sheet is shown or taken away where the black already is.
    private static func still(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        UIView.setAnimationsEnabled(false)
        withTransaction(t, change)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            UIView.setAnimationsEnabled(true)
        }
    }

    /// Move's screen gone: nothing is grown any more.
    func end() {
        phase = .none
        verb = nil
    }

    /// The menu's verb a page stands on.
    static func menuVerb(_ page: String) -> MoveMenu.Verb? {
        switch page {
        case "buy", "deposit": .buy
        case "lend": .earn
        case "send": .send
        case "swap", "sweep": .swap
        default: nil
        }
    }
}

/// The grown bubble, over Move's screen.
struct MoveGrowLayer: View {
    var body: some View {
        let g = MoveGrow.shared
        MoveGrowCanvas(verb: g.verb, phase: g.phase, run: g.run)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MoveGrowCanvas: UIViewRepresentable {
    let verb: MoveMenu.Verb?
    let phase: MoveGrow.Phase
    let run: Int

    func makeUIView(context: Context) -> Canvas { Canvas() }

    func updateUIView(_ canvas: Canvas, context: Context) {
        canvas.show(verb: verb, phase: phase, run: run)
    }

    final class Canvas: UIView {
        private let shape = UIView()
        private let word = UIImageView()
        private var played = 0
        private var showing: MoveMenu.Verb?
        private var animator: UIViewPropertyAnimator?
        /// Back from a page, before the shrink plays: the black stands full.
        private var holding = false

        /// The page as the theme draws it: a chosen photo is dark too.
        private static var light: Bool { ThemeStore.shared.isLight && ThemeStore.shared.backgroundPhoto == nil }
        private static var page: UIColor { UIColor(DS.page) }
        /// The bubble's fill (the words' ink at 12%) on the page, as the row draws it.
        private static var grey: UIColor {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            page.getRed(&r, green: &g, blue: &b, alpha: &a)
            let ink: CGFloat = light ? 0 : 1
            return UIColor(red: r + (ink - r) * 0.12, green: g + (ink - g) * 0.12, blue: b + (ink - b) * 0.12, alpha: 1)
        }
        private var drawnLight: Bool?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            shape.layer.cornerCurve = .continuous
            shape.layer.cornerRadius = DSBubble.radius
            addSubview(shape)
            addSubview(word)
            isHidden = true
        }

        required init?(coder: NSCoder) { fatalError() }

        func show(verb: MoveMenu.Verb?, phase: MoveGrow.Phase, run: Int) {
            guard let verb, phase != .none else {
                animator?.stopAnimation(true)
                isHidden = true
                showing = nil
                return
            }
            if showing != verb || drawnLight != Self.light {
                showing = verb
                drawnLight = Self.light
                word.image = Self.image(verb.label)
                word.bounds = CGRect(origin: .zero, size: word.image?.size ?? .zero)
            }
            isHidden = false
            // Back from a page: the black stands full, the word on the title,
            // until the shrink is played.
            holding = phase == .shrinking && run == played
            if holding {
                UIView.performWithoutAnimation { lay(verb, grown: true) }
                return
            }
            guard run != played else { return }
            played = run
            let growing = phase == .growing
            UIView.performWithoutAnimation { lay(verb, grown: !growing) }
            let curve = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.2, y: 0.9),
                                                controlPoint2: CGPoint(x: 0.25, y: 1))
            let animator = UIViewPropertyAnimator(duration: growing ? MoveGrow.growTime : MoveGrow.shrinkTime,
                                                  timingParameters: curve)
            animator.addAnimations { [self] in lay(verb, grown: growing) }
            animator.startAnimation()
            self.animator = animator
        }

        /// Its first layout comes after the first update: a held black laid at
        /// zero size let the cards show for a frame.
        override func layoutSubviews() {
            super.layoutSubviews()
            if holding, let showing { UIView.performWithoutAnimation { lay(showing, grown: true) } }
        }

        /// The bubble (grey, its word at `heading24`) or the page (black, the
        /// word on its title at `heading34`).
        private func lay(_ verb: MoveMenu.Verb, grown: Bool) {
            let g = MoveGrow.shared
            let bubble = g.bubbles[verb].map { convert($0, from: nil) } ?? bounds
            // A title out of sight (the page scrolled) is never aimed at.
            let title = g.title.map { convert($0, from: nil) }
                .flatMap { $0.minY > 0 && $0.maxY < bounds.height / 2 ? $0 : nil }
            shape.frame = grown ? bounds : bubble
            shape.backgroundColor = grown ? Self.page : Self.grey
            let start = CGPoint(x: bubble.midX, y: bubble.midY)
            word.center = grown ? (title.map { CGPoint(x: $0.midX, y: $0.midY) } ?? start) : start
            word.transform = grown ? .identity : CGAffineTransform(scaleX: 24 / 34, y: 24 / 34)
            // With no title to land on, the word goes as the page comes.
            word.alpha = grown && title == nil ? 0 : 1
        }

        /// The verb in the title's own type, drawn once.
        private static func image(_ text: String) -> UIImage? {
            let renderer = ImageRenderer(content:
                Text(verbatim: text)
                    .dsText(.heading34)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                    .environment(\.colorScheme, light ? .light : .dark))
            renderer.scale = UITraitCollection.current.displayScale
            return renderer.uiImage
        }
    }
}

extension View {
    /// Where the page's title stands on the screen, for the bubble to grow to.
    /// A sheet's `.global` is the sheet's own space, so UIKit says where.
    func moveGrowTitle() -> some View { modifier(MoveGrowTitle()) }

    /// Where a verb's bubble stands, for it to grow from.
    func moveGrowBubble(_ v: MoveMenu.Verb) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { MoveGrow.shared.bubbles[v] = $0 }
    }
}

private struct MoveGrowTitle: ViewModifier {
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .background(MoveScreenFrame(tick: frame) { MoveGrow.shared.title = $0 })
    }
}

/// Its own frame in the window, the screen's space: read when SwiftUI moves
/// it, and again once a sheet's rise has settled.
private struct MoveScreenFrame: UIViewRepresentable {
    var tick: CGRect
    let report: @MainActor (CGRect) -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let report = report
        for wait in [0.05, 0.7] {
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak view] in
                guard let view, let window = view.window else { return }
                report(view.convert(view.bounds, to: window))
            }
        }
    }
}
