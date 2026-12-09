import Foundation

/// **HOW OFTEN A BUNDLER REFUSES A SEND, COUNTED ON THE PHONE (2026-12-08,
/// `docs/specs/best-wallet-spec.md`, "The bundler").** Every send your
/// account makes goes through a public, keyless bundler: Pimlico's, which
/// its own docs call "for testing and prototyping" and cap at 20 requests a
/// minute per IP, then Candide's where there is one. Whether that is good
/// enough was a guess. This counts it: for each bundler, how many sends it
/// was asked to carry and how many it turned away for its own reasons (no
/// answer, a rate limit, a 5xx), so the day one send in a hundred is refused
/// is a number read off a phone, not an argument.
///
/// **What is NOT a refusal.** An answer about the operation itself (an `AA`
/// code, a bad signature) is the bundler working: the next one would say the
/// same, and `YourAccountChain.bundler` stops there. It counts as a send
/// asked, never as one refused.
///
/// The tally stays on the phone (`UserDefaults`, this key); nothing sends it
/// anywhere. `-bundlerTallyProbe YES` prints it.
enum BundlerTally {
    struct Count: Codable, Equatable {
        var asked = 0
        var refused = 0
    }

    static let key = "bundlerTally.v1"
    /// The one call that is a send; pricing, receipts and gas prices are not.
    static let sendMethod = "eth_sendUserOperation"
    /// Sends before a share means anything.
    static let floor = 100

    // MARK: - Pure

    /// An answer about the operation, which every bundler would give.
    static func isOperations(_ error: String) -> Bool {
        error.contains("AA") || error.lowercased().contains("signature")
    }

    /// Whether this ask was turned away for the bundler's own reasons.
    static func isRefusal(answered: Bool, error: String?) -> Bool {
        if answered { return false }
        if let error, isOperations(error) { return false }
        return true
    }

    static func adding(_ tally: [String: Count], host: String, refused: Bool) -> [String: Count] {
        var out = tally
        var count = out[host] ?? Count()
        count.asked += 1
        if refused { count.refused += 1 }
        out[host] = count
        return out
    }

    /// One send in a hundred refused, over at least `floor` sends: the day
    /// the spec says to take a key.
    static func pastOneInHundred(_ count: Count) -> Bool {
        count.asked >= floor && count.refused * 100 >= count.asked
    }

    /// "public.pimlico.io · 212 sends · 3 refused", busiest first.
    static func lines(_ tally: [String: Count]) -> [String] {
        tally.sorted { ($0.value.asked, $1.key) > ($1.value.asked, $0.key) }.map { host, count in
            "\(host) · \(count.asked) sends · \(count.refused) refused" + (pastOneInHundred(count) ? " · past 1 in 100" : "")
        }
    }

    // MARK: - Kept

    private static let lock = NSLock()
    private static var cache: [String: Count]?

    static func snapshot(in defaults: UserDefaults = .standard) -> [String: Count] {
        lock.lock()
        if let cache { lock.unlock(); return cache }
        lock.unlock()
        let read = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([String: Count].self, from: $0) } ?? [:]
        lock.lock()
        defer { lock.unlock() }
        if let cache { return cache }
        cache = read
        return read
    }

    /// One ask of one bundler. Only a send is counted.
    static func record(url: String, method: String, answered: Bool, error: String?, in defaults: UserDefaults = .standard) {
        guard method == sendMethod, let host = URL(string: url)?.host else { return }
        let before = snapshot(in: defaults)
        lock.lock()
        let now = adding(cache ?? before, host: host, refused: isRefusal(answered: answered, error: error))
        cache = now
        lock.unlock()
        // The write leaves the lock first (prd §721, `defaults-lock-audit.py`).
        if let data = try? JSONEncoder().encode(now) { DefaultsWrite.set(data, forKey: key, in: defaults) }
    }
}
