import SwiftData
import UIKit

/// **WHAT YOU ASKED HOME, THIS VISIT.** The + opens a list under Home's
/// messages, and a row's answer opens under it as a module, so a page's
/// contents are read where you stand. One row is open at a time. Nothing is
/// kept: coming back to the app starts it over, and Home at rest is your money,
/// what it did and what needs you.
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

        /// The row of Home's list that opens onto this.
        var row: Row? {
            switch self {
            case .statement: .month
            case .earned: .earned
            case .roundUps: .roundUps
            case .following: .following
            case .watchlist: .watchlist
            case .risks: .risks
            case .places, .fees, .subscriptions, .added: nil
            }
        }
    }

    /// Home's list, in its order: your money's figures, then what may need a look.
    enum Row: String, CaseIterable, Identifiable {
        case month, roundUps, earned, following, watchlist, risks
        var id: String { "homeRow." + rawValue }
    }

    struct Turn: Identifiable, Equatable {
        let id = UUID()
        let ask: Ask
        /// The month as read, so no body adds one up.
        var month: SpendingReading.Statement?
    }

    /// The + is an ✕, and Home has slid up to its messages.
    private(set) var listOpen = false
    /// The rows stay until Home is back over them, so closing never drops the
    /// page from under your eye (`HomeChatFollows`).
    private(set) var listStands = false
    /// When it opened: its rows are dealt from here.
    private(set) var openedAt: Date?

    /// The open row's answer, then what you asked inside it.
    private(set) var trail: [Turn] = []
    /// What the + made, after the list.
    private(set) var landings: [Turn] = []
    var turns: [Turn] { trail + landings }
    var openRow: Row? { trail.first?.ask.row }
    /// What the open row holds is leaving, a moment before the row shuts.
    var shutting: [UUID] = []
    /// The open row gives up its room in one go, not as it is seen to shut.
    @ObservationIgnored var shutsAtOnce = false

    /// What Home brings under your eye; closing a row moves nothing. Its own
    /// id, so the same row opened twice is two moves.
    struct Landing: Equatable {
        let id: UUID
        let target: String
        /// What stands under an open row, for a row opened in place.
        let after: String?
        init(target: String, after: String? = nil) {
            id = UUID()
            self.target = target
            self.after = after
        }
    }
    private(set) var latest: Landing?

    /// The rows that stand, as Home drew them, and the plate after the last.
    var rows: [Row] = []
    static let keptID = "homeKept"

    /// How tall Home's messages stand, so the list can fill the rest of the
    /// screen and the cards have somewhere to go.
    var messagesTall: CGFloat = 0
    /// The page's height between its bars.
    var screenTall: CGFloat = 0
    var needsTall: CGFloat = 0

    /// The answer a page was opened from: back returns to it, since Home is
    /// drawn afresh and would stand at its top.
    @ObservationIgnored private(set) var left: UUID?
    /// How far down the screen it stood, to stand there again.
    @ObservationIgnored private(set) var leftAt: CGFloat?
    /// Home is being put back where you left it, and is not to be seen yet.
    @ObservationIgnored var isPlacing = false
    /// How tall the open row's answer stood, so a Home drawn afresh is laid out
    /// whole at once instead of growing it again.
    @ObservationIgnored var answerTall: CGFloat = 0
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
    private(set) var notes = 0
    private(set) var people: [Person] = []
    private(set) var peopleCount = 0
    struct Person: Equatable { let name: String, address: String }

    func readKept(_ context: ModelContext) {
        let mine = NoteSheetSource.keptSource
        let ask = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == mine },
                                         sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        let found = ((try? context.fetch(ask)) ?? []).live.filter { Pinboard.isNote($0) }
        let newest = found.first { !NoteLock.isLocked($0) && !$0.title.isEmpty }?.title
        if newest != note { note = newest }
        if found.count != notes { notes = found.count }
        // Never your own accounts, nor one you follow: Following says those.
        let own = WalletStore.shared.addresses.map(\.address) + [YourAccountDemo.shownAddress].compactMap { $0 }
        let named = AddressBook.shared.all
            .filter { one in !one.name.isEmpty && !own.contains { WalletWatch.sameAddress($0, one.address) } }
            .map { Person(name: $0.name, address: $0.address) }
        if Array(named.prefix(2)) != people { people = Array(named.prefix(2)) }
        if named.count != peopleCount { peopleCount = named.count }
    }

    func leaving(_ ask: Ask) {
        left = turns.last { $0.ask == ask }?.id
        leftAt = left.flatMap { HomeTurnPlace.stands($0.uuidString) }
    }

    /// The answer to stand on again, while it is still there.
    var returning: String? { left.flatMap { id in turns.first { $0.id == id }.map(target) } }

    /// Where Home lands for an answer: a row's own stands under the row.
    private func target(_ turn: Turn) -> String {
        turn.id == trail.first?.id ? turn.ask.row?.id ?? turn.id.uuidString : turn.id.uuidString
    }

    /// Home was asked to land somewhere else, or has landed.
    func returned() {
        left = nil
        leftAt = nil
    }

    static func thisMonth(_ now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .month, for: now)?.start ?? now
    }

    func has(_ ask: Ask) -> Bool { turns.contains { $0.ask == ask } }

    // MARK: The list

    func toggleList() { listOpen ? closeList() : openList() }

    func openList() {
        guard !listOpen else { return }
        openedAt = .now
        listStands = true
        listOpen = true
    }

    func closeList() {
        listOpen = false
        returned()
    }

    /// Home is back over the list: nothing of it is kept.
    func cleared() {
        guard !listOpen else { return }
        listStands = false
        trail = []
        landings = []
        latest = nil
    }

    /// A row tapped opens in place, and the one that was open shuts; tapped
    /// again it shuts itself.
    func open(_ ask: Ask) {
        guard openRow != ask.row else { trail = []; return }
        trail = [turn(ask)]
        land()
    }

    /// The open row shuts, with another about to open.
    func shut() { trail = [] }

    /// Asked from inside the open row, it is answered under it. Asked again it
    /// is answered again at the foot, never twice above.
    func ask(_ ask: Ask) {
        guard !trail.isEmpty else { open(ask); return }
        if trail.first?.ask == ask {
            trail = Array(trail.prefix(1))
        } else {
            trail.removeAll { $0.ask == ask }
            trail.append(turn(ask))
        }
        land()
    }

    private func turn(_ ask: Ask) -> Turn {
        Turn(ask: ask, month: ask.month.map { SpendingReading.shared.statement(month: $0) })
    }

    private func land() {
        guard let row = openRow, trail.count == 1 else { latest = trail.last.map { Landing(target: target($0)) }; return }
        let after = rows.firstIndex(of: row).flatMap { $0 + 1 < rows.count ? rows[$0 + 1].id : nil }
        latest = Landing(target: row.id, after: after ?? Self.keptID)
    }

    /// What the + thread did, once it is put away. Nothing scrolls where
    /// `quietly`: you are on your way to the thing's own page.
    func landed(_ adds: [HomeAddPast], quietly: Bool) {
        guard !adds.isEmpty else { return }
        landings += adds.map { Turn(ask: .added($0)) }
        if !quietly { latest = landings.last.map { Landing(target: target($0)) } }
    }

    func putAway(_ id: UUID) {
        trail.removeAll { $0.id == id }
        landings.removeAll { $0.id == id }
    }

    func end() {
        guard listStands || !turns.isEmpty else { return }
        closeList()
        cleared()
    }

    /// A charge landed, or the account changed: every answer says it.
    func reread() {
        // A page about one wallet or app narrows the reading: Home's figures
        // are yours, and December said $0 on the way back from someone else's.
        guard SpendingReading.shared.isYours else { return }
        let page = SpendingReading.shared.statement(month: Self.thisMonth()).page
        let spent = page.total + page.feesTotal
        if spent != monthSpent { monthSpent = spent }
        for i in trail.indices {
            guard let month = trail[i].ask.month else { continue }
            let next = SpendingReading.shared.statement(month: month)
            if next != trail[i].month { trail[i].month = next }
        }
    }
}
