import SwiftUI
import SwiftData

/// What you follow, drawn (prd §1118): the box, a row and one thing's sheet,
/// in the Subscriptions anatomy (§1117) so a feed in Reading, a channel in
/// Media and a repo in Work read like a plan in the Wallet and a list in Day.

extension Following.Room {
    /// The tile's name: what is listed. Work watches; the rest subscribe.
    var tileWord: String {
        String(localized: "Following")
    }

    /// The first row's words, and its tray's title (prd §1120): what the
    /// act really is. A feed is followed — nothing exists until you add it,
    /// so there is nothing to "track", and "subscribe" reads as signing up
    /// with the publisher or paying. Work watches.
    var verb: String {
        switch self {
        // One verb in both rooms (user, 2026-10-05: "follow a feed … we can
        // use it in both places"): a channel and a show are feeds too.
        // Each tray says what it follows, as its row does (prd §1204,
        // §1217): a site, or a channel or show.
        case .reading: String(localized: "Follow a site")
        case .media:   String(localized: "Follow a channel or show")
        case .work:    String(localized: "Follow something")
        }
    }

    /// The verb's undo, in every room (prd §1121); §1117's Track keeps
    /// Stop tracking.
    var stopWord: String {
        String(localized: "Stop following")
    }

    /// "13 new a month" — the box's statement. Reading counts no posts
    /// (user, 2026-10-06: "nobody cares that there has been N articles by a
    /// source you follow especially when you can't get back to those
    /// specific articles"), so its box states what you follow.
    func statement(_ month: Int, following: Int) -> String {
        switch self {
        case .reading: count(following)
        case .media:   String(localized: "\(month) new a month")
        case .work:    month == 1 ? String(localized: "1 update a month") : String(localized: "\(month) updates a month")
        }
    }

    /// "8 updates" — a row's figure, thirty days. nil in Reading, which
    /// counts no posts.
    func figure(_ count: Int) -> String? {
        switch self {
        case .reading: nil
        case .media:   String(localized: "\(count) new")
        case .work:    count == 1 ? String(localized: "1 update") : String(localized: "\(count) updates")
        }
    }

    /// "12 subscriptions" / "7 watching" — the box's line.
    func count(_ n: Int) -> String {
        self == .work ? String(localized: "\(n) following") : String(localized: "\(n) subscriptions")
    }

    /// The empty box's words.
    var emptyWords: String {
        switch self {
        case .reading: String(localized: "Sites you follow, and how often they post")
        case .media:   String(localized: "Channels, shows and boards you follow")
        case .work:    String(localized: "Repos, packages and models you follow")
        }
    }
}

/// The box: what arrived in thirty days, how many you follow, then the
/// five-week calendar looking back, each one's face on the days it posted —
/// the Wallet's box (§1105) with posts for renewals.
struct FollowingFigure: View {
    let room: Following.Room
    let items: [Following.Item]

