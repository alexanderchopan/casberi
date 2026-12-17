import SwiftUI

/// **NEEDS YOU IS YOURS, NOT THE FEED'S (owner, 2026-12-16: "in a way its odd
/// that needs you looks like feed but isnt part of the feed").** On Home the
/// full-width cards are yours and the bubbles are the feed, so what waits on
/// you is a card, right under Transactions: a row an ask, what it is and what
/// ends it. What stands here stands nowhere in the feed, and with nothing
/// waiting there is no card.
struct HomeAsk: Identifiable {
    enum Lead { case app(String), glyph(String) }
    let id: String
    let lead: Lead
    let title: String
    let line: String
    /// The thing asking, for its long press.
    var thing: Thing? = nil
    /// The Wallet's own: it can be marked as seen.
    var seeable = false
    let open: () -> Void
}

extension FeedScreen {
    /// How many stand before the rest fold behind "9 more".
    static let homeAsksShown = 3

    @ViewBuilder
    func homeNeedsCard(_ visible: [Thing]) -> some View {
        let asks = homeAsks(visible)
        if !asks.isEmpty {
            let fold = HoldingsFold.shared
            // A fold hides at least two, or its own line is the row it hid.
            let folds = asks.count > Self.homeAsksShown + 1
            let shown = folds && !fold.asksOpen ? Array(asks.prefix(Self.homeAsksShown)) : asks
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: WalletSection.needsYou.label)
                    .dsText(.label15).foregroundStyle(DS.attentionInk)
                    .padding(.bottom, DS.Space.s1)
                    .accessibilityAddTraits(.isHeader)
                ForEach(shown) { ask in
                    homeAskRow(ask).transition(.opacity)
                }
                if folds {
                    HomeHoldingLine(name: fold.asksOpen ? String(localized: "Less")
                                        : String(localized: "\(asks.count - Self.homeAsksShown) more"),
                                    nameInk: DS.textSecondary, quiet: true,
                                    act: { withAnimation(DS.Motion.standard) { fold.toggleAsks() } })
                }
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, HomeSlipPaper.pad)
            // Its last row has air of its own.
            .padding(.bottom, HomeSlipPaper.pad - DS.Space.s2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(HomeSlipPaper.fill, in: DSBubble.told(HomeSlipPaper.corner))
            .clipShape(DSBubble.told(HomeSlipPaper.corner))
            .bubbleArrives(2, from: DSBubble.dealt)
            .environment(\.rowPressGlows, true)
            .id(Self.scrollAnchor(WalletSection.needsYou.label))
            .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin, bottom: HomeSlipPaper.gap,
                                 trailing: HomeSlipPaper.margin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func homeAskRow(_ ask: HomeAsk) -> some View {
        Button {
            DSHaptic.selection()
            ask.open()
        } label: {
            HStack(alignment: .center, spacing: HomeHoldingLine<EmptyView>.gap) {
                Group {
                    switch ask.lead {
                    case .app(let name): BridgeIcon(name: name, size: DS.Mark.row)
                    case .glyph(let glyph): DSGlyphLead(glyph: glyph, tint: DS.attention)
                    }
                }
                .frame(width: DS.Mark.row)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: ask.title).dsText(.heading20).fontWeight(.medium)
                        .foregroundStyle(DS.textPrimary).lineLimit(2)
                    Text(verbatim: ask.line).dsText(.label15)
                        .foregroundStyle(DS.textSecondary).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, DS.Space.s2)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: "\(ask.title). \(ask.line)"))
        .contextMenu {
            if let thing = ask.thing, thing.isLive {
                RowVerbMenu(thing: thing, room: source, run: { run($0, on: $1) }, onDelete: askDeleteNote,
                            onFile: fileThing, onNewFolder: { folderPrompt = .make(filing: $0) })
                    .environment(\.dsNeedsYouSeeable, ask.seeable)
            }
        }
    }

    // MARK: - What waits

    /// Every ask, in the order it presses: your account's, what the Wallet
    /// waits on now, a loan near its line, what your apps ask, an app that
    /// stopped, then what is dated ahead.
    private func homeAsks(_ visible: [Thing]) -> [HomeAsk] {
        var out: [HomeAsk] = []
        let money = activityMoneyRows(visible)
        if let account = homeAccountAsk(moved: !money.isEmpty) { out.append(account) }
        let upcoming = walletUpcoming(money)
        let things = Self.things(walletComingUpDays(upcoming).flatMap(\.1)).filter(\.isLive)
        let isAhead: (Thing) -> Bool = { ($0.dueAt ?? .distantPast) > .now }
        out += things.filter { !isAhead($0) }.map(homeWalletAsk)
        if walletBorrowAtRisk, let loan = walletNearestLoan {
            out.append(HomeAsk(id: "loan", lead: .app(loan.name), title: String(localized: "Your loan \(loan.fall)"),
                               line: String(localized: "\(loan.name) · add to it or repay")) { homeOpen(.positions) })
        }
        // What the Wallet asks that is no thing of yours (a signature, a
        // deposit refused, a card): its own page lists them.
        // The recovery key and the found account are your account's, above.
        let said = !out.isEmpty && out[0].id == "account" && (YourAccountArrived.shown || RecoveryKeyNudge.shown) ? 1 : 0
        let others = walletNeedsCount(upcoming: upcoming) - things.count - said
        if others > 0 {
            out.append(HomeAsk(id: "wallet", lead: .glyph(ScopeTileGlyph.wallets),
                               title: others == 1 ? String(localized: "One thing in your wallet")
                                   : String(localized: "\(others) things in your wallet"),
                               line: String(localized: "Open to finish")) {
                chrome.openWalletPage(.needsYou, fromActivity: WalletSection.needsYou.label)
            })
        }
        if !homeFeedless { out += activityNeedThings(visible).filter(\.isLive).map(homeAppAsk) }
        // **A BROKEN APP IS AN ASK (improve spec 2026-12-10 item 20).**
        out += bridges.attention.map { app in
            HomeAsk(id: "app:" + app.id, lead: .app(app.name), title: String(localized: "Reconnect \(app.name)"),
                    line: String(localized: "Nothing new until you do")) {
                ActivitySeen.shared.leavingForPage()
                route.openAccount(BridgeRouter.destination(forID: app.id))
            }
        }
        out += things.filter(isAhead).map(homeWalletAsk)
        var seen: Set<String> = []
        out = out.filter { seen.insert($0.id).inserted }
        return Self.homeOneAsk ? Array(out.prefix(1)) : out
    }

    /// What your own account still wants, one ask at most. Before anything
    /// has moved Home's head says it (prd §1839).
    private func homeAccountAsk(moved: Bool) -> HomeAsk? {
        guard let yours = YourAccountDemo.shownAddress else { return nil }
        let name = String(localized: "Your account")
        if YourAccountArrived.shown {
            return HomeAsk(id: "account", lead: .glyph(WalletSection.yourAccount.glyph),
                           title: String(localized: "Found in iCloud"), line: name) {
                chrome.moveArrived = true
                chrome.moveTray = true
            }
        }
        guard moved else { return nil }
        if chrome.walkClosed >= 0, YourAccountFirstOpen.setupPending(yours) {
            return HomeAsk(id: "account", lead: .glyph(WalletSection.yourAccount.glyph),
                           title: String(localized: "Finish setup"), line: name) {
                chrome.moveWalk = true
                chrome.moveTray = true
            }
        }
        guard let wants = yourAccountNeeds ?? LegacySeedAsk.word else { return nil }
        return HomeAsk(id: "account", lead: .glyph(WalletSection.yourAccount.glyph), title: wants, line: name) {
            chrome.openWalletPage(.yourAccount, fromActivity: WalletSection.needsYou.label)
        }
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
                       thing: thing, seeable: true) { openThing(thing) }
    }

    /// An app's: the thing, over the app and what it asks of you.
    private func homeAppAsk(_ thing: Thing) -> HomeAsk {
        let app = Self.activityAppName(thing.source)
        let ask = Self.askName(thing)
        let person = HomeMessage.person(thing)
        let title = HomeMessage.words(TitleSeam.split(HomeMessage.under(ask, thing.title)).name, saidBy: person)
        return HomeAsk(id: thing.id.uuidString, lead: .app(BridgeCatalog.seatName(forSource: thing.source)),
                       title: title, line: ask.hasPrefix(app) ? ask : "\(person ?? app) · \(ask)",
                       thing: thing) { openThing(thing) }
    }
}
