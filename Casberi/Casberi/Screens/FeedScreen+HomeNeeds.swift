import SwiftUI
import SwiftData

/// **WHAT NEEDS YOU IS SAID TO YOU, AND YOU ANSWER (owner, 2026-12-21, over the
/// card of 2026-12-16).** The ask is a bubble under the keys, the
/// button that ends it stands under it on your side, and beside that how many
/// more wait, or the small "Not now" that puts it off (`HomeAskLater`). With nothing waiting there is nothing here.
struct HomeAsk: Identifiable {
    enum Lead { case app(String), glyph(String), casberi }
    let id: String
    let lead: Lead
    let title: String
    let line: String
    /// The words as they are drawn, where part of them takes the amber.
    var words: Text? = nil
    /// Put off, it comes back after a week or once money arrives.
    var returns = false
    /// The thing asking, for its long press.
    var thing: Thing? = nil
    /// The Wallet's own: it can be marked as seen.
    var seeable = false
    /// What you would answer, on your side under it. Without one its line
    /// says what it means, and the bubble opens it.
    var reply: String? = nil
    /// What the reply does, where the bubble opens something else.
    var answer: (() -> Void)? = nil
    /// Its long press's one word, when it is no thing of yours: a spotted
    /// subscription's "Not a subscription".
    var decline: (label: String, act: () -> Void)? = nil
    /// How many asks it stands for: the wallet's own line names several.
    var stands = 1
    /// Whose ask it is, so the Needs you page draws each once.
    var from: From = .other
    let open: () -> Void

    enum From { case walletRow, walletRest, app, other }

    func from(_ from: From) -> HomeAsk {
        var ask = self
        ask.from = from
        return ask
    }
}

/// What Home found waiting in your apps, kept for the Needs you page: a page
/// reads only the Wallet's own things, so it cannot find these itself.
@MainActor
@Observable
final class NeedsYouBoard {
    static let shared = NeedsYouBoard()
    /// Every ask standing on Home, each counted once.
    var asks = 0
    /// The things of your apps that ask.
    var apps: [Thing] = []
    /// Home has said them. Until it has (a launch straight onto the page),
    /// the page's own read fills `apps`.
    var filled = false
}

extension FeedScreen {
    /// The one ask Home says, its reply under it and Not now beside that.
    @ViewBuilder
    func homeNeedsCard(_ asks: [HomeAsk], standing: [HomeAsk]) -> some View {
        if !asks.isEmpty {
            VStack(spacing: HomeThread.gap) {
                ForEach(Array(asks.enumerated()), id: \.element.id) { i, ask in
                    homeAskRow(ask, later: {
                        for one in standing { HomeAskLater.shared.later(one.id, words: one.title) }
                    })
                        .bubbleArrives(2 + i, from: DSBubble.dealt, returns: true)
                        .transition(.opacity)
                }
            }
            .id(Self.scrollAnchor(WalletSection.needsYou.label))
            .listRowInsets(.init(top: 0, leading: HomeThread.edge, bottom: HomeThread.gap,
                                 trailing: HomeThread.edge))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            // An app that works again and breaks again is a new ask.
            .onChange(of: bridges.attention.map(\.id)) { was, now in
                HomeAskLater.shared.forget(was.filter { !now.contains($0) }.map { "app:" + $0 })
            }
        }
    }

    /// `later` nil on the Needs you page: nothing is put off where it is listed.
    func homeAskRow(_ ask: HomeAsk, later: (() -> Void)?) -> some View {
        HomeAskThread(later: later) {
            HomeTold(words: ask.words ?? Text(verbatim: ask.title).foregroundStyle(DS.textPrimary),
                     line: ask.reply == nil ? ask.line : nil,
                     said: "\(ask.title). \(ask.line)", arrow: ask.reply == nil, open: ask.open) {
                switch ask.lead {
                case .app(let name): BridgeIcon(name: name, size: DS.Face.row, circular: true)
                case .casberi: CasberiSeal(size: DS.Mark.row)
                case .glyph(let glyph): DSGlyphLead(glyph: glyph, tint: DS.attention)
                }
            }
            .padding(.leading, HomeThread.lead)
            .contextMenu {
                if let thing = ask.thing, thing.isLive {
                    RowVerbMenu(thing: thing, room: source, run: { run($0, on: $1) }, onDelete: askDeleteNote,
                                onFile: fileThing, onNewFolder: { folderPrompt = .make(filing: $0) })
                        .environment(\.dsNeedsYouSeeable, ask.seeable)
                } else if let decline = ask.decline {
                    Button(decline.label, systemImage: "xmark") {
                        withAnimation(DS.Motion.standard) { decline.act() }
                    }
                }
            }
        } reply: {
            if let reply = ask.reply { DSAskButton(word: reply, action: ask.answer ?? ask.open) }
        }
    }

