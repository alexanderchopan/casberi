import SwiftData
import UIKit

/// **WHAT YOU ASKED HOME, THIS VISIT.** A list stands under your cards, and a
/// row's answer opens under it as a module, so a page's contents are read where
/// you stand. One row is open at a time. Nothing is kept: coming back to the
/// app shuts it.
@MainActor
@Observable
final class HomeChat {
    static let shared = HomeChat()

    enum Ask: Equatable {
        /// A month is its first day.
        case earned(Date)
        case roundUps, linked, following, watchlist, risks
        /// Something you added, landing here as its thread is put away.
        case added(HomeAddPast)

        /// The row of Home's list that opens onto this.
        var row: Row? {
            switch self {
            case .earned: .earned
            case .roundUps: .roundUps
            case .linked: .linked
            case .following: .following
            case .watchlist: .watchlist
            case .risks: .risks
            case .added: nil
            }
        }
    }

    /// Home's list, in its order: your money's figures, then what may need a
    /// look. The month is read by scrolling, so it opens its page.
    enum Row: String, CaseIterable, Identifiable {
        /// Their order on Home. In the second plate: what wants you now, what
        /// moves daily, then what you mostly only check on.
        case month, roundUps, earned, risks, watchlist, following, linked
        var id: String { "homeRow." + rawValue }

        var plate: Plate {
            switch self {
            case .month, .roundUps, .earned: .money
            case .linked, .following, .watchlist, .risks: .watched
            }
        }
    }

    /// What your money did this month, then what you keep an eye on. On one
    /// plate, what a wallet you follow holds stood under what you spent as if
    /// both were yours.
    enum Plate { case money, watched }

    struct Turn: Identifiable, Equatable {
        let id = UUID()
        let ask: Ask
    }

    /// The open row's answer.
    private(set) var trail: [Turn] = []
    /// What you added, under the keys.
    private(set) var landings: [Turn] = []
    var turns: [Turn] { trail + landings }
    var openRow: Row? { trail.first?.ask.row }
    /// What the open row holds is leaving, a moment before the row shuts.
    var shutting: [UUID] = []
    /// The open row gives up its room in one go, not as it is seen to shut.
    @ObservationIgnored var roomAtOnce = false

    /// What Home brings under your eye; closing a row moves nothing. Its own
    /// id, so the same row opened twice is two moves.
    struct Landing: Equatable {
        let id: UUID
        let target: String
        /// A row opened where it was tapped; else what leads the page.
        let inPlace: Bool
        init(target: String, inPlace: Bool = false) {
            id = UUID()
            self.target = target
            self.inPlace = inPlace
        }
    }
    private(set) var latest: Landing?

    /// The rows that stand, as Home drew them, and the plate after the last.
    var rows: [Row] = []
    static let keptID = "homeKept"

    /// Counts each time Home goes back to its cards.
    private(set) var tops = 0

    /// The answer or the row a page was opened from (`HomeTurnPlace`): back
    /// returns to it, since Home is drawn afresh and would stand at its top.
    @ObservationIgnored private(set) var left: String?
    /// How far down the screen it stood, to stand there again.
    @ObservationIgnored private(set) var leftAt: CGFloat?
    /// Home is being put back where you left it, and is not to be seen yet.
    @ObservationIgnored var isPlacing = false
    /// How tall the open row's answer stood, so a Home drawn afresh is laid out
    /// whole at once instead of growing it again.
    @ObservationIgnored var answerTall: CGFloat = 0
    /// What this month came to, fees and all, as its page says it.
    private(set) var monthSpent: Double = 0

