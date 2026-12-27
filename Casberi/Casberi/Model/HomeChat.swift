import SwiftData
import UIKit

/// **WHAT YOU ASKED HOME, THIS VISIT.** Each of Home's replies becomes your
/// message, and its answer lands under it as a module, so a page's contents
/// are read in the conversation. Nothing is kept: coming back to the app
/// starts it over, and Home at rest is one screen.
@MainActor
@Observable
final class HomeChat {
    static let shared = HomeChat()

    /// A month is its first day; every statement says which one it is, so an
    /// answer about December still says December once November is asked.
    enum Ask: Equatable {
        case statement(Date), places(Date), fees(Date), earned(Date), subscriptions
        case roundUps, following, watchlist, risks
        /// Something the + made, landing here as it is put away.
        case added(HomeAddPast)

        var month: Date? {
            switch self {
            case .statement(let m), .places(let m), .fees(let m), .earned(let m): m
            default: nil
            }
        }
    }

    struct Turn: Identifiable, Equatable {
        let id = UUID()
        let ask: Ask
        /// The month as read, so no body adds one up.
        var month: SpendingReading.Statement?
    }

    private(set) var turns: [Turn] = []
    /// The answer just given, which Home scrolls to; putting one away moves
    /// nothing.
    private(set) var latest: UUID?

    /// The answer a page was opened from: back returns to it, since Home is
    /// drawn afresh and would stand at its top.
    @ObservationIgnored private(set) var left: UUID?
    /// This month's Spent, fees and all, as its answer says it: the reply's
    /// own figure.
    private(set) var monthSpent: Double = 0

    /// Heard here, not on Home: you can leave the app from any page.
    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { HomeChat.shared.end() }
        }
    }

    /// Your newest note's first line, and the two people you named last, read
    /// off the body. A locked note says nothing here.
    private(set) var note: String?
    private(set) var people: [Person] = []
    struct Person: Equatable { let name: String, address: String }

    func readKept(_ context: ModelContext) {
        let mine = NoteSheetSource.keptSource
        var ask = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == mine },
                                         sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        ask.fetchLimit = 24
        let found = ((try? context.fetch(ask)) ?? []).live
        let newest = found.first { Pinboard.isNote($0) && !NoteLock.isLocked($0) && !$0.title.isEmpty }?.title
        if newest != note { note = newest }
        // Never your own accounts, nor one you follow: Following says those.
        let own = WalletStore.shared.addresses.map(\.address) + [YourAccountDemo.shownAddress].compactMap { $0 }
        let named = AddressBook.shared.all.lazy
            .filter { one in !one.name.isEmpty && !own.contains { WalletWatch.sameAddress($0, one.address) } }
            .prefix(2).map { Person(name: $0.name, address: $0.address) }
        if Array(named) != people { people = Array(named) }
    }

    func leaving(_ ask: Ask) { left = turns.last { $0.ask == ask }?.id }

    /// The answer to stand on again, while it is still there.
    var returning: UUID? { left.flatMap { id in turns.contains { $0.id == id } ? id : nil } }

    /// Home was asked to land somewhere else, or has landed.
    func returned() { left = nil }

    static func thisMonth(_ now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .month, for: now)?.start ?? now
    }

    func has(_ ask: Ask) -> Bool { turns.contains { $0.ask == ask } }

    /// Asked again, it is answered again at the foot, never twice above.
    func ask(_ ask: Ask) {
        turns.removeAll { $0.ask == ask }
        turns.append(Turn(ask: ask, month: ask.month.map { SpendingReading.shared.statement(month: $0) }))
        latest = turns.last?.id
    }

    /// What the + thread did, once it is put away. Nothing scrolls where
    /// `quietly`: you are on your way to the thing's own page.
    func landed(_ adds: [HomeAddPast], quietly: Bool) {
        guard !adds.isEmpty else { return }
        turns += adds.map { Turn(ask: .added($0)) }
        if !quietly { latest = turns.last?.id }
    }

    func putAway(_ id: UUID) { turns.removeAll { $0.id == id } }

    func end() {
        guard !turns.isEmpty else { return }
        turns = []
        latest = nil
        left = nil
    }

    /// A charge landed, or the account changed: every answer says it.
    func reread() {
        let page = SpendingReading.shared.statement(month: Self.thisMonth()).page
        let spent = page.total + page.feesTotal
        if spent != monthSpent { monthSpent = spent }
        for i in turns.indices {
            guard let month = turns[i].ask.month else { continue }
            let next = SpendingReading.shared.statement(month: month)
            if next != turns[i].month { turns[i].month = next }
        }
    }
}