    // MARK: - What waits

    /// Every ask, in the order it presses: your account's, what the Wallet
    /// waits on now, a loan near its line, what your apps ask, an app that
    /// stopped, then what is dated ahead.
    /// **ONE BUBBLE, FOR WHAT HAS JUST COME UP.** Home says the first ask you
    /// have not put off. Not now puts off everything standing, so the next
    /// bubble is a new ask and never the one behind it; the rest wait on the
    /// Needs you page, which Home's row counts.
    func homeAsks(_ standing: [HomeAsk], money: [Thing]) -> [HomeAsk] {
        let kept = HomeAskLater.shared.kept
        guard !kept.isEmpty else { return Array(standing.prefix(1)) }
        return Array(standing.filter { ask in
            guard let later = kept[ask.id] else { return true }
            let arrived = ask.returns ? Self.walletMoves(money.filter { $0.isLive && $0.capturedAt > later.at && $0.capturedAt <= .now
                && $0.transferDirection == "received" }).first?.capturedAt : nil
            return !HomeAskLaterRule.hides(later, words: ask.title, returns: ask.returns, arrived: arrived, now: .now)
        }.prefix(1))
    }

    /// Every ask standing, put off or not: what Needs you counts and lists.
    func homeStandingAsks(_ visible: [Thing]) -> [HomeAsk] {
        if Self.homeAtRest { return [] }
        var out: [HomeAsk] = []
        let money = activityMoneyRows(visible)
        // An empty new account is asked one thing, where money goes in
        // (`HomeFirstSteps`): the backup ask waits for money. Finishing setup
        // and an account found in iCloud are still said.
        if let account = homeAccountAsk(moved: !money.isEmpty, adding: homeAddStepStands(visible)) { out.append(account) }
        // Money stopped part way comes before what is only asked.
        out += homeTacitAsks()
        let upcoming = walletUpcoming(money)
        let things = Self.things(walletComingUpDays(upcoming).flatMap(\.1)).filter(\.isLive)
        let isAhead: (Thing) -> Bool = { ($0.dueAt ?? .distantPast) > .now }
        out += things.filter { !isAhead($0) }.map { homeWalletAsk($0).from(.walletRow) }
        if walletBorrowAtRisk, let loan = walletNearestLoan {
            out.append(HomeAsk(id: "loan", lead: .app(loan.name), title: String(localized: "Your loan \(loan.fall)"),
                               line: String(localized: "\(loan.name) · add to it or repay")) {
                // The loan is on the wallet that holds it: one you follow, or Earn's foot.
                if let owner = walletLive.followedLoanOwner { homeOpenFollowed(owner) } else { homeOpenPositions() }
            })
        }
        // What the Wallet asks that is no thing of yours (a signature, a
        // deposit refused, a card): its own page lists them.
        // The recovery key and the found account are your account's, above.
        let said = out.first?.id == "account" && (YourAccountArrived.shown || RecoveryKeyNudge.shown) ? 1 : 0
        let others = walletNeedsCount(upcoming: upcoming) - things.count - said
        // The page draws that one itself, as the row it already is.
        if said == 1 { out[0].from = .walletRow }
        if others > 0 {
            out.append(HomeAsk(id: "wallet", lead: .glyph(ScopeTileGlyph.wallets),
                               title: others == 1 ? String(localized: "One thing in your wallet")
                                   : String(localized: "\(others) things in your wallet"),
                               line: String(localized: "Open to finish"), stands: others, from: .walletRest) {
                chrome.openWalletPage(.needsYou, fromActivity: WalletSection.needsYou.label)
            })
        }
        if !homeFeedless { out += activityNeedThings(visible).filter(\.isLive).map { homeAppAsk($0).from(.app) } }
        // **A BROKEN APP IS AN ASK (improve spec 2026-12-10 item 20).**
        out += bridges.attention.map { app in
            HomeAsk(id: "app:" + app.id, lead: .app(app.name), title: String(localized: "\(app.name) stopped updating"),
                    line: String(localized: "Nothing new until you reconnect"), reply: String(localized: "Reconnect")) {
                ActivitySeen.shared.leavingForPage()
                route.openAccount(BridgeRouter.destination(forID: app.id))
            }
        }
        out += things.filter(isAhead).map { homeWalletAsk($0).from(.walletRow) }
        out += homeSubscriptionAsks()
        var seen: Set<String> = []
        out = out.filter { seen.insert($0.id).inserted }
        // Put off, and nothing new to say since.
        return Self.homeOneAsk ? Array(out.prefix(1)) : out
    }

