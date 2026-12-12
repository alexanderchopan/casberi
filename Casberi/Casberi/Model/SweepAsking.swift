import Foundation
import Observation

/// **WHAT A PULL IS STILL ASKING (canvas "Home threads polish", 2026-12-12).**
/// Home's thread shows a typing bubble in a section while the apps a pull
/// asked are still being read, and the words replace the dots when a thing
/// lands. A pull names its apps (`ShellChrome.rain(sources:)`); the sweep's
/// slots count themselves in and out (`BridgeRefresh.landingTask`), and the
/// asking ends when the last slot is done.
///
/// Only a pull sets it: an automatic sweep on foreground asks nobody, so no
/// dots stand on a Home nobody pulled. A slot that never ends would hold the
/// dots forever, so they end after `cap` whatever the sweep is doing
/// (`GestureGate`'s rule: a cap is for a stuck flag, not for the work).
@MainActor @Observable
final class SweepAsking {
    static let shared = SweepAsking()

    /// The seats a pull asked that the sweep has not finished with.
    private(set) var sources: Set<String> = []
    @ObservationIgnored private var open = 0
    @ObservationIgnored private var ending: Task<Void, Never>?
    static let cap: Duration = .seconds(12)

    /// A pull asked these seats.
    func asked(_ seats: [String]) {
        sources = Set(seats)
        open = 0
        ending?.cancel()
        ending = Task { [weak self] in
            try? await Task.sleep(for: Self.cap)
            guard !Task.isCancelled else { return }
            self?.sources = []
        }
    }

    /// A sweep slot started: it counts toward ending the asking only if a
    /// pull is asking, so a slot left from an earlier sweep ending cannot
    /// clear the dots before the pull's own reads begin.
    func began() -> Bool {
        guard !sources.isEmpty else { return false }
        open += 1
        return true
    }

    /// A sweep slot ended: the last counted one ends the asking.
    func ended(_ counted: Bool) {
        guard counted else { return }
        open = max(0, open - 1)
        guard open == 0, !sources.isEmpty else { return }
        ending?.cancel()
        sources = []
    }

    /// Whether any of these seats is still being asked.
    func asking(_ seats: some Sequence<String>) -> String? {
        guard !sources.isEmpty else { return nil }
        return seats.first { sources.contains($0) }
    }
}
