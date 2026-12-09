import Foundation

/// **An ask ends when it is answered where it lives (best-wallet spec, 42).**
/// GitHub's `/notifications` lists unread threads only, and GitHub marks a
/// thread read once you open it there, review it or answer it. So each sweep
/// records which notification ids GitHub still lists, and an ask GitHub no
/// longer lists has been seen to on GitHub: it leaves Needs you at once,
/// instead of standing out its week (`WorkAsk.window`).
///
/// The list is one page of 30. An id missing from a FULL page may only have
/// fallen off its end, so only a thread newer than the page's oldest counts
/// as answered; on a page short of 30, every missing id does. With no
/// reading yet, nothing is answered and the week stands.
///
/// Read-only, as the bridge is (prd §67): Casberi never marks a thread read.
enum GitHubUnread {
    struct Reading: Codable, Equatable {
        var ids: Set<String>
        /// The page held every unread thread.
        var complete: Bool
        /// The oldest thread on a full page.
        var oldest: Date?
    }

    static let pageSize = 30
    private static let key = "github.unreadNotifications.v1"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: Reading??

    /// What one page says, pure.
    static func reading(ids: [String], updated: [Date], pageSize: Int = pageSize) -> Reading {
        let complete = ids.count < pageSize
        return Reading(ids: Set(ids), complete: complete, oldest: complete ? nil : updated.min())
    }

    /// Whether a stored notification has been answered, by a reading, pure.
    static func answered(id: String, at: Date, by reading: Reading?) -> Bool {
        guard let reading, !reading.ids.contains(id) else { return false }
        if reading.complete { return true }
        guard let oldest = reading.oldest else { return false }
        return at >= oldest
    }

    /// Keep a sweep's page. Written outside the lock (`DefaultsWrite`, §721).
    static func record(_ reading: Reading) {
        lock.lock(); cached = .some(reading); lock.unlock()
        if let data = try? JSONEncoder().encode(reading) {
            DefaultsWrite.set(data, forKey: key)
        }
    }

    /// The answered rule over the kept reading, for a row's ref
    /// (`gh:notif:<id>`). Any other ref is never answered here.
    static func answered(_ ref: String?, at: Date) -> Bool {
        guard let ref, ref.hasPrefix("gh:notif:") else { return false }
        return answered(id: String(ref.dropFirst("gh:notif:".count)), at: at, by: current)
    }

    private static var current: Reading? {
        lock.lock()
        if let hit = cached { lock.unlock(); return hit }
        lock.unlock()
        let read = UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(Reading.self, from: $0) }
        lock.lock(); cached = .some(read); lock.unlock()
        return read
    }
}