    /// **TACIT'S MONEY THAT STOPPED PART WAY:** a deposit the Tide Pool or
    /// Starfish did not take, a withdrawal nobody delivered, money that
    /// arrived and waits to be added. Its row in Tacit's list was the only
    /// place that said so. The button is that row's own act.
    private func homeTacitAsks() -> [HomeAsk] {
        let tide = TacitTide.shared, starfish = TacitStarfish.shared
        let hides = BalancePrivacy.shared.withheld
        let tacit = HomeAsk.Lead.app(TacitAccount.name)
        var out: [HomeAsk] = tide.shownMoves.compactMap { m in
            let back = tide.canReclaim(m)
            guard back || tide.canFinish(m) else { return nil }
            let amount = hides || m.eth <= 0 ? "ETH" : TacitStarfish.amountText(m.eth, "ETH")
            let act = {
                Task {
                    await tide.act(m)
                    if let words = tide.workWords { chrome.flash(words, tone: .failure, seconds: 4) }
                }
                return ()
            }
            let busy = tide.working != nil
            return HomeAsk(id: "tide:" + m.id, lead: tacit,
                           title: back ? String(localized: "The Tide Pool didn't take your \(amount)")
                               : String(localized: "Your Tide Pool withdrawal wasn't delivered"),
                           line: tide.working == m.id ? tide.line(m) : "Tide Pool",
                           reply: busy ? nil : back ? String(localized: "Get it back") : String(localized: "Finish it")) {
                if !busy { act() }
            }
        }
        guard !DemoMode.isActive || starfish.shows else { return out }
        out += starfish.moves.filter(starfish.shown).compactMap { m -> HomeAsk? in
            let id = "starfish:" + m.id
            let amount = hides ? m.symbol : TacitStarfish.amountText(m.kind == .paidIn ? m.ready ?? m.amount : m.moved,
                                                                     m.kind == .paidIn ? StarfishReceive.unit(m.symbol) : m.symbol)
            if starfish.canReclaim(m) {
                let busy = starfish.reclaiming != nil
                return HomeAsk(id: id, lead: tacit, title: m.kind == .swap ? String(localized: "Your \(amount) wasn't swapped") : String(localized: "Starfish didn't take your \(amount)"),
                               line: starfish.reclaiming == m.id ? String(localized: "Getting it back…") : "Starfish",
                               reply: busy ? nil : String(localized: "Get it back")) {
                    guard !busy else { return }
                    Task {
                        await starfish.reclaim(m)
                        if let words = starfish.reclaimWords { chrome.flash(words, tone: .failure, seconds: 4) }
                    }
                }
            }
            if starfish.canForce(m) {
                return HomeAsk(id: id, lead: tacit, title: m.kind == .combine ? String(localized: "Combining your \(m.symbol) is stuck")
                                   : String(localized: "\(amount) is stuck in Starfish"),
                               line: "Starfish", reply: String(localized: "Finish it")) {
                    chrome.moveStarfishForce = m.id
                    chrome.moveTray = true
                }
            }
            if m.kind == .tacIn, m.ready != nil {
                return HomeAsk(id: id, lead: tacit, title: String(localized: "Your TAC is ready for Starfish"),
                               line: "Starfish", reply: String(localized: "Finish moving")) {
                    chrome.moveStarfishMove = true
                    chrome.moveTray = true
                }
            }
            if m.kind == .paidIn {
                return HomeAsk(id: id, lead: tacit, title: TacitTide.pool(named: m.symbol) == nil ? String(localized: "\(amount) arrived for Starfish")
                                   : String(localized: "\(amount) arrived for the Tide Pool"),
                               line: "Tacit", reply: String(localized: "Finish adding")) {
                    chrome.moveStarfishReceive = m.symbol
                    chrome.moveTray = true
                }
            }
            return nil
        }
        return out
    }

