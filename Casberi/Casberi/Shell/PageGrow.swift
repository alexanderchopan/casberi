import SwiftUI
import UIKit

/// **A PAGE OPENS OUT OF THE ROW YOU TAPPED, AND CLOSES BACK ONTO IT.** The
/// month, a wallet you follow, an app you linked, a token you watch and the
/// threads on Home's plate cut to their pages in one frame, and back cut to
/// Home. Now the screen you were on is held as a picture, the page is put in
/// under it, and once Home has left the picture opens at the row, as a rounded
/// shape that grows until the page is all there is. Back, the page's picture
/// closes in the same shape onto its row.
///
/// Home dims as the page grows over it and comes back as it closes: at one
/// brightness the two read as one screen showing through another. Inside the
/// shape there is only the page and outside it only Home, so neither is ever
/// seen through the other.
///
/// The page is never scaled: it stands whole and live from the first frame,
/// and only the picture over it changes. Core Animation carries it, since the
/// page is still reading on the main thread. Under Reduce Motion and on an
/// iPad, where a page opens in a column of its own, it is a cut.
@MainActor
final class PageGrow {
    static let shared = PageGrow()

    /// The page up, and the row it came from.
    private struct Trip { let row: String; var leaf: [String] = []; let section: WalletSection?; let scope: String? }
    /// The Add thread, a cover of its own: which one, and its row.
    private var thread: (id: UUID, row: String)?
    private var trip: Trip?
    private var held: Picture?

    private var on: Bool { !DS.isPad && !UIAccessibility.isReduceMotionEnabled }

    /// Opens the page `change` asks for, out of `row`. A row that is a leaf
    /// of several pieces (the month's, `HomeLeafShape`) opens out of all of
    /// them, and the leaf turns up off the page as it does.
    func open(_ row: String, leaf: [String] = [], _ chrome: ShellChrome, _ change: () -> Void) {
        trip = nil
        let whole = Self.whole(leaf)
        guard on, let from = whole ?? PageRow.frame(row), let picture = hold() else { change(); return }
        let home = chrome.homeStanding
        change()
        trip = Trip(row: row, leaf: leaf, section: chrome.walletSection, scope: chrome.walletScope)
        Task { @MainActor in
            await gone(row, leavingHome: home, chrome)
            guard held === picture else { return }
            picture.open(from: from, turning: whole != nil) { self.drop(picture) }
        }
    }

    /// Where a leaf's pieces stand, as one.
    private static func whole(_ leaf: [String]) -> CGRect? {
        leaf.compactMap { PageRow.frame($0) }.reduce(nil) { $0?.union($1) ?? $1 }
    }

    /// Where a page goes back to: its leaf if it came out of one, else its row.
    private static func place(_ trip: Trip) -> CGRect? { whole(trip.leaf) ?? PageRow.frame(trip.row) }

