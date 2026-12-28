import SwiftUI
import UIKit

/// The feed pager's swipe input — ONE UIKit pan on the WINDOW,
/// mounted once by the shell.
///
/// Two designs died before this one, both measured:
/// - A SwiftUI `DragGesture` — plain OR simultaneous, any minimumDistance —
///   beats the `List`'s vertical pan entirely (the deck measured it
///   2026-07-16; `DeckPanCatcher`'s doc). A gesture cannot do this job.
/// - A per-room recognizer on each List's own scroll view (the deck's pattern)
///   attaches into the page-transition subtree: while a switch animates, the
///   outgoing and incoming rooms coexist, and the new room's walk kept finding
///   the DYING room's scroller — the recognizer died with it and the next
///   swipe hit nothing. An attach that races every transition is the
///   class of bug wearing UIKit clothes.
///
/// The window dies with the scene and never transitions, so this attaches
/// exactly once. A window-level recognizer sees every touch; UIKit's
/// exclusivity machinery still applies, so when this begins it cancels the
/// scroll pan underneath — a page turn and a scroll can't share one finger.
///
/// **It reports the FINGER, not only the release (2026-09-05).** Every move
/// while the pan is active goes to `move` as a raw translation, so the room
/// can follow it and the dock's ring can lean toward the chip the turn is
/// heading for; the release still decides — `step` past the threshold,
/// `cancel` short of it — from the recognizer's own touch handlers, for the
/// reason below.
///
/// Three gates keep it honest, all checked at begin time:
/// - Clearly horizontal (the deck's velocity test), or the scroll keeps it.
/// - `enabled()` — the shell's own modal/sheet/pushed-room flags — because a
///   window recognizer would otherwise turn pages UNDER a sheet or a pushed
///   settings form.
/// - Not inside a nested horizontal scroller (a cover strip, a media shelf):
///   that strip owns its own axis.
struct PageSwipeCatcher: UIViewRepresentable {
    /// Checked at begin time — false means the pager is covered.
    let enabled: () -> Bool
    /// The finger's horizontal translation while the pan is active.
    var move: (CGFloat) -> Void = { _ in }
    /// +1 = the next room (leftward pull), -1 = the previous.
    let step: (Int) -> Void
    /// The pan ended short of a turn, or was cancelled: spring back.
    var cancel: () -> Void = {}

    func makeUIView(context: Context) -> Marker {
        let v = Marker()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        v.enabled = enabled
        v.move = move
        v.step = step
        v.cancel = cancel
        return v
    }

    func updateUIView(_ v: Marker, context: Context) {
        v.enabled = enabled
        v.move = move
        v.step = step
        v.cancel = cancel
    }

    /// Delivers from its OWN touch handlers, never target-action — a stock
    /// recognizer on SwiftUI-owned views transitions state correctly but its
    /// target-action fires only intermittently (the Home board's
    /// drag-to-reorder lesson, 2026-07-13; CLAUDE.md gotchas).
    final class Pan: UIPanGestureRecognizer {
        var onMoved: ((_ translation: CGFloat) -> Void)?
        var onEnded: ((_ translation: CGFloat, _ predicted: CGFloat) -> Void)?
        var onCancelled: (() -> Void)?
        /// A finger is driving this recognition — the touch overrides below
        /// deliver, and the scroll-event path stays quiet.
        private var touchDriven = false
        /// Where the finger came down, in the window.
        private(set) var down: CGPoint?

        /// A TRACKPAD swipe turns the page too (2026-09-06, the iPad/Mac
        /// pass). A pan recognizer accepts indirect scroll events once
        /// `allowedScrollTypesMask` says so, but those events never reach
        /// the `touches*` overrides this class delivers from — so they are
        /// delivered from target-action, which is exactly the path the
        /// Home board found intermittent on SwiftUI-owned views. This
        /// recognizer sits on the WINDOW, not a SwiftUI view, and the
        /// touch path keeps its own delivery; `touchDriven` is the guard
        /// that keeps a finger's move from arriving twice.
        override init(target: Any?, action: Selector?) {
            super.init(target: target, action: action)
            allowedScrollTypesMask = .continuous
            addTarget(self, action: #selector(scrolled))
        }

        @objc private func scrolled() {
            guard !touchDriven else { return }
            let t = translation(in: view).x
            switch state {
            case .changed:
                onMoved?(t)
            case .ended:
                onEnded?(t, t + velocity(in: view).x * 0.25)
            case .cancelled, .failed:
                onCancelled?()
            default:
                break
            }
        }

        override func reset() {
            super.reset()
            touchDriven = false
            down = nil
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            touchDriven = true
            down = touches.first?.location(in: nil)
            super.touchesBegan(touches, with: event)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesMoved(touches, with: event)
            if state == .began || state == .changed {
                onMoved?(translation(in: view).x)
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            let wasActive = state == .began || state == .changed
            let t = translation(in: view).x
            // A quarter second of release velocity — the deck's number — so a
            // short fast flick still turns the page.
            let predicted = t + velocity(in: view).x * 0.25
            super.touchesEnded(touches, with: event)
            if wasActive { onEnded?(t, predicted) }
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            let wasActive = state == .began || state == .changed
            super.touchesCancelled(touches, with: event)
            if wasActive { onCancelled?() }
        }
    }

    final class Marker: UIView, UIGestureRecognizerDelegate {
        var enabled: (() -> Bool)?
        var move: ((CGFloat) -> Void)?
        var step: ((Int) -> Void)?
        var cancel: (() -> Void)?
        private var pan: Pan?
        private weak var host: UIWindow?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let w = window, pan == nil {
                let g = Pan()
                g.delegate = self
                g.onMoved = { [weak self] t in self?.move?(t) }
                g.onCancelled = { [weak self] in self?.cancel?() }
                g.onEnded = { [weak self] t, predicted in
                    // Far enough to be meant — by distance, or by a flick's
                    // predicted distance. Short of that the room springs
                    // back to where it was.
                    guard abs(t) > 60 || abs(predicted) > 140 else {
                        self?.cancel?()
                        return
                    }
                    self?.step?((abs(predicted) > abs(t) ? predicted : t) < 0 ? 1 : -1)
                }
                w.addGestureRecognizer(g)
                pan = g
                host = w
            } else if window == nil, let g = pan {
                host?.removeGestureRecognizer(g)
                pan = nil
            }
        }

        override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard g === pan, let p = pan else { return true }
            guard enabled?() ?? false else { return false }
            // A sheet or cover standing over the pager owns the hand. Asked of
            // UIKit, never of a flag a screen sets: one torn down with its
            // sheet up left the flag true and the swipe dead on every page.
            guard host?.rootViewController?.presentedViewController == nil else { return false }
            // Clearly horizontal, or the scroll keeps it (the deck's gate).
            var v = p.velocity(in: p.view)
            // A quick flick is asked about before the pan has a speed: read
            // how far the finger has come (`SwipeBack`).
            if v == .zero, let down = p.down, p.numberOfTouches > 0 {
                let now = p.location(ofTouch: 0, in: nil)
                v = CGPoint(x: now.x - down.x, y: now.y - down.y)
            }
            guard abs(v.x) > abs(v.y) * 1.4 else { return false }
            // Inside a nested horizontal scroller, that strip owns the pull.
            if let w = host, let hit = w.hitTest(g.location(in: w), with: nil) {
                var walk: UIView? = hit
                while let cur = walk, cur !== w {
                    if let s = cur as? UIScrollView,
                       s.contentSize.width > s.bounds.width + 1 { return false }
                    walk = cur.superview
                }
            }
            return true
        }
    }
}