    /// What your own account still wants, one ask at most. Before anything
    /// has moved Home's head says it.
    private func homeAccountAsk(moved: Bool, adding: Bool = false) -> HomeAsk? {
        guard let yours = YourAccountDemo.shownAddress else { return nil }
        let name = String(localized: "Your account")
        if YourAccountArrived.shown {
            return HomeAsk(id: "account", lead: .casberi, title: String(localized: "Your account was found in iCloud"),
                           line: name, returns: true, reply: String(localized: "Open")) {
                chrome.moveArrived = true
                chrome.moveTray = true
            }
        }
        // Without the money card its line says it, over the page's figure.
        if homeSetupPending, homeMoneyMerged || moved {
            return HomeAsk(id: "account", lead: .casberi, title: String(localized: "Your account isn't set up yet"), line: name,
                           words: Text("Your account \(Text("isn't set up yet").fontWeight(.medium).foregroundStyle(DS.attentionInk))")
                               .foregroundStyle(DS.textPrimary),
                           returns: true, reply: String(localized: "Finish setup")) {
                chrome.moveWalk = true
                chrome.moveTray = true
            }
        }
        // **NOT BACKED UP IS SAID ON HOME (2026-12-21):** the gear that wore
        // the amber left it, and Settings is a list away.
        if !adding, homeNotBackedUp(yours) {
            return HomeAsk(id: "backup", lead: .casberi, title: String(localized: "Your account isn't backed up"), line: name,
                           words: Text("Your account \(Text("isn't backed up").fontWeight(.medium).foregroundStyle(DS.attentionInk))")
                               .foregroundStyle(DS.textPrimary),
                           returns: true, reply: String(localized: "Back up")) {
                chrome.homeAdding = homeAdding(at: .settings, asks: .security)
            }
        }
        guard moved, let wants = yourAccountNeeds ?? LegacySeedAsk.word else { return nil }
        return HomeAsk(id: "account", lead: .casberi, title: wants, line: name, returns: true) {
            chrome.openWalletPage(.yourAccount, fromActivity: WalletSection.needsYou.label)
        }
    }

    /// Known not to be backed up: what Security last found, or no iCloud here.
    private func homeNotBackedUp(_ account: String) -> Bool {
        #if DEBUG
        // `-homeBackupAsk YES`: the ask, in a demo that is backed up.
        if UserDefaults.standard.bool(forKey: "homeBackupAsk") { return true }
        #endif
        guard !homeSetupPending else { return false }
        return HomeAskLater.shared.signedOut || SettingsBackup.shared.last(account) == false
    }

    /// One of the Wallet's: "Wise is holding £200" over "Open Wise to
    /// finish"; anything else its own name over whose it is and when.
    private func homeWalletAsk(_ thing: Thing) -> HomeAsk {
        let app = Self.activityAppName(thing.source)
        let words = NeedsYouWords.name(thing.title)
        let held = words != thing.title ? HomeMessage.ask(words)?.figure.components(separatedBy: " → ").first : nil
        let parts = TitleSeam.split(words)
        let when = HomeMessage.when(thing) ?? NeedsYouWords.qualifier(parts.line)
        return HomeAsk(id: thing.id.uuidString, lead: .app(BridgeCatalog.seatName(forSource: thing.source)),
                       title: held.map { BalancePrivacy.shared.withheld ? String(localized: "\(app) is holding a transfer")
                           : String(localized: "\(app) is holding \($0)") } ?? parts.name,
                       line: held != nil ? String(localized: "Open \(app) to finish")
                           : [app, when].compactMap { $0 }.joined(separator: " · "),
                       thing: thing, seeable: true,
                       reply: held != nil ? String(localized: "Open \(app)") : nil) { openThing(thing) }
    }

    /// **A CHARGE THAT REPEATS IS ONE TAP FROM TRACKED (owner, 2026-12-18).**
    /// What Track a subscription's tray offers (two charges at one price,
    /// `Subscriptions.suggestions`), the dearest two, last of all: nothing
    /// is late. A tap tracks it as the tray's row does; its long press says
    /// it is not one, and it is never asked again.
    private func homeSubscriptionAsks() -> [HomeAsk] {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        return SubscriptionsReading.shared.suggestions
            .filter { !SubscriptionAsks.shared.declined.contains($0.id) }
            .prefix(SubscriptionAsks.shown)
            .map { s in
                let price = mask ?? CardSpendRoom.money(s.amount, code: s.currency)
                let cadence = s.yearly ? String(localized: "\(price) a year") : String(localized: "\(price) a month")
                return HomeAsk(id: "subscription:" + s.id, lead: .glyph(SubscriptionWords.planGlyph),
                               title: String(localized: "\(s.name) charges you \(cadence)"),
                               line: s.paysWith,
                               reply: String(localized: "Track it"),
                               answer: { homeTrack(s) },
                               decline: (String(localized: "Not a subscription"),
                                         { SubscriptionAsks.shared.decline(s.id) })) {
                    DSHaptic.selection()
                    ActivitySeen.shared.leavingForPage()
                    chrome.openWalletDoor(.subscriptions)
                }
            }
    }

    /// Tracks a spotted subscription, as the tray's row does.
    private func homeTrack(_ s: Subscriptions.Suggestion) {
        let site = ServiceIdentity.offer(forPlan: s.name, in: ServiceLinks.catalogue)
            .flatMap { SubscriptionAddTray.siteByOffer[$0] }
        let kept = withAnimation(DS.Motion.standard) {
            SubscriptionStore.shared.add(name: s.name, amount: s.amount, currency: s.currency, yearly: s.yearly,
                                         anchor: s.next, paysWith: s.paysWith, site: site ?? "")
        }
        guard kept != nil else { return }
        chrome.flash(String(localized: "Tracking \(s.name)"), tone: .success)
        Task { await SubscriptionsReading.shared.refresh(modelContext) }
    }

    /// An app's: the thing, over the app and what it asks of you.
    /// The asks the Needs you page lists beside the wallet's own rows: your
    /// apps, a loan, what Tacit waits on, subscriptions. An app pick has none.
    func needsYouOtherAsks(_ visible: [Thing]) -> [HomeAsk] {
        guard walletOnAll else { return [] }
        var seen: Set<String> = []
        return (homeStandingAsks(visible).filter { $0.from == .other }
                + NeedsYouBoard.shared.apps.filter(\.isLive).map(homeAppAsk))
            .filter { seen.insert($0.id).inserted }
    }

    /// What your apps ask, read for the page when Home has not drawn yet: a
    /// quick action lands here before Home's list ever stood. Called as the
    /// wallet loads, never from a body.
    func needsYouBoardFill() {
        let board = NeedsYouBoard.shared
        guard !board.filled, !homeFeedless else { return }
        let since = Date.now.addingTimeInterval(-WorkAsk.window)
        var ask = FetchDescriptor<Thing>(predicate: #Predicate { $0.capturedAt >= since },
                                         sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        ask.fetchLimit = 600
        let waiting = activityNeedThings((try? modelContext.fetch(ask)) ?? []).filter(\.isLive)
        if waiting.map(\.id) != board.apps.map(\.id) { board.apps = waiting }
    }

    @ViewBuilder
    func needsYouOtherAsksSection(_ asks: [HomeAsk]) -> some View {
        if !asks.isEmpty {
            Section {
                VStack(spacing: HomeThread.gap) {
                    ForEach(asks) { ask in homeAskRow(ask, later: nil) }
                }
                .listRowInsets(.init(top: HomeThread.gap, leading: HomeThread.edge, bottom: HomeThread.gap,
                                     trailing: HomeThread.edge))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
        }
    }

    private func homeAppAsk(_ thing: Thing) -> HomeAsk {
        let app = Self.activityAppName(thing.source)
        let ask = Self.askName(thing)
        let title = TitleSeam.split(HomeMessage.under(ask, thing.title)).name
        return HomeAsk(id: thing.id.uuidString, lead: .app(BridgeCatalog.seatName(forSource: thing.source)),
                       title: title, line: ask.hasPrefix(app) ? ask : "\(app) · \(ask)",
                       thing: thing) { openThing(thing) }
    }
}