    /// The page is put in a pass or two after it is asked for, and drawn a
    /// frame after that. A clock cannot say when: opened before the page is
    /// in, the hole shows the screen the picture was taken of, and the page
    /// cuts in halfway. So it waits for that screen to go: its row leaves the
    /// window, or Home says it is no longer in front.
    private func gone(_ row: String, leavingHome: Bool, _ chrome: ShellChrome) async {
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(16))
            if PageRow.frame(row) == nil || (leavingHome && !chrome.homeStanding) { break }
        }
        // Then the page's first frame.
        try? await Task.sleep(for: .milliseconds(34))
    }

    /// The screen as it is, held while Home's list puts itself in order under
    /// it, then faded into what stands there.
    func over(_ change: @MainActor () async -> Void) async {
        let picture = UIAccessibility.isReduceMotionEnabled ? nil : hold()
        await change()
        guard let picture, held === picture else { return }
        picture.close(onto: nil) { self.drop(picture) }
    }

    /// Contacts, Notes, Settings and Link rise out of their own row on the
    /// plate. False where nothing grows: the thread fades in as it does from
    /// any other door.
    func raise(_ row: String, _ adding: HomeAdding, _ chrome: ShellChrome) -> Bool {
        guard on, let from = PageRow.frame(row), let picture = hold() else { return false }
        trip = nil
        thread = (adding.id, row)
        var standing = adding
        // Whole from its first frame: the picture over it is what moves.
        standing.standing = true
        chrome.homeAdding = standing
        Task { @MainActor in
            await covered(true)
            guard held === picture else { return }
            picture.open(from: from) { self.drop(picture) }
        }
        return true
    }

    /// The thread's ✕, back onto the row it rose from.
    func lower(_ id: UUID, _ change: () -> Void) -> Bool {
        guard let thread, thread.id == id else { return false }
        self.thread = nil
        guard on, let picture = hold() else { return false }
        change()
        Task { @MainActor in
            await covered(false)
            guard held === picture else { return }
            picture.close(onto: PageRow.frame(thread.row)) { self.drop(picture) }
        }
        return true
    }

    /// From a row of the thread onto a page of Home's own. The thread went
    /// first and showed Home's list again before the page came.
    func through(_ row: String, leave: () -> Void, then: @escaping @MainActor () -> Void) -> Bool {
        guard on, let from = PageRow.frame(row), let picture = hold() else { return false }
        thread = nil
        leave()
        Task { @MainActor in
            await covered(false)
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { then() }
            try? await Task.sleep(for: .milliseconds(90))
            guard held === picture else { return }
            picture.open(from: from) { self.drop(picture) }
        }
        return true
    }

    /// The thread's cover is up, or gone, and drawn.
    private func covered(_ up: Bool) async {
        for _ in 0..<30 {
            try? await Task.sleep(for: .milliseconds(16))
            let cover = held?.window?.rootViewController?.presentedViewController
            if up ? cover?.viewIfLoaded?.window != nil : cover == nil { break }
        }
        try? await Task.sleep(for: .milliseconds(40))
    }

    /// Back by the disc. False for a page that did not come out of a row, or
    /// that has gone on to another since.
    func back(_ chrome: ShellChrome, _ change: () -> Void) -> Bool {
        guard let trip else { return false }
        self.trip = nil
        guard on, trip.section == chrome.walletSection, trip.scope == chrome.walletScope,
              let picture = hold() else { return false }
        change()
        Task { @MainActor in
            // Home stands where you left it a few frames on (`HomeChatFollows`).
            var last: CGRect?
            for _ in 0..<30 {
                try? await Task.sleep(for: .milliseconds(16))
                guard held === picture else { return }
                last = Self.place(trip)
                if last != nil, !HomeChat.shared.isPlacing { break }
            }
            picture.close(onto: last) { self.drop(picture) }
        }
        return true
    }

    /// Back onto Home's list by the title or the swipe, or from a page no row
    /// opened: Home is not seen until it stands where you left it, and the
    /// screen was black meanwhile. The page is held over it until then.
    ///
    /// A page that came out of a row closes onto that row here too. The disc
    /// did and these two ways back faded, so the same page left in two ways.
    func holdForList(_ chrome: ShellChrome) {
        let chat = HomeChat.shared
        let row = trip.flatMap { $0.section == chrome.walletSection && $0.scope == chrome.walletScope ? $0 : nil }
        guard on, held == nil, let left = chat.left, let picture = hold() else { return }
        trip = nil
        Task { @MainActor in
            var onto: CGRect?
            for n in 0..<40 {
                try? await Task.sleep(for: .milliseconds(16))
                guard held === picture else { return }
                // Another page, not Home: nothing to wait for.
                if n == 6, !chrome.homeStanding { break }
                if HomeTurnPlace.stands(left) != nil, !chat.isPlacing {
                    onto = row.flatMap { Self.place($0) }
                    break
                }
            }
            guard let onto else {
                UIView.animate(withDuration: 0.12, animations: { picture.alpha = 0 }, completion: { _ in self.drop(picture) })
                return
            }
            picture.close(onto: onto) { self.drop(picture) }
        }
    }

    private func hold() -> Picture? {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.keyWindow else { return nil }
        if let held { drop(held) }
        let picture = Picture(of: window)
        window.addSubview(picture)
        held = picture
        // Never left up, whatever became of the page.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            self.drop(picture)
        }
        return picture
    }

    private func drop(_ picture: Picture) {
        picture.removeFromSuperview()
        if held === picture { held = nil }
    }

    /// The held screen, the part of it still shown, and the shade on Home.
    private final class Picture: UIView {
        /// The screen as it stood.
        private let shot = CALayer()
        /// What dims Home: over its picture while a page grows out of it, and
        /// under the page's picture while that closes.
        private let shade = CALayer()
        /// The two of them, cut by the hole a page grows out of; a leaf that
        /// turns up off the page stands over it, uncut.
        private let stage = CALayer()

        init(of window: UIWindow) {
            super.init(frame: window.bounds)
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            shot.frame = bounds
            shot.contents = image.cgImage
            shade.frame = bounds
            shade.backgroundColor = UIColor(DS.scrim).resolvedColor(with: window.traitCollection).cgColor
            shade.opacity = 0
            stage.frame = bounds
            stage.addSublayer(shade)
            stage.addSublayer(shot)
            layer.addSublayer(stage)
            CATransaction.commit()
            // Over a cover too, which comes up after it.
            layer.zPosition = 1
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { fatalError() }

        /// A hole at the row grows until none of the picture is left, and what
        /// is left of it dims as the page comes over it.
        func open(from row: CGRect, turning: Bool = false, done: @escaping () -> Void) {
            let mask = CAShapeLayer()
            mask.frame = bounds
            mask.fillRule = .evenOdd
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            CATransaction.setCompletionBlock(done)
            mask.path = hole(past)
            stage.mask = mask
            // Over the picture, and cut by the same hole: the page is never dimmed.
            shade.zPosition = 1
            shade.opacity = 1
            arrive(mask, "path", from: hole(row), to: hole(past))
            arrive(shade, "opacity", from: 0, to: 1)
            if turning { turn(row) }
            CATransaction.commit()
        }

        /// The leaf as it stood, hinged at its top: it turns up toward you and
        /// is gone as it comes edge on, and the page is what was under it.
        private func turn(_ row: CGRect) {
            let hinge = CALayer()
            hinge.frame = row
            var seen = CATransform3DIdentity
            seen.m34 = -1 / (row.width * 2.5)
            hinge.sublayerTransform = seen
            let leaf = CALayer()
            leaf.anchorPoint = CGPoint(x: 0.5, y: 0)
            leaf.frame = hinge.bounds
            leaf.contents = shot.contents
            leaf.contentsRect = CGRect(x: row.minX / bounds.width, y: row.minY / bounds.height,
                                       width: row.width / bounds.width, height: row.height / bounds.height)
            leaf.cornerRadius = DS.Radius.card
            leaf.cornerCurve = .continuous
            leaf.masksToBounds = true
            leaf.isDoubleSided = false
            leaf.opacity = 0
            hinge.addSublayer(leaf)
            layer.addSublayer(hinge)
            let up = CABasicAnimation(keyPath: "transform.rotation.x")
            up.fromValue = 0
            up.toValue = Double.pi * 0.52
            up.duration = DS.Motion.rowTrip
            up.timingFunction = CAMediaTimingFunction(name: .easeIn)
            leaf.add(up, forKey: "turn")
            let shown = CABasicAnimation(keyPath: "opacity")
            shown.fromValue = 1
            shown.toValue = 1
            shown.duration = DS.Motion.rowTrip
            leaf.add(shown, forKey: "shown")
        }

        /// The picture closes onto the row as Home comes back from under its
        /// shade; with no row on screen it fades.
        func close(onto row: CGRect?, done: @escaping () -> Void) {
            guard let row, row.intersects(bounds) else {
                UIView.animate(withDuration: DS.Motion.duration, animations: { self.alpha = 0 }, completion: { _ in done() })
                return
            }
            let mask = CAShapeLayer()
            mask.frame = bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            CATransaction.setCompletionBlock(done)
            mask.path = box(row)
            shot.mask = mask
            shade.opacity = 0
            shot.opacity = 0
            arrive(mask, "path", from: box(past), to: box(row))
            arrive(shade, "opacity", from: 1, to: 0)
            // Whole until it is nearly its row's size, then gone in a few
            // frames: what is left of the page there is not what the row says,
            // so it cannot stay, and a longer fade is the page seen through.
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.beginTime = shot.convertTime(CACurrentMediaTime(), from: nil) + DS.Motion.rowTrip * 0.7
            fade.duration = DS.Motion.rowTrip * 0.3
            fade.fillMode = .backwards
            fade.timingFunction = CAMediaTimingFunction(name: CAMediaTimingFunctionName.easeIn)
            shot.add(fade, forKey: "fade")
            CATransaction.commit()
        }

        /// Just past the screen's edges, so its corners are never seen and the
        /// last of the way, where a spring is slowest, is off the screen.
        private var past: CGRect { bounds.insetBy(dx: -DS.Radius.card, dy: -DS.Radius.card) }

        /// A rounded rectangle, always of the same parts in the same order.
        /// One turns into another only if both have as many, which the
        /// system's own does not promise between a row, nearly all corner, and
        /// the screen; a shape that cannot turn into the next jumps to it.
        private func add(_ rect: CGRect, to path: CGMutablePath) {
            let r = min(DS.Radius.card, rect.width / 2, rect.height / 2)
            // A quarter circle as one curve.
            let k = r * 0.5523
            let (x0, y0, x1, y1) = (rect.minX, rect.minY, rect.maxX, rect.maxY)
            path.move(to: CGPoint(x: x0 + r, y: y0))
            path.addLine(to: CGPoint(x: x1 - r, y: y0))
            path.addCurve(to: CGPoint(x: x1, y: y0 + r),
                          control1: CGPoint(x: x1 - r + k, y: y0), control2: CGPoint(x: x1, y: y0 + r - k))
            path.addLine(to: CGPoint(x: x1, y: y1 - r))
            path.addCurve(to: CGPoint(x: x1 - r, y: y1),
                          control1: CGPoint(x: x1, y: y1 - r + k), control2: CGPoint(x: x1 - r + k, y: y1))
            path.addLine(to: CGPoint(x: x0 + r, y: y1))
            path.addCurve(to: CGPoint(x: x0, y: y1 - r),
                          control1: CGPoint(x: x0 + r - k, y: y1), control2: CGPoint(x: x0, y: y1 - r + k))
            path.addLine(to: CGPoint(x: x0, y: y0 + r))
            path.addCurve(to: CGPoint(x: x0 + r, y: y0),
                          control1: CGPoint(x: x0, y: y0 + r - k), control2: CGPoint(x: x0 + r - k, y: y0))
            path.closeSubpath()
        }

        private func box(_ rect: CGRect) -> CGPath {
            let path = CGMutablePath()
            add(rect, to: path)
            return path
        }

        /// Everything but the box.
        private func hole(_ rect: CGRect) -> CGPath {
            let path = CGMutablePath()
            path.addRect(past.insetBy(dx: -1, dy: -1))
            add(rect, to: path)
            return path
        }

        /// A spring that arrives and stops, on the render server.
        private func arrive(_ layer: CALayer, _ key: String, from: Any, to: Any) {
            let spring = CASpringAnimation(perceptualDuration: DS.Motion.rowTrip, bounce: 0)
            spring.keyPath = key
            spring.fromValue = from
            spring.toValue = to
            spring.duration = spring.settlingDuration
            layer.add(spring, forKey: key)
        }
    }
}