    var body: some View {
        let month = items.reduce(0) { $0 + $1.lastMonth }
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: room.statement(month, following: items.count))
                .dsText(.heading24).monospacedDigit().foregroundStyle(DS.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            let line = Self.line(room, items)
            if !line.isEmpty {
                Text(verbatim: line)
                    .foregroundStyle(DS.textTertiary)
                    .dsText(.subhead12)
                    .lineLimit(1)
            }
            Spacer(minLength: DS.Space.s1)
            WalletCalendar(marks: Self.marks(items), looksBack: true, counts: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    /// "12 subscriptions"; Reading's statement already says the count.
    static func line(_ room: Following.Room, _ items: [Following.Item]) -> String {
        room == .reading ? "" : room.count(items.count)
    }

    /// ONE MARK PER FEED PER DAY, IN ITS OWN FACE (prd §1144, user: "the
    /// calendar in the reading room looks horrible"; "it should look like
    /// the other calendars"): a feed's posts are many a day, so marking each
    /// filled every day with a letter and a post count; the day's figure now
    /// counts the feeds that wrote, and each wears its row's picture.
    static func marks(_ items: [Following.Item], now: Date = .now) -> [WalletCalendar.Mark] {
        let from = WalletCalendar.window(now: now, looksBack: true).start
        let cal = Calendar.current
        // The RAREST feed first, so it takes its day: a blog that writes
        // twice a month shows on the day it wrote, where a feed that posts
        // every day would otherwise take every day (prd §1144, user: "RSS
        // icon i guess is on every day and the other blogs aren't").
        let rarest = items.sorted {
            $0.arrivals.prefix(while: { $0 >= from }).count < $1.arrivals.prefix(while: { $0 >= from }).count
        }
        return rarest.flatMap { item in
            var days: [Date] = []
            for at in item.arrivals.prefix(while: { $0 >= from }) {
                let day = cal.startOfDay(for: at)
                if days.last != day { days.append(day) }
            }
            return days.map { day in
                WalletCalendar.Mark(id: "\(item.id)#\(Int(day.timeIntervalSince1970))", day: day,
                                    face: item.seat, url: item.avatar)
            }
        }
    }
}

/// One thing followed: its face, its name, how often · when it last posted ·
/// where it comes from, and its thirty days at the trailing edge.
struct FollowingRow: View {
    let room: Following.Room
    let item: Following.Item

    var body: some View {
        SubscriptionRow(name: item.name, line: Text(verbatim: Self.line(room, item)), face: item.avatar) {
            if let figure = room.figure(item.lastMonth) {
                Text(verbatim: figure)
                    .dsText(.price17).monospacedDigit()
                    .foregroundStyle(item.lastMonth > 0 ? DS.textPrimary : DS.textTertiary)
            }
        }
    }

    /// "About weekly · Last Oct 4 · Paid in Wallet". A room that reads from
    /// several apps names the app; a follow nothing landed for says so.
    static func line(_ room: Following.Room, _ item: Following.Item) -> String {
        var parts: [String] = []
        if room != .reading || item.seat != "RSS" { parts.append(item.seat) }
        if let cadence = Following.cadenceWords(item.cadenceDays) { parts.append(cadence) }
        if let last = item.last {
            parts.append(String(localized: "Last \(WalletSubscriptionRow.day(last))"))
        } else {
            parts.append(String(localized: "Nothing yet"))
        }
        if FollowingReading.shared.planIDs[item.id] != nil { parts.append(String(localized: "Paid in Wallet")) }
        return parts.joined(separator: " · ")
    }
}

/// One thing's sheet: how often it posts, the facts, the service's other
/// page (its plan in the Wallet — named, never priced, §1113), its site, then Stop tracking for a follow kept here.
struct FollowingSheet: View {
    let id: String
    let room: Following.Room
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var modelContext
    @Environment(BridgeStore.self) private var store
    @Environment(ShellChrome.self) private var chrome
    @State private var confirmingStop = false
    /// Its three newest, read once the sheet is up (prd §1325, §628).
    @State private var recent: [Thing] = []
    @State private var opened: Thing?
    /// The repos followed on GitHub, read with the sheet, for the cap's line.
    @State private var watchedRepos: [String] = []
    @Bindable private var githubFeeds = GitHubFeeds.shared
    /// Inside a sheet's stack the next step pushes (prd §1315).
    @Environment(\.dsInSheetStack) private var inSheetStack

    private var item: Following.Item? { FollowingReading.shared.item(id) }

    var body: some View {
        ScrollView {
            if let item { content(item) }
        }
        .subscriptionSheet()
        .task(id: id) {
            await ServiceLinks.shared.refresh(modelContext, seats: store.bridges.map(\.name))
            FollowingReading.shared.refresh(room, context: modelContext)
            loadRecent()
            watchedRepos = GitHubRepoWatch.watchedRepos(context: modelContext)
        }
        .dsOneSheet(item: $opened, pushes: { _ in inSheetStack }) { thing in
            ThingSheetView(thing: thing)
        }
        .confirmationDialog(Text(verbatim: "\(room.stopWord) \(item?.name ?? "")?"), isPresented: $confirmingStop,
                            titleVisibility: .visible) {
            Button(room.stopWord, role: .destructive) {
                if let item { FollowingReading.shared.stop(item, context: modelContext) }
                dismiss()
            }
        } message: {
            if let item, FollowingReading.prunes(item.seat) { Text("What it brought in goes with it.") }
        }
    }

    private func content(_ item: Following.Item) -> some View {
        SubscriptionPage(name: item.name, face: item.avatar, statement: statement(item),
                         facts: facts(item), doors: doors(item)) {
            if let repo = Self.githubRepo(item) { releasesOnly(repo) }
            // EVERYTHING FROM IT, NEWEST FIRST (prd §1325): a thing's From
            // card leads here, so the page answers "what is this source".
            if !recent.live.isEmpty {
                SheetCard(name: String(localized: "Recent")) {
                    ForEach(recent.keyed) { row in
                        if let thing = row.live { recentRow(thing, item: item) }
                    }
                }
            }
        }
    }

    /// `owner/repo` for a followed GitHub repo, nil for anything else.
    static func githubRepo(_ item: Following.Item) -> String? {
        guard item.seat == "GitHub", let page = item.page,
              let path = GitHubLinks.repoPath(fromWebURL: page),
              path.split(separator: "/").count == 2 else { return nil }
        return path
    }

    /// Releases only, for this repo (2026-12-06). Off, a repo past the cap
    /// brings releases anyway, and the line says so rather than leaving a
    /// switch that does nothing.
    private func releasesOnly(_ repo: String) -> some View {
        let on = githubFeeds.isReleasesOnly(repo: repo)
        let capped = !on && !watchedRepos.isEmpty
            && !GitHubFeeds.openWorkRepos(watchedRepos, releasesOnly: githubFeeds.releasesOnlyRepos)
                .contains(repo.lowercased())
        return SheetCard(name: String(localized: "Updates")) {
            DSToggleRow(
            title: Text("Releases only"),
            detail: capped
                ? Text("Only \(GitHubFeeds.openWorkCap) repos bring issues and pull requests, the first by name; this one brings releases.")
                : Text("Its new releases, not its issues and pull requests."),
            detailTone: capped ? DS.attentionInk : DS.textTertiary,
            isOn: Binding(get: { on }, set: { new in
                githubFeeds.setReleasesOnly(new, repo: repo)
                DSHaptic.tap()
                Task { _ = await TokenIngest.refresh(.github, context: modelContext) }
            }))
            .padding(.vertical, DS.Space.s2)
        }
    }

    private func recentRow(_ thing: Thing, item: Following.Item) -> some View {
        Button { opened = thing } label: {
            DSFeedRow(name: thing.title,
                      line: Text(verbatim: thing.capturedAt.formatted(date: .abbreviated, time: .omitted))) {
                SubscriptionFace(name: item.name, url: item.avatar)
            } trailing: { EmptyView() }
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }

    /// Its newest three: the app's newest rows that the follow owns, by the
    /// rule the list counts with (`FollowingReading.owner`).
    private func loadRecent() {
        guard let item else { return }
        let seat = item.seat
        var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.source == seat },
                                       sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 400
        let reading = FollowingReading.shared
        recent = Array(((try? modelContext.fetch(d)) ?? []).live.filter { thing in
            reading.owner(source: thing.source, handle: thing.authorHandle, ref: thing.sourceRef,
                          link: thing.content)?.0.id == item.id
        }.prefix(3))
    }

    private func statement(_ item: Following.Item) -> SubscriptionStatement? {
        if let cadence = Following.cadenceWords(item.cadenceDays) {
            return SubscriptionStatement(figure: cadence)
        }
        guard let figure = room.figure(item.lastMonth) else { return nil }
        return SubscriptionStatement(figure: figure, word: String(localized: "this month"))
    }

    private func facts(_ item: Following.Item) -> [SubscriptionFact] {
        var out: [SubscriptionFact] = []
        if let last = item.last {
            out.append(.init(String(localized: "Last one"), last.formatted(.dateTime.month(.wide).day())))
        }
        if let since = item.since {
            out.append(.init(String(localized: "Since"), since.formatted(.dateTime.month(.wide).year())))
        }
        if let figure = room.figure(item.lastMonth) { out.append(.init(String(localized: "This month"), figure)) }
        out.append(.init(String(localized: "Through"), item.seat))
        if let site = item.site { out.append(.init(String(localized: "From"), SubscriptionWords.host(site))) }
        return out
    }

    private func doors(_ item: Following.Item) -> [SubscriptionDoor] {
        var out: [SubscriptionDoor] = []
        if let planID = FollowingReading.shared.planIDs[item.id], SubscriptionsReading.shared.items.contains(where: { $0.id == planID }) {
            out.append(.init(id: "plan", icon: SubscriptionWords.planGlyph, title: Text("Subscription in Wallet")) {
                dismiss()
                chrome.open(.plan(planID))
            })
        }
        if let site = item.site, let url = URL(string: "https://\(site)") {
            out.append(.init(id: "site", icon: SubscriptionWords.wayOutGlyph,
                             title: Text("Open \(SubscriptionWords.host(site))")) { openURL(url) })
        }
        if item.site == nil, let page = item.page, let url = URL(string: page) {
            out.append(.init(id: "page", icon: SubscriptionWords.wayOutGlyph,
                             title: Text("Open on \(SubscriptionWords.host(page))")) { openURL(url) })
        }
        if item.removable {
            out.append(.init(id: "stop", icon: "trash", title: Text(verbatim: room.stopWord), role: .destructive) {
                confirmingStop = true
            })
        }
        return out
    }
}

extension Following {
    /// The door from a plan to the same service where it is
    /// followed: "Posts in Reading", "Uploads in Media", "Updates in Work".
    static func doorWords(_ room: Room) -> LocalizedStringKey {
        switch room {
        case .reading: "New in Media"   // Reading folded into Media, §1204
        case .media:   "New in Media"
        case .work:    "Updates in Work"
        }
    }
}

/// **WHERE THE LIST WENT (prd §1118, §1119).** On a follow app's settings
/// page, once something is followed: one door to the room that lists it,
/// in place of the roster and its field. The page keeps what only it can
/// do — import, export, disconnect.
struct FollowListDoor: View {
    let room: Following.Room
    let count: Int
    @Environment(ShellChrome.self) private var chrome
    @Environment(HomeRoute.self) private var route

    var body: some View {
        DSDoorRow(icon: ScopeTileGlyph.watch,
                  title: Text(verbatim: Self.words(room, count))) {
            route.closeConnectForm()
            route.path = []
            chrome.landOnFollowing(room)
        }
    }

    static func words(_ room: Following.Room, _ count: Int) -> String {
        switch room {
        case .reading: String(localized: "\(count) following in Media")
        case .media:   String(localized: "\(count) following in Media")
        case .work:    String(localized: "\(count) following in Work")
        }
    }
}
