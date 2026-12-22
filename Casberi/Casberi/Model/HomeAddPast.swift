import Foundation

/// **THE + THREAD STAYS (owner, 2026-12-22: "keep the thread").** What you
/// added before stands above the question, as an earlier day stands above
/// today's in Messages: your reply, then the thing it made, which still
/// opens. Kept on this phone alone, the newest `cap`; the demo's are never
/// written.
struct HomeAddPast: Codable, Equatable, Identifiable {
    /// Whose face says it (`HomeAddFace`).
    enum Face: Codable, Equatable {
        case wallet(String), app(String), token(String), plan(String), person(String)
    }
    /// The page the thing has, where it has one.
    enum Page: Codable, Equatable {
        case wallet(String), app(String), token(String), plans, contact(String), note(UUID)
    }

    var id = UUID()
    var at = Date.now
    /// Your reply: "Track a subscription".
    let asked: String
    /// Where it ended: "Netflix renews on Friday, $15".
    let ended: String
    var face: Face?
    var page: Page?
}

enum HomeAddPastRules {
    static let key = "home.add.past"
    static let cap = 30

    static func adding(_ one: HomeAddPast, to past: [HomeAddPast]) -> [HomeAddPast] {
        Array((past + [one]).suffix(cap))
    }

    static func decode(_ data: Data?) -> [HomeAddPast] {
        data.flatMap { try? JSONDecoder().decode([HomeAddPast].self, from: $0) } ?? []
    }

    /// The days the thread ran on, oldest first, each with what it added.
    static func days(_ past: [HomeAddPast], calendar: Calendar = .current) -> [(day: Date, adds: [HomeAddPast])] {
        var out: [(day: Date, adds: [HomeAddPast])] = []
        for one in past.sorted(by: { $0.at < $1.at }) {
            let day = calendar.startOfDay(for: one.at)
            if out.last?.day == day { out[out.count - 1].adds.append(one) } else { out.append((day, [one])) }
        }
        return out
    }
}

@MainActor @Observable final class HomeAddPastStore {
    static let shared = HomeAddPastStore()

    private(set) var past: [HomeAddPast]
    /// The demo's, for this launch only.
    private var demo: [HomeAddPast] = []
    /// `-homeAddPastSample`'s, drawn first and never written.
    private var sample: [HomeAddPast] = []

    var shown: [HomeAddPast] { sample + (DemoMode.isActive ? demo : past) }

    private init() {
        past = HomeAddPastRules.decode(UserDefaults.standard.data(forKey: HomeAddPastRules.key))
        #if DEBUG
        // `-homeAddPastSample YES`: three earlier adds, for a screenshot.
        if UserDefaults.standard.bool(forKey: "homeAddPastSample") {
            let day: TimeInterval = 24 * 3600
            sample = [
                HomeAddPast(at: .now.addingTimeInterval(-9 * day), asked: "Follow a wallet", ended: "Following vitalik.eth",
                            face: .wallet("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"),
                            page: .wallet("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045")),
                HomeAddPast(at: .now.addingTimeInterval(-day), asked: "Track a subscription",
                            ended: "Netflix renews on Friday, $15", face: .plan("Netflix"), page: .plans),
                HomeAddPast(at: .now.addingTimeInterval(-day + 60), asked: "Watch a token", ended: "Watching SOL",
                            face: .token("SOL"), page: nil),
            ]
            NSLog("homeAddPastSample: %d", sample.count)
        }
        #endif
    }

    func keep(_ one: HomeAddPast) {
        if DemoMode.isActive { demo = HomeAddPastRules.adding(one, to: demo); return }
        past = HomeAddPastRules.adding(one, to: past)
        if let data = try? JSONEncoder().encode(past) { DefaultsWrite.set(data, forKey: HomeAddPastRules.key) }
    }
}

/// **WHAT YOU ADDED LANDS ON HOME (owner, 2026-12-22).** The + thread put
/// away on the thing it made: Home says it once, under the card, and it
/// leaves by itself. Never kept.
@MainActor @Observable final class HomeJustAdded {
    static let shared = HomeJustAdded()

    struct Added: Equatable, Identifiable {
        let id = UUID()
        let face: HomeAddPast.Face?
        let words: String
        let page: HomeAddPast.Page?
    }

    var added: Added?
    /// How long it stands before it leaves.
    static let stays: Duration = .seconds(8)
}
