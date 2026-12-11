import BackgroundTasks
import Foundation

/// **A DEPOSIT INTO AZTEC IS CLAIMED WHILE CASBERI IS SHUT (2026-12-11, the
/// Aztec spec's item 3).** Money moved into Aztec waits "On its way" until its
/// claim is proved on this phone, and claims ran only while Casberi was open
/// (`AztecArrivals.follow`, the Wallet opening), so a deposit left behind its
/// sheet sat there until the next open. A processing task asks iOS for a few
/// minutes, online, while something is waiting: it wakes the engine, claims
/// what Aztec has carried, and reads the account, which says "Received …
/// privately on Aztec" the way an open app does.
///
/// iOS decides if and when it runs; it never runs on the Simulator, and the
/// engine's web view in the background is UNMEASURED on a phone, as it is for
/// Railgun's (`RailgunSyncTask`). Not tied to power: a claim is one proof
/// (3–6 s on an iPhone 17 Pro Max), and money waiting is worth a few seconds.
enum AztecClaimTask {
    static let taskID = "com.casberi.app.aztecclaim"

    /// Registered once at launch (CasberiApp.init), beside the wallet's tasks.
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let processing = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false); return
            }
            handle(processing)
        }
    }

    /// Asked for on background, only while a deposit or gas top-up waits.
    @MainActor
    static func schedule() {
        guard AztecProver.isAvailable, !DemoMode.isActive, AztecArrivals.waiting else { return }
        let request = BGProcessingTaskRequest(identifier: taskID)
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 2 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGProcessingTask) {
        let done = Once()
        let work = Task { @MainActor in
            _ = await AztecAccountStore.shared.refresh()
            await AztecArrivals.settle()
            _ = await AztecAccountStore.shared.refresh()
            await AztecArrivals.tellReadyExits()
            NSLog("aztecClaim| background | still waiting: %@", AztecArrivals.waiting ? "yes" : "no")
            // Something still waiting (its message not on Aztec yet) asks again.
            schedule()
            done.run { task.setTaskCompleted(success: !Task.isCancelled) }
        }
        task.expirationHandler = {
            work.cancel()
            Task { @MainActor in schedule() }
            done.run { task.setTaskCompleted(success: false) }
        }
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var ran = false
        func run(_ body: () -> Void) {
            lock.lock(); defer { lock.unlock() }
            guard !ran else { return }
            ran = true
            body()
        }
    }
}
