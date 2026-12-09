import UIKit

/// **A MOVE YOU LEAVE KEEPS GOING (2026-12-08).** Nothing in the app asked
/// iOS for time in the background, so a send or swap left mid-flight was
/// suspended within seconds of leaving: its landing was not seen until you
/// came back, and the notice that says it landed (`Notifications.outcome`,
/// sent only while you are away) could never be sent. One of these is held
/// for the life of a move's task and ended when it ends; iOS ends it itself
/// when the time it grants runs out, and the move then waits as before.
@MainActor
final class MoveKeepsGoing {
    private var id: UIBackgroundTaskIdentifier = .invalid

    init(_ name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
