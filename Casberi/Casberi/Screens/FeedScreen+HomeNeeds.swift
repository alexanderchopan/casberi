import SwiftUI

/// **NEEDS YOU IS YOURS, NOT THE FEED'S (owner, 2026-12-16: "in a way its odd
/// that needs you looks like feed but isnt part of the feed").** On Home the
/// full-width cards are yours and the bubbles are the feed, so what waits on
/// you is a card, right under the money card (2026-12-17, 2b): a row an ask, what it is and what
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
    /// What you would answer, on your side under the card, where it is the
    /// card's one ask: its line says it otherwise.
    var reply: String? = nil
    /// Its long press's one word, when it is no thing of yours: a spotted
    /// subscription's "Not a subscription".
    var decline: (label: String, act: () -> Void)? = nil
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
            // **ONE ASK IS ANSWERED ON YOUR SIDE (owner, 2026-12-17, canvas
            // "Home as a chat", 2):** "Open Wise" under the card, grey, as a
            // page's verbs are (`DSReplyActs`); its line goes, the reply says it.
            let answer = asks.count == 1 ? asks[0].reply.map { (asks[0], $0) } : nil
            // **EACH ASK IS A BUBBLE THAT HUGS ITS WORDS (owner, 2026-12-17:
            // "needs you items should come in like chat bubbles spanning
            // length of content not width of screen"; retires 2026-12-16's
            // one full-width card).** The amber label over them, the asks a
            // run (`DSThreadRun`: tucked corners, the point on the last), each
            // at most the told side's width, and your reply under them.
            let n = shown.count + (folds ? 1 : 0)
            VStack(alignment: .leading, spacing: 2 * DSThreadRun.tight) {
                Text(verbatim: WalletSection.needsYou.label)
                    .dsText(.label15).foregroundStyle(DS.attentionInk)
                    .padding(.leading, DS.Space.s4)
                    .padding(.bottom, DS.Space.s1)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, ask in
                    homeAskRow(ask, line: answer == nil)
                        .padding(.horizontal, DS.Space.s4)
                        .padding(.vertical, DS.Space.s1)
                        .background(HomeSlipPaper.fill, in: DSBubble.told(DSThreadBubble.radius, run: .at(i, of: n)))
                        .clipShape(DSBubble.told(DSThreadBubble.radius, run: .at(i, of: n)))
                        .padding(.trailing, HomeSlipPaper.short)
                        .bubbleArrives(2 + i, from: DSBubble.dealt)
                        .transition(.opacity)
                }
                if folds {
                    Button {
                        DSHaptic.selection()
                        withAnimation(DS.Motion.standard) { fold.toggleAsks() }
                    } label: {
                        Text(fold.asksOpen ? String(localized: "Less")
                                 : String(localized: "\(asks.count - Self.homeAsksShown) more"))
                            .dsText(.body20).foregroundStyle(DS.textSecondary)
                            .padding(.horizontal, DS.Space.s4)
                            .padding(.vertical, DS.Space.s3)
                            .background(HomeSlipPaper.fill, in: DSBubble.told(DSThreadBubble.radius, run: .at(n - 1, of: n)))
                    }
                    .buttonStyle(RowPress())
                }
                if let answer {
                    DSReplyActs(acts: [.init(answer.1, act: answer.0.open)], largest: 1)
                        .padding(.top, DS.Space.s1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.rowPressGlows, true)
            .id(Self.scrollAnchor(WalletSection.needsYou.label))
            .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin, bottom: HomeSlipPaper.gap,
                                 trailing: HomeSlipPaper.margin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func homeAskRow(_ ask: HomeAsk, line: Bool = true) -> some View {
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
                    if line {
                        Text(verbatim: ask.line).dsText(.label15)
                            .foregroundStyle(DS.textSecondary).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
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
            } else if let decline = ask.decline {
                Button(decline.label, systemImage: "xmark") {
                    withAnimation(DS.Motion.standard) { decline.act() }
                }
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
        out += homeSubscriptionAsks()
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
                               title: String(localized: "Track \(s.name)"),
                               line: "\(cadence) · \(s.paysWith)",
                               reply: String(localized: "Track \(s.name)"),
                               decline: (String(localized: "Not a subscription"),
                                         { SubscriptionAsks.shared.decline(s.id) })) {
                    homeTrack(s)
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