/// Where a row that opens a page stands, asked only when it is tapped or gone
/// back to: nothing is written as the list scrolls.
struct PageRow: UIViewRepresentable {
    let id: String
    @MainActor private static let stood = NSMapTable<NSString, UIView>.strongToWeakObjects()

    /// On the window, across its whole width but for the page's edge.
    @MainActor static func frame(_ id: String) -> CGRect? {
        guard let view = stood.object(forKey: id as NSString), let window = view.window, view.bounds.height > 0 else { return nil }
        let row = view.convert(view.bounds, to: window)
        return CGRect(x: DS.Space.s4, y: row.minY, width: window.bounds.width - DS.Space.s4 * 2, height: row.height)
    }

    /// The same, only while all of it is on the screen, between the clock and
    /// the foot, and nothing over it hides it.
    /// `itself` is its own width, for a key that is one of several across.
    @MainActor static func shown(_ id: String, itself: Bool = false) -> CGRect? {
        guard let view = stood.object(forKey: id as NSString), let window = view.window, let row = frame(id) else { return nil }
        var over: UIView? = view
        while let one = over {
            if one.isHidden || one.alpha == 0 { return nil }
            over = one.superview
        }
        let seen = window.bounds.inset(by: window.safeAreaInsets)
        guard row.minY >= seen.minY && row.maxY <= seen.maxY else { return nil }
        return itself ? view.convert(view.bounds, to: window) : row
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { Self.stood.setObject(view, forKey: id as NSString) }
}
