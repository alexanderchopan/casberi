import CryptoKit
import Foundation

/// **A SEND NOBODY ANSWERED FOR HOLDS THE NEXT ONE.** Starfish's leader can
/// take a send and its answer be lost on the way back. Sent again, that is
/// other money paid to the same person, so until the leader says what became
/// of the first, nothing more leaves Starfish (Tacit's own wallet does the same).
///
/// Written down by the engine's network door before the bytes leave, so a page
/// that stops or an app that closes meanwhile loses nothing, and crossed off
/// once the leader has answered. It names a spend by the SHA-256 of its bytes,
/// so one it never answered for can still be asked about. No key, no amount.
@MainActor
enum StarfishPosts {
    struct Post: Codable, Equatable {
        let name: String
        /// When it last left.
        var at: Date
    }

    /// What became of one.
    enum Fate: Equatable { case taken, refused, unknown }

    /// How long a post whose answer was lost can still arrive (Tacit's own
    /// `ON_THE_ROAD_MS`): before that, a leader without it proves nothing.
    static let onTheRoad: TimeInterval = 330

    static let key = "tacit.starfish.posts.v1"
    static var store: UserDefaults = .standard
    static private(set) var posts: [Post] = load() {
        didSet { store.set(try? JSONEncoder().encode(posts), forKey: key) }
    }
    /// The bytes of the last one to leave, while this runs: its proof, should
    /// the page that made it stop.
    static private(set) var last: (name: String, payload: String, at: Date)?

    static func load() -> [Post] {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode([Post].self, from: $0) } ?? []
    }

    /// The leader's name for a proven spend, 0x-hex; nil for what is not one.
    nonisolated static func name(_ payload: String) -> String? {
        let hex = Array((payload.hasPrefix("0x") ? payload.dropFirst(2) : payload[...]).utf8)
        guard !hex.isEmpty, hex.count.isMultiple(of: 2) else { return nil }
        func digit(_ c: UInt8) -> UInt8? {
            switch c {
            case 48...57: c - 48
            case 97...102: c - 87
            case 65...70: c - 55
            default: nil
            }
        }
        var bytes = Data(capacity: hex.count / 2)
        for i in stride(from: 0, to: hex.count, by: 2) {
            guard let a = digit(hex[i]), let b = digit(hex[i + 1]) else { return nil }
            bytes.append(a << 4 | b)
        }
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    /// The spend a request hands to `leader`; nil for any other request.
    nonisolated static func payload(_ url: URL, method: String, body: Data?, leader: String) -> String? {
        guard method == "POST", url.absoluteString == leader + "/spend", let body,
              let sent = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return nil }
        return sent["payload"] as? String
    }

    /// About to leave. Whether it had left before with no answer.
    @discardableResult
    static func leaving(_ payload: String, now: Date = .now) -> Bool {
        guard let name = name(payload) else { return false }
        last = (name, payload, now)
        let again = posts.contains { $0.name == name }
        posts = posts.filter { $0.name != name } + [Post(name: name, at: now)]
        return again
    }

    /// Whether `status` is the leader's own word on a post. None, a timeout, a
    /// server in the way or a yes with no number (`numbered`) says nothing. Nor
    /// does a refusal of one that had left before: the first may be why the
    /// second is not wanted.
    nonisolated static func settles(_ status: Int?, numbered: Bool, again: Bool) -> Bool {
        guard let status else { return false }
        if (200..<300).contains(status) { return numbered }
        return !again && (400..<500).contains(status) && status != 408 && status != 429
    }

    static func answered(_ payload: String, status: Int?, numbered: Bool, again: Bool) {
        if settles(status, numbered: numbered, again: again), let name = name(payload) { forget(name) }
    }

    static func forget(_ name: String) {
        if posts.contains(where: { $0.name == name }) { posts.removeAll { $0.name == name } }
    }

    /// What its receipt says. `evicted`: refused only for now, so it is no
    /// longer there, as one the leader does not have.
    nonisolated static func fate(http: Int, status: String?, evicted: Bool, at: Date, now: Date = .now) -> Fate {
        if http == 404 || status == "missing" || (status == "refused" && evicted) {
            return now.timeIntervalSince(at) >= onTheRoad ? .refused : .unknown
        }
        guard (200..<300).contains(http), let status else { return .unknown }
        return status == "refused" ? .refused : .taken
    }

    /// Asks after each. `told` hears the fate of any that is known now.
    static func settle(ask: (Post) async -> Fate, told: (Post, Fate) async -> Void) async {
        for post in posts {
            let fate = await ask(post)
            // Left again, or crossed off, while it was asked about.
            guard fate != .unknown, posts.contains(post) else { continue }
            forget(post.name)
            await told(post, fate)
        }
    }
}