    /// Heard here, not on Home: you can leave the app from any page.
    private init() {
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { HomeChat.shared.end() }
        }
    }

    /// How many notes you still keep, and the two people you named last, read
    /// off the body.
    private(set) var notes = 0
    private(set) var people: [Person] = []
    /// Everyone Contacts lists, so the number is the page's own. Kept, so
    /// Home opens on the last count while the list is built again.
    private(set) var peopleCount = UserDefaults.standard.integer(forKey: HomeChat.countKey)
    /// The demo's people are not yours.
    private static var countKey: String { DemoMode.isActive ? "home.contacts.demo.v1" : "home.contacts.v1" }

    /// The list was built (`ContactIndexSources.rebuild`).
    func counted(people count: Int) {
        if count != peopleCount { peopleCount = count }
        if UserDefaults.standard.integer(forKey: Self.countKey) != count { UserDefaults.standard.set(count, forKey: Self.countKey) }
    }
    struct Person: Equatable { let name: String, address: String }

    func readKept(_ context: ModelContext) {
        let mine = NoteSheetSource.keptSource
        let ask = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == mine },
                                         sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        let found = ((try? context.fetch(ask)) ?? []).live.filter { Pinboard.isNote($0) }
        if found.count != notes { notes = found.count }
        // Never your own accounts, nor one you follow: Following says those.
        let own = WalletStore.shared.addresses.map(\.address) + [YourAccountDemo.shownAddress].compactMap { $0 }
        let named = AddressBook.shared.all
            .filter { one in !one.name.isEmpty && !own.contains { WalletWatch.sameAddress($0, one.address) } }
            .map { Person(name: $0.name, address: $0.address) }
        if Array(named.prefix(2)) != people { people = Array(named.prefix(2)) }
    }

    func leaving(_ ask: Ask) {
        leave(turns.last { $0.ask == ask }?.id.uuidString)
    }

    /// A row that opens a page, not a module.
    func leaving(row: Row) { leave(row.id) }

    private func leave(_ place: String?) {
        left = place
        leftAt = place.flatMap { HomeTurnPlace.stands($0) }
    }

    /// The answer to stand on again, while it is still there.
    var returning: String? {
        left.flatMap { place in
            rows.first { $0.id == place }?.id ?? turns.first { $0.id.uuidString == place }.map(target)
        }
    }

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

    /// A row tapped opens in place, and the one that was open shuts; tapped
    /// again it shuts itself.
    func open(_ ask: Ask) {
        guard openRow != ask.row else { trail = []; return }
        trail = [Turn(ask: ask)]
        land()
    }

    /// A row opened from somewhere else on Home (its line in a card): it
    /// opens if it was shut, stays if it was open, and Home goes to it.
    func show(_ ask: Ask) {
        if openRow != ask.row { trail = [Turn(ask: ask)] }
        guard let row = openRow else { return }
        // To the top: it was opened from a card far above, and a move that
        // stops at the row's name leaves all it holds under the screen.
        latest = Landing(target: row.id)
    }

    /// The open row shuts, with another about to open.
    func shut() { trail = [] }

    private func land() {
        guard let row = openRow else { return }
        latest = Landing(target: row.id, inPlace: true)
    }

    /// What the Add thread did, once it is put away: Home goes to its cards,
    /// since it is said right under their keys. Nothing scrolls where
    /// `quietly`: you are on your way to the thing's own page.
    func landed(_ adds: [HomeAddPast], quietly: Bool) {
        guard !adds.isEmpty else { return }
        landings += adds.map { Turn(ask: .added($0)) }
        if !quietly { tops += 1 }
    }

    func putAway(_ id: UUID) {
        trail.removeAll { $0.id == id }
        landings.removeAll { $0.id == id }
    }

    /// Everything opened is shut. Home goes back to its cards only if something
    /// was: a page that shortens under your eye would leave you anywhere.
    func end() {
        returned()
        guard !turns.isEmpty else { return }
        trail = []
        landings = []
        latest = nil
        tops += 1
    }

    /// A charge landed, or the account changed.
    func reread() {
        // A page about one wallet or app narrows the reading: Home's figures
        // are yours, and December said $0 on the way back from someone else's.
        guard SpendingReading.shared.isYours else { return }
        let page = SpendingReading.shared.statement(month: Self.thisMonth()).page
        let spent = page.total + page.feesTotal
        if spent != monthSpent { monthSpent = spent }
    }
}
