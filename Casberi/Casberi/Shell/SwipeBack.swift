import SwiftUI
import UIKit

/// The swipe back, on a screen whose system back button is hidden.
///
/// SwiftUI's `navigationBarBackButtonHidden(true)` also disables UIKit's
/// interactive pop, and the shell hides that button on every pushed screen because
/// the dock's leading seat is the back door. This probe hands the pop gestures
/// a delegate that allows them whenever there is a frame to pop.
///
/// **BOTH POPS: THE EDGE AND THE PAGE (2026-12-20, user: "make sure swipe
/// right gets back").** iOS 26 splits the pop in two: the edge one, and a
/// content one that takes a swipe anywhere. Only the edge one was handed back,
/// so a swipe across a pushed page did nothing but press the row under it.
///
/// **One shared delegate, never one per screen.** A gesture's `delegate` is
/// weak: a delegate owned by the probe would die with the popped screen, and a
/// pop gesture with no delegate at the ROOT of a stack starts a pop with
/// nothing under it, which freezes the stack. The shared object lives for the
/// process and says no at the root.
///
/// Not an extension on `UINavigationController`: UIKit implements the gesture
/// delegate privately, and an `@objc` method added in a Swift extension would
/// replace its implementation for every recognizer it owns.
struct DSSwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Probe { Probe() }
    func updateUIViewController(_ controller: Probe, context: Context) {}

    final class Probe: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let nav = navigationController else { return }
            var pops = [nav.interactivePopGestureRecognizer]
            if #available(iOS 26.0, *) { pops.append(nav.interactiveContentPopGestureRecognizer) }
            for case let pop? in pops {
                pop.delegate = SwipeBackDelegate.shared
                pop.isEnabled = true
            }
        }
    }
}

@MainActor
private final class SwipeBackDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = SwipeBackDelegate()
    /// Where the finger came down, in the window.
    private var down: CGPoint?

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        down = touch.location(in: nil)
        return true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        var responder: UIResponder? = gestureRecognizer.view
        while let next = responder {
            if let nav = next as? UINavigationController {
                // A swipe during a push or pop is the other freeze.
                guard nav.viewControllers.count > 1, nav.transitionCoordinator == nil else { return false }
                return gestureRecognizer === nav.interactivePopGestureRecognizer
                    || pullsBack(gestureRecognizer)
            }
            responder = next.next
        }
        return false
    }

    /// A pull across the page means back only when it is clearly rightward and
    /// no sideways scroller owns it: the pager's own gate (`PageSwipeCatcher`).
    private func pullsBack(_ gesture: UIGestureRecognizer) -> Bool {
        guard let pan = gesture as? UIPanGestureRecognizer else { return true }
        var v = pan.velocity(in: pan.view)
        // A quick flick is asked about on its first move, when the pan has no
        // speed or distance to tell yet: read how far the finger has come.
        if v == .zero, let down, pan.numberOfTouches > 0 {
            // The finger's own place: the pan's is still where it came down.
            let now = pan.location(ofTouch: 0, in: nil)
            v = CGPoint(x: now.x - down.x, y: now.y - down.y)
        }
        guard v.x > 0, v.x > abs(v.y) * 1.4 else { return false }
        var walk = pan.view?.hitTest(pan.location(in: pan.view), with: nil)
        while let view = walk {
            if let scroll = view as? UIScrollView,
               scroll.contentSize.width > scroll.bounds.width + 1 { return false }
            walk = view.superview
        }
        return true
    }
}
