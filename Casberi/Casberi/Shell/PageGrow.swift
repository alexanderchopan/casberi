import SwiftUI
import UIKit

/// **AN ACCOUNT'S PAGE OPENS OUT OF THE ROW YOU TAPPED.** A wallet you follow,
/// an app you linked and a token you watch cut to their pages in one frame, and
/// back cut to Home. Now the screen you were on is held as a picture, the page
/// is put in under it, and once it is drawn the picture opens at the row until
/// the page is all there is. Back, the page's picture closes onto its row.
///
/// The page is never scaled or waited for: it stands whole and live from the
/// first frame, and only the picture over it changes. Core Animation carries
/// it, since the page is still reading on the main thread. Under Reduce Motion
/// and on an iPad, where a page opens in a column of its own, it is a cut.
@MainActor
final class PageGrow {
    static let shared = PageGrow()

    /// The page up, and the row it came from.
    private struct Trip { let row: String; let section: WalletSection?; let scope: String? }
    /// The + thread, a cover of its own: which one, and its row.
    private var thread: (id: UUID, row: String)?
    private var trip: Trip?
    private var held: Picture?

    private var on: Bool { !DS.isPad && !UIAccessibility.isReduceMotionEnabled }

    /// Opens the page `change` asks for, out of `row`.
    func open(_ row: String, _ chrome: ShellChrome, _ change: () -> Void) {
        trip = nil
        guard on, let from = PageRow.frame(row), let picture = hold() else { change(); return }
        change()
        trip = Trip(row: row, section: chrome.walletSection, scope: chrome.walletScope)
        Task { @MainActor in
            // The page is built in the pass after this one; then a frame of it.
            try? await Task.sleep(for: .milliseconds(60))
            guard held === picture else { return }
            picture.open(from: from) { self.drop(picture) }
        }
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
                last = PageRow.frame(trip.row)
                if last != nil, !HomeChat.shared.isPlacing { break }
            }
            picture.close(onto: last) { self.drop(picture) }
        }
        return true
    }

    /// Back onto Home's list from a page no row opened, or by the title or the
    /// swipe: Home is not seen until it stands where you left it, and the
    /// screen was black meanwhile. The page is held over it until then.
    func holdForList(_ chrome: ShellChrome) {
        let chat = HomeChat.shared
        guard on, held == nil, chat.listOpen, let left = chat.left?.uuidString, let picture = hold() else { return }
        trip = nil
        Task { @MainActor in
            for n in 0..<40 {
                try? await Task.sleep(for: .milliseconds(16))
                guard held === picture else { return }
                // Another page, not Home: nothing to wait for.
                if n == 6, !chrome.homeStanding { break }
                if HomeTurnPlace.stands(left) != nil, !chat.isPlacing { break }
            }
            UIView.animate(withDuration: 0.12, animations: { picture.alpha = 0 }, completion: { _ in self.drop(picture) })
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

    /// The held screen, and the part of it still shown.
    private final class Picture: UIImageView {
        private static let time: CFTimeInterval = 0.38

        init(of window: UIWindow) {
            super.init(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            })
            frame = window.bounds
            // Over a cover too, which comes up after it.
            layer.zPosition = 1
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { fatalError() }

        /// A hole at the row grows until none of the picture is left.
        func open(from row: CGRect, done: @escaping () -> Void) {
            run(from: hole(row), to: hole(past), rule: .evenOdd, done: done)
        }

        /// The picture closes onto the row; with no row on screen it fades.
        func close(onto row: CGRect?, done: @escaping () -> Void) {
            guard let row, row.intersects(bounds) else {
                UIView.animate(withDuration: DS.Motion.duration, animations: { self.alpha = 0 }, completion: { _ in done() })
                return
            }
            run(from: box(past), to: box(row), rule: .nonZero, done: done)
            // Gone by the time it is as small as its row.
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.beginTime = CACurrentMediaTime() + Self.time * 0.55
            fade.duration = Self.time * 0.45
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = false
            layer.add(fade, forKey: "fade")
        }

        /// Past the screen's edges, so its corners are never seen.
        private var past: CGRect { bounds.insetBy(dx: -DS.Radius.card * 2, dy: -DS.Radius.card * 2) }

        private func box(_ rect: CGRect) -> UIBezierPath {
            UIBezierPath(roundedRect: rect, cornerRadius: min(DS.Radius.card, rect.height / 2))
        }

        private func hole(_ rect: CGRect) -> UIBezierPath {
            let path = UIBezierPath(rect: past.insetBy(dx: -1, dy: -1))
            path.append(box(rect))
            return path
        }

        private func run(from: UIBezierPath, to: UIBezierPath, rule: CAShapeLayerFillRule, done: @escaping () -> Void) {
            let mask = CAShapeLayer()
            mask.frame = bounds
            mask.fillRule = rule
            mask.path = to.cgPath
            layer.mask = mask
            let grow = CABasicAnimation(keyPath: "path")
            grow.fromValue = from.cgPath
            grow.toValue = to.cgPath
            grow.duration = Self.time
            grow.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0.1, 0.2, 1)
            CATransaction.begin()
            CATransaction.setCompletionBlock(done)
            mask.add(grow, forKey: "path")
            CATransaction.commit()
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

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { Self.stood.setObject(view, forKey: id as NSString) }
}
