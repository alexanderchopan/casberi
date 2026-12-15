import SwiftUI
import SwiftData

/// **THE WALLET'S DOORS AND THE PAGES BEHIND THEM (prd §1480).**
///
/// Home is the overview: the balance and its line in the box, then five doors (Markets is a tile, §1498).
/// Holdings and Spending put their lists behind doors too, so every page fits
/// one screen and a list longer than its screen is one tap away. Every page
/// shows every account at once, and the account menu narrows it to one.
///
/// A door is one row — the page's glyph, its name, a line only where it says
/// what the figure cannot, the figure trailing, a chevron — and a press opens
/// its page (`chrome.walletSection`). A page is a `WalletSection` with no
/// tile; its title's category word goes back to the page it opened from
/// (`WalletSection.parent`, `clearRoomPick`).
extension FeedScreen {

    // MARK: - The door row

    /// **A DOOR IS A SECTION'S NAME WITH A FIGURE (prd §1496, user: "i think
    /// the 24 size is good"; "would apple show the subtext on home?").** The
    /// page's glyph in the Feed header's column, its name at the section
    /// rung, its figure trailing at the same rung, no line, every door one
    /// height: a Feed section and a Wallet door are one anatomy, and Home
    /// scans as a list of names and numbers. What a door's line said (a count
    /// by kind, a state) is the page's; the state Home must show rides the
    /// figure's ink (`figureTone`, §1004: a status takes the ink), or a short
    /// `word` at the row rung in its ink where there is no figure ("No
    /// recovery key", amber — the way Apple trails "Off"). `act` replaces
    /// opening the page (a verb row: Create an account, Follow an account,
    /// the Tokens sheet).
    @ViewBuilder
    func walletDoor(_ section: WalletSection, name: String? = nil, figure: String? = nil,
                    figureTone: Color = DS.textPrimary, word: String? = nil,
                    wordTone: Color = DS.textSecondary, act: (() -> Void)? = nil) -> some View {
        walletDoorRow(name: name ?? section.label, figure: figure,
                      figureTone: figureTone, word: word, wordTone: wordTone, opens: act == nil) {
            if let act { act() } else { chrome.walletSection = section }
        }
        // Where back from this door's page lands (prd §1587).
        .id(Self.walletDoorAnchor(section))
    }

    /// A door's row, drawn for a section or by hand.
    ///
    /// **A DOOR WEARS A CHEVRON, A SECTION'S NAME DOES NOT (prd §1815, user:
    /// "door wears a chevron; yes").** With the glyphs gone (§1814)
    /// "Following 4" and "Keys" drew alike, and one opens a page. `opens`:
    /// the row goes to a page; a verb or a sheet (`act`) draws none.
    func walletDoorRow(name: String, figure: String? = nil,
                       figureTone: Color = DS.textPrimary, word: String? = nil,
                       wordTone: Color = DS.textSecondary, opens: Bool = false,
                       act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                // No glyph, at the left edge (prd §1814).
                Text(verbatim: name)
                    .dsText(.heading24)
                    .foregroundStyle(DS.headInk)
                    .lineLimit(1)
                    // The name keeps its width; a trailing word gives way
                    // ("Apple Wall…" beside "Synced 6m ago", prd §1618).
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if let figure {
                    Text(verbatim: figure)
                        .dsText(.heading24)
                        .monospacedDigit()
                        .foregroundStyle(figureTone)
                        .lineLimit(1)
                        // A count that changes rolls, never pops (prd §1587).
                        .contentTransition(.numericText())
                        .animation(DS.Motion.standard, value: figure)
                } else if let word {
                    Text(verbatim: word)
                        .dsText(.body17)
                        .foregroundStyle(wordTone)
                        .lineLimit(1)
                }
                if opens {
                    Image(systemName: "chevron.right")
                        .dsGlyph(.tick, weight: .bold)
                        .foregroundStyle(DS.textSecondary)
                        .accessibilityHidden(true)
                }
            }
            .walletRowPitch()
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityLabel(Text(verbatim: [name, figure ?? word]
            .compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    static func walletDoorAnchor(_ section: WalletSection) -> String { "wallet.door.\(section.rawValue)" }

    /// A Wallet row's figure: Activity's money rung, tabular, one line.
    func walletRowFigure(_ figure: String, tone: Color = DS.textPrimary, style: DSTextStyle = .price17) -> some View {
        Text(verbatim: figure)
            .dsText(style)
            .monospacedDigit()
            .foregroundStyle(tone)
            .lineLimit(1)
            // Money is never cut (the page pass, 2026-12-09: "ETH $…" at the
            // largest text): the figure keeps its width and the name beside
            // it gives way.
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
    }

    /// The doors as one section under the tiles, no header: the title above
    /// already names the page (prd §1480, user: "do we even need to say
    /// 'Overview'").
    @ViewBuilder
    func walletDoorsSection<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        Section { rows() }
    }

    /// Needs you's count on one account, for its cleared beat (prd §1587).
    struct NeedsBeat: Equatable { let scope: String?; let needs: Int; var demo = DemoMode.isActive }

    // MARK: - Home's five doors

    /// What Your account's door trails, in amber: the control that is missing
    /// (prd §1480 item 2, §1496), nothing when every key stands. Recovery
    /// leads, because losing the phone is the one thing the others cannot
    /// undo; the rest of the line ("1 signer · $100 a month · round-ups $1")
    /// is the page's.
    /// What Needs you says of your account: its recovery key alone. A
    /// co-signer is offered in the walk and stands on Account's door; it
    /// is no ask on Home (prd §2027, user: "they've already done the needs
    /// you things in our new onboarding").
    var yourAccountNeeds: String? {
        RecoveryKeyNudge.shown ? String(localized: "No recovery key") : nil
    }

    var yourAccountWants: String? {
        var parts: [String] = []
        if RecoveryKeyNudge.shown { parts.append(String(localized: "No recovery key")) }
        if let facts = YourAccountFacts.current, facts.signers == 0 {
            parts.append(parts.isEmpty ? String(localized: "No co-signer") : String(localized: "no co-signer"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The accounts Following lists: the wallets you follow, never All, your
    /// own, or an app the Wallet folded in (prd §1504, user: "i'm nto
    /// following any wallets so why would it show Safe") — an app is
    /// Holdings' Apps, and the account menu still picks it.
    var walletFollowingSlots: [DSAccountSlot] {
        walletAccountSlots.filter { slot in
            !slot.id.isEmpty && !Self.isYourAccount(slot.id) && !RoomAccounts.isSeat(slot.id)
        }
    }

    /// A card's ask (prd §1480 item 8): an amount due. An offer is not an
    /// ask (Fable's pass, 2026-12-09); it stays in the card's room. Nil when
    /// the card asks nothing.
    static func cardAsk(_ card: WalletCardRoll.Card, now: Date = .now) -> String? {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if let due = card.due {
            if let owed = card.owed {
                return String(localized: "\(mask ?? CardSpendRoom.money(owed, code: card.owedCurrency)) due \(WalletSubscriptionRow.day(due))")
            }
            return String(localized: "Due \(WalletSubscriptionRow.day(due))")
        }
        return nil
    }

    /// Private money is yours (prd §1561): its asks stand on All and with
    /// your account picked, never on another account's or Following's.
    var walletShowsPrivate: Bool {
        if walletOnAll { return true }
        guard let yours = YourAccountDemo.shownAddress, let scope = chrome.walletScope else { return false }
        return WalletWatch.sameAddress(scope, yours)
    }

    /// Every ask Needs you holds, counted once: the undated and dated rows
    /// Home's list led with, a Safe signature waiting, the key nudges and
    /// the cards that ask.
    func walletNeedsCount(upcoming: [Thing]) -> Int {
        let groups = walletComingUpDays(upcoming)
        let rows = Self.things(groups.flatMap(\.1)).filter(\.isLive).count
        let onAll = walletOnAll
        // A co-signer is Account's to offer, never an ask (prd §2027, user:
        // "we just let them find"): a new account opened on "Wallet · 1".
        let nudges = (onAll && RecoveryKeyNudge.shown ? 1 : 0)
            + (onAll && RecoveryCheckNudge.shown ? 1 : 0)
            + (onAll && YourAccountArrived.shown ? 1 : 0)
        let cards = onAll ? SpendingReading.shared.cards.filter { Self.cardAsk($0) != nil }.count : 0
        // A deposit waiting for 0xBow's approval, or refused (prd §1561).
        let deposits = walletShowsPrivate ? PrivateMoneyStore.shared.asks().count : 0
        // A limit order waiting for its price (prd §1673 item 7).
        let orders = walletShowsPrivate ? YourAccountOrders.open.count : 0
        // Money on its way out of Aztec, to finish on Ethereum (prd §1700e).
        let exits = walletShowsPrivate ? AztecAccountStore.shared.pendingExits.count : 0
        // A Tacit farm you are in stops paying (prd §2006).
        let farms = walletShowsPrivate ? TacitAccount.shared.farmAsks.count : 0
        return rows + walletSignatureWarnings.count + nudges + cards + deposits + orders + exits + farms
    }

    /// **HOME, THE OVERVIEW (prd §1480 item 2).** Under the box and the
    /// tiles, five doors: Your account, Following, Needs you, Permissions,
    /// Threats (Markets is a tile, §1498). Needs you, Permissions and Threats
    /// STAND while empty on All and on a picked account (prd §1729): a fresh
    /// account otherwise never met the Threats page, where Privacy by Nymis
    /// lives (§1701). On an app pick, Permissions and Threats still leave
    /// while empty (§1618). Your account stands on All or with your account picked.
    @ViewBuilder
    func walletHomeDoors(upcoming: [Thing]) -> some View {
        let onAll = walletOnAll
        let yours = YourAccountDemo.shownAddress
        let yoursPicked = yours.map { a in chrome.walletScope.map { WalletWatch.sameAddress($0, a) } ?? false } ?? false
        let following = walletFollowingSlots
        let needs = walletNeedsCount(upcoming: upcoming)
        let counts = walletSecurityCounts
        let permissions = counts.delegations + counts.approvals + (walletShowsAztecGrants ? AztecGrantsStore.shared.grants.count : 0)
        // One account with nothing on Home (prd §1492's quiet state).
        let quiet = !onAll && !walletOnFollowing && !(yours != nil && yoursPicked)
            && needs == 0 && permissions == 0 && counts.flagged == 0
        // The walk's close re-reads the pending mark below (prd §1741b).
        let walkClosed = chrome.walkClosed
        walletDoorsSection {
          // HOME IS SIX CARDS (prd §1807) on the whole Wallet; an app or
          // Following picked keeps its doors, which are that pick's own.
          if selectedSeat == nil, !walletOnFollowing {
            walletHomeCards(yours: yours, walkClosed: walkClosed, onAll: onAll,
                            yoursPicked: yoursPicked, flagged: counts.flagged)
          } else {
            // Account (prd §1536): your Casberi account's keys and settings,
            // not a pick — Yours on the switch is the pick.
            if let yours, walkClosed >= 0, YourAccountFirstOpen.setupPending(yours), onAll || yoursPicked {
                // **MADE FOR YOU, THE WALK BEHIND THE DOOR (prd §1741, user:
                // "i don't like … that it says no recovery key bc there is
                // more in there for a user like roundups").** One word for
                // everything the walk holds; the tap opens the walk.
                walletDoor(.yourAccount, word: String(localized: "Finish setup"), wordTone: DS.attentionInk,
                           act: {
                               chrome.moveWalk = true
                               chrome.moveTray = true
                           })
            } else if yours != nil, onAll || yoursPicked {
                walletDoor(.yourAccount, word: yourAccountWants, wordTone: DS.attentionInk)
                    // Read when Home stands, never in a body (prd §1515): the
                    // demo, and a launch before the first foreground sweep.
                    .task { RecoveryCheckState.shared.refresh() }
            } else if yours == nil, onAll {
                // **NONE YET: THE VERB (prd §1480 item 2).** Move makes it.
                walletDoor(.yourAccount, name: String(localized: "Create an account"),
                           act: { chrome.moveTray = true })
                    // The first open of an empty Wallet makes it (prd §1741);
                    // in a task, never a body (a Keychain read, prd §628).
                    .task { YourAccountFirstOpen.makeIfFresh() }
            }
            // **FOLLOWING IS THE ROOM'S, NOT AN ACCOUNT'S (prd §1491, user: "i
            // am on railgun and see 'markets' why is that?"):** with one
            // account picked, Home lists only what is that account's. Markets
            // left Home for its own tile (§1498), dimmed on a pick.
            // Following is a word on the switch (prd §1536), its wallets
            // listed on Home when it is lit; with none followed, the verb.
            if onAll, following.isEmpty {
                walletDoor(.following, name: String(localized: "Follow an account"),
                           act: { feedSheet = .walletFollow })
            }
            // **EVERY APP NAMES ITS ACCOUNT (prd §1618 item 1, user: "you would
            // think all of them have an account row naming the account too").**
            // The line its own account page states; the row opens that page.
            if let seat = selectedSeat {
                walletDoor(.yourAccount, name: seat.name,
                           word: bridges.bridges.first { seat.owns($0.name) }?.statusLine,
                           act: { openAppPage(seat.name) })
            }
            // **NEEDS YOU STANDS AT 0 (prd §1618 item 1 on an app, §1729
            // everywhere, user: "Yes, build A").** A COUNT IS WHITE (prd
            // §1737, user: "we can just make them all white. b/c it is really
            // subjective isn't it?"): pink, amber and red stood on three doors
            // in a row and which count earned which was a judgement. The door
            // says what it counts; none is grey.
            walletDoor(.needsYou, figure: "\(needs)", figureTone: needs > 0 ? DS.textPrimary : DS.textSecondary)
            // **PERMISSIONS AND THREATS STAND WHILE EMPTY (prd §1729, user:
            // "they wouldn't see … that they can use something like nymis").**
            // A door that leaves while empty hides the page behind it: a fresh
            // account never reached Threats, where Privacy by Nymis lives
            // (§1701). So on All and on a picked account the two doors stand,
            // their state one grey word (§1496). On an app pick they still
            // leave while empty: the app's page is its own (§1618).
            // ONE row per door, its trailing text computed: two rows under one
            // anchor crossfade as the counts land (seen: "None" under "5").
            let appPicked = selectedSeat != nil
            if permissions > 0 || !appPicked {
                // The count is white (prd §1737); a grant with no limit is
                // said on its own row inside (prd §1107a).
                walletDoor(.permissions, figure: permissions > 0 ? "\(permissions)" : nil,
                           figureTone: DS.textPrimary,
                           word: permissions > 0 ? nil : String(localized: "None"))
            }
            if counts.flagged > 0 || !appPicked {
                // Every threat is red on its own row (prd §1463); the door's
                // count is white (prd §1737). The count is what you have
                // not seen yet, and none left says so (prd §1587). No threat
                // found, and the word says whether Nymis has looked (§1729
                // item 2): "Unscanned" while an account in scope has never
                // been read, "None" once every one has.
                let unseen = walletLive.flagged.live.filter { !ThreatsSeen.shared.contains($0.id) }.count
                    + knownRisksUnseen
                let word: String? = counts.flagged > 0 || unseen > 0
                    ? (unseen > 0 ? nil : String(localized: "All seen"))
                    : (walletPrivacySlots.contains { NymisScans.shared.reading($0.id) == nil }
                       ? String(localized: "Unscanned") : String(localized: "None"))
                walletDoor(.threats, figure: unseen > 0 ? "\(unseen)" : nil,
                           figureTone: DS.textPrimary, word: word)
            }
            // §1492's quiet state ("Nothing needs you on Railgun") is deleted
            // (prd §1729): the doors standing at 0 and None say it, and an app
            // picked draws its account and Needs you instead (§1618).
          }
        }
        // **AN APP PICKED WITH NOTHING ON HOME OPENS ON ITS ACTIVITY (prd
        // §1615 item 6, user: "yes", reversing §1492's "never jumps").** Ten Wallet
        // apps opened on "Nothing needs you on Peer" with their rows a tap
        // away. Once per pick, so the Home tile still stands on Home.
        .task(id: chrome.walletScope) {
            guard chrome.walletPickLanding else { return }
            chrome.walletPickLanding = false
            if quiet { chrome.walletSection = .activity }
        }
        // **BESIDE A PANE THE DOORS STAY IN THE LIST (prd §1480 item 11):**
        // they are Home's only list, so the list column keeps them and the
        // pane keeps the balance; a page opens in the list column.
        // The cards' asks need the Spending reading, which starts here
        // whatever Home shows (it did under the deleted Spending list).
        // After the open has drawn and the hand is still: the reading is two
        // months of rows, fetched on the main actor, and Home draws without it
        // (docs/specs/wallet-perf-spec.md B4).
        .task(id: walletSpendingKey) {
            await GestureGate.idle()
            guard !Task.isCancelled else { return }
            // Subscriptions first, as Spending's page does: a plan tracked by
            // hand counts on its renewal day from that reading, and once this
            // key has run, the page's own refresh leaves.
            await SubscriptionsReading.shared.refresh(modelContext, key: walletSubscriptionsKey)
            await SpendingReading.shared.refresh(modelContext, key: walletSpendingKey)
        }
        // **THE LAST ASK CLEARED IS A MOMENT (prd §1587).** Needs you going
        // to nothing on the same account plays one success beat and says so;
        // a scope switch that changes the count is not one.
        .onChange(of: NeedsBeat(scope: chrome.walletScope, needs: needs)) { was, now in
            guard was.scope == now.scope, was.demo == now.demo, was.needs > 0, now.needs == 0 else { return }
            // A pick's rows settle for a moment after it lands, and a count
            // that falls then cleared nothing (prd §1618 item 8: "Nothing needs
            // you" flashed on opening Railgun).
            guard Date().timeIntervalSince(chrome.walletScopeChangedAt) > 3 else { return }
            chrome.flash(String(localized: "Nothing needs you"), tone: .success)
        }
        // A deposit's approval is asked here too, so Needs you's count is
        // the ASP's latest when Home stands (prd §1561; spaced 20 s).
        .task {
            await PrivateMoneyStore.shared.refresh()
            // A move sent and not yet seen is asked about here too (finding 2).
            if !PrivatePending.shared.ops.isEmpty { await PrivateWatch.findNotes(context: modelContext) }
        }
    }

    // MARK: - Home's cards

    /// **HOME'S SIX CARDS, A–Z (prd §1807, §1809, §1871).** Account, Activity,
    /// Apps, Risks, Spending, Watchlist: each a button onto its place, its
    /// state on its top edge. Activity is a card since §1809; Permissions
    /// is inside Risks.
    @ViewBuilder
    func walletHomeCards(yours: String?, walkClosed: Int, onAll: Bool, yoursPicked: Bool,
                         flagged: Int) -> some View {
        let pending = yours.map { walkClosed >= 0 && YourAccountFirstOpen.setupPending($0) } ?? false
        let unseen = walletLive.flagged.live.filter { !ThreatsSeen.shared.contains($0.id) }.count
            + knownRisksUnseen
        let riskWord: String? = flagged > 0 || unseen > 0
            ? (unseen > 0 ? "\(unseen)" : String(localized: "All seen"))
            : (walletPrivacySlots.contains { NymisScans.shared.reading($0.id) == nil }
               ? String(localized: "Unscanned") : String(localized: "None"))
        let tokens = Watchlist.shared.tokens
        let mover = WatchlistRules.biggestMover(tokens, quotes: WatchlistPrices.shared.quotes)
        // The apps you have connected, never the catalogue's size.
        let apps = bridges.connectedCount
        // Spending's total, read by Home's own task (`walletSpendingKey`).
        let spending = SpendingReading.shared
        let spent = !(spending.page.places.isEmpty && spending.page.subscriptions.isEmpty)
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        // The phone's cards share the screen's height (prd §1808); beside a
        // pane they keep the standard one.
        let cardHeight = roomSizeClass == .compact
            ? DSHomeCardMetrics.height(screen: UIScreen.main.bounds.height) : DSHomeCardMetrics.height
        LazyVGrid(columns: [GridItem(.flexible(), spacing: DSHomeCardMetrics.gap), GridItem(.flexible())],
                  spacing: DSHomeCardMetrics.gap) {
            DSHomeCard(glyph: WalletSection.yourAccount.glyph,
                       name: WalletSection.yourAccount.label,
                       // With nothing wanted the card says whose it is (prd
                       // §1818): the one card whose corner stood empty.
                       figure: yours == nil ? String(localized: "Create")
                           : pending ? String(localized: "Finish setup")
                           : yourAccountWants ?? yours.map { AddressTail.short($0) },
                       figureTone: yours == nil ? DS.pickInk
                           : pending || yourAccountWants != nil ? DS.attentionInk : DS.textSecondary,
                       height: cardHeight) {
                if yours == nil {
                    chrome.moveTray = true
                } else if pending {
                    chrome.moveWalk = true
                    chrome.moveTray = true
                } else {
                    chrome.walletSection = .yourAccount
                }
            }
            // **ACTIVITY IS A CARD (prd §1809, user: "wdyt if activity was a
            // tile on home").** The place beside Home on the swipe. No count
            // (user: "there are always new ones"): a number that never
            // reaches zero says nothing.
            // What it wears instead (user: "if it could show app icons in
            // circles on it that would be interesting"): the three apps
            // that last brought something, newest first, side by side.
            DSHomeCard(glyph: PlaceTab.feed.glyph, name: PlaceTab.feed.label,
                       trailing: activityFaces.isEmpty ? nil : AnyView(
                           HStack(spacing: DS.Space.s1) {
                               ForEach(activityFaces, id: \.self) { name in
                                   BridgeIcon(name: name, size: DS.Face.badge, circular: true)
                               }
                           }),
                       height: cardHeight) {
                PlaceTab.open(.feed, chrome: chrome, route: route)
            }
            DSHomeCard(glyph: PlaceTab.library.glyph, name: PlaceTab.library.label,
                       figure: apps > 0 ? "\(apps)" : nil,
                       height: cardHeight) {
                PlaceTab.open(.library, chrome: chrome, route: route)
            }
            // Holdings has no card (prd §1838): the balance over the map is
            // its door.
            DSHomeCard(glyph: WalletSection.threats.glyph, name: WalletSection.threats.label,
                       figure: riskWord,
                       figureTone: unseen > 0 ? DS.attentionInk : DS.textSecondary,
                       height: cardHeight) {
                chrome.walletSection = .threats
            }
            // **SPENDING IS A CARD (prd §1871, user: "yes" to a card for
            // iPad and Mac).** Its page had no door since §1807: the
            // window's total, or nothing until read; Hide balances masks it.
            DSHomeCard(glyph: WalletSection.spending.glyph, name: WalletSection.spending.label,
                       figure: spent ? (mask ?? AppleWalletRoom.money(spending.page.total, "USD")) : nil,
                       height: cardHeight) {
                chrome.walletSection = .spending
            }
            // Whose money Home shows, as the page reads it (prd §1524).
            .onChange(of: walletSpendingScope, initial: true) { _, scope in
                SpendingReading.shared.narrow(scope)
            }
            DSHomeCard(glyph: WalletSection.watchlist.glyph, name: WalletSection.watchlist.label,
                       figure: tokens.isEmpty ? nil
                           : mover.map { "\($0.symbol) \($0.change.words)" } ?? "\(tokens.count)",
                       figureTone: mover.map { $0.change.tone == .up ? DS.confirmInk : DS.destructiveInk }
                           ?? DS.textSecondary,
                       height: cardHeight) {
                if tokens.isEmpty { feedSheet = .watchToken } else { chrome.walletSection = .watchlist }
            }
        }
        // HOME FITS ONE SCREEN (user, 2026-11-14: "i wish the home tiles
        // didn't scroll!"): no air above the cards beyond the box's own, so
        // the third row clears the bar.
        .padding(.bottom, DS.Space.s2)
        // The Wallet's one row insets (prd §1482): the cards stand in the
        // rows' column.
        .walletStackRow()
        // Read when Home stands, never in a body (prd §1515, §628).
        .task {
            if yours == nil, onAll { YourAccountFirstOpen.makeIfFresh() }
            RecoveryCheckState.shared.refresh()
        }
        .task(id: tokens.map(\.id)) { await walletWatchlistRefresh(tokens) }
        // Read when Home stands and when something lands, never in a body
        // (prd §628).
        .task(id: chrome.refreshPulse) { loadActivityFaces() }
    }

    /// The apps behind the newest things outside the Wallet, three at most,
    /// for the Activity card: names only, never a model kept (prd §617).
    @MainActor
    func loadActivityFaces() {
        let now = Date.now
        var recent = FetchDescriptor<Thing>(predicate: #Predicate { $0.capturedAt <= now },
                                            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        recent.fetchLimit = 60
        let things = (try? modelContext.fetch(recent)) ?? []
        var seen = Set<String>()
        var faces: [String] = []
        for thing in things where thing.isLive {
            let source = thing.source
            // An app's mark only: a note of yours has none, and drew a grey
            // person among the icons.
            guard let category = BridgeCatalog.category(forSource: source),
                  category != CategoryFold.walletCategory, !Pinboard.isWritten(source) else { continue }
            let name = BridgeCatalog.seatName(forSource: source)
            if seen.insert(name).inserted { faces.append(name) }
            if faces.count == 3 { break }
        }
        if faces != activityFaces { activityFaces = faces }
    }

    // MARK: - Holdings' doors

    /// What each account holds, summed off the portfolio's holders: an
    /// address, or a venue (an exchange, validators, cash, Privy).
    var walletHolderTotals: [WalletPortfolio.Holder] {
        guard let positions = portfolioShown?.positions else { return [] }
        var byID: [String: (label: String, usd: Double)] = [:]
        for position in positions {
            for holder in position.holders {
                byID[holder.address, default: (holder.label, 0)].usd += holder.usd
            }
        }
        return byID.map { WalletPortfolio.Holder(address: $0.key, label: $0.value.label, usd: $0.value.usd) }
            .sorted { $0.usd > $1.usd }
    }

    /// The Accounts page's addresses and venues: your own account first,
    /// whatever it holds — a $0 account is still yours to open — then the
    /// rest largest first.
    var walletAccountHolders: [WalletPortfolio.Holder] {
        var holders = walletHolderTotals
        guard selectedSeat == nil, let own = YourAccountDemo.shownAddress else { return holders }
        let mine = holders.firstIndex { WalletWatch.sameAddress($0.address, own) }
            .map { holders.remove(at: $0) }
        holders.insert(mine ?? WalletPortfolio.Holder(address: own, label: String(localized: "Your account"), usd: 0),
                       at: 0)
        return holders
    }

    /// Holdings' money by whose it is (prd §1503): your own account, the
    /// wallets you follow, and what apps hold for you — a venue, a cash
    /// account, a Privy app.
    var walletHolderGroups: (you: WalletPortfolio.Holder?, apps: [WalletPortfolio.Holder]) {
        let holders = walletAccountHolders
        let you = holders.first { Self.isYourAccount($0.address) && !WalletPortfolio.isVenue($0.address) }
        let rest = holders.filter { $0.address != you?.address }
        return (you,
                // Private money is a place but no app's (prd §1554): it is
                // its own section and block, never an Apps row.
                rest.filter { WalletPortfolio.isVenue($0.address) && $0.usd > 0
                    && $0.address != WalletPortfolio.privateHolderID && $0.address != WalletPortfolio.lentHolderID })
    }

    /// **HOLDINGS, WHAT THE MONEY IS (prd §1480 item 4, §1503, §1536).** The
    /// treemap in the box, then Apps on All (its total, never a count — user:
    /// "i don't care that i have 90 apps. i care about the total of tokens in
    /// those apps"), then Tokens, Positions, NFTs, for whatever the switch
    /// picked.
    @ViewBuilder
    func walletHoldingsDoors(all: [Thing]) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let groups = walletHolderGroups
        let appAccounts = walletAccountRows(all)
        // What your wallets hold, and nothing another section counts: not
        // Lent, not Private, and on All not an app's (prd §1695, §1696).
        let tokens = portfolioShown?.tokensOnly(appsApart: walletOnAll).positions ?? []
        // Every token hidden still leaves the door, to the Hidden row.
        let anyHidden = !(portfolioUnhidden?.hiddenItems(walletHidden).isEmpty ?? true)
        let positions = walletPositionCount
        let hasApps = !groups.apps.isEmpty || !appAccounts.isEmpty
        // **ALL · PRIVATE · PUBLIC (prd §2046).** Your own money is one list:
        // every token once, or one half of it by place, each place its
        // tokens. An app's pick and a followed wallet hold one kind of thing
        // and list it by place, with no switch.
        let fold = HoldingsFold.shared
        let lensOn = walletHoldingsLensOn
        let lens: HoldingsLens = lensOn ? fold.lens : .publicly
        let showsDoors = !lensOn || lens == .all
        let lent = walletLentStanding
        let showsAccounts = walletOnAll && hasApps
        let seeAll = { (cut: Bool) in cut || anyHidden }
        // **NO WHOSE ROWS (prd §1536, user: "i think yours following all
        // switch is most sensible").** You and Following were rows here that
        // picked an account, the same choice the box's switch makes, under
        // other words. The switch is the one control; Holdings shows what it
        // picked.
        walletDoorsSection {
            let networks = lens == .publicly ? walletPublicNetworks(tokens: tokens, lent: lent, cap: nil) : []
            if lensOn {
                walletHoldingsLensRow(places: lens == .privately ? homePrivatePlaces
                                        : networks.map(\.place).filter { !$0.id.isEmpty })
                    // What every view reads starts here, never in one of them.
                    .task(id: lent?.account) {
                        if let lent { await lent.lend.read(account: lent.account) }
                    }
                    .task(id: PrivateMoneyStore.shared.rows.map(\.id)) { await walletPrivateRefresh() }
                    .background { walletAztecReads }
            }
            if lens == .all {
                walletAssetRows(tokens: tokens, lent: lent, mask: mask)
                // The tokens list, and the Hidden row in it, keep a door here.
                if seeAll(false) {
                    DSMoreRow(title: Text("See all \(tokens.count) tokens")) { feedSheet = .walletTokens }
                        .walletListRow()
                }
                // Where it sits (2026-12-11): your own money by side and
                // network, before the doors. Your own money only, as the lens.
                if lensOn, selectedSeat == nil { holdingsWhereRow }
            }
            // **PUBLIC, BY NETWORK (prd §1973 item 4, §2046):** Home's
            // networks, each with what your accounts hold there in the open —
            // idle tokens and what Aave holds for you (prd §1695, §1718), by
            // worth. A row opens that token (prd §1670) or its holding.
            if lens == .publicly {
                ForEach(lensOn ? Self.holdingsShown(networks, id: \.id) : networks) { group in
                    walletPublicNetworkRows(group, lent: lent, mask: mask)
                }
                if seeAll(networks.contains(where: Self.publicNetworkCut)) {
                    DSMoreRow(title: Text("See all \(tokens.count) tokens")) { feedSheet = .walletTokens }
                        .walletListRow()
                }
            }
            // Private, by place: 0xBow, Railgun, Aztec, Tacit (prd §1973 item 7).
            if lens == .privately { walletPrivateRows }
            // What the app picked holds of its own (prd §1702, §1703), as its
            // read left it: a card's balance, a name, a card's limit, a Cash
            // account, money in escrow. Never in the total. A row that is a
            // landed thing opens it; the rest open the app's page.
            if let seat = selectedSeat {
                ForEach(walletSeatItems(all), id: \.name) { item in
                    walletPreviewRow(item.name,
                                     figure: item.usd > 0 ? (mask ?? WalletValue.money(item.usd)) : item.figure,
                                     act: {
                                         if let ref = item.ref { openBySourceRef(ref, in: all) } else { appSettings?() }
                                     }) {
                        BridgeIcon(name: seat.mark, size: DS.Mark.row)
                    }
                }
            }
            // **EVERYTHING ELSE YOU HAVE IS ONE LINE EACH (prd §2046):** a name,
            // what it comes to, a chevron; its page lists it. Accounts is what
            // apps hold for you, and part of All's figure since 2026-12-05
            // (user: "the total on all doesn't match"), so it is drawn as
            // Home's Accounts section sums it, in white. A warning keeps its
            // amber.
            if showsDoors, showsAccounts {
                walletHoldingsDoor(.apps, figure: mask ?? WalletValue.exactMoney(homeAppsUSD),
                                   tone: DS.textPrimary, air: DS.Space.s4)
            }
            if showsDoors, positions > 0 {
                let alert = walletNearestFall
                walletHoldingsDoor(.positions,
                                   figure: alert ?? positions.formatted(),
                                   tone: alert == nil ? DS.textSecondary : DS.attentionInk,
                                   air: showsAccounts ? 0 : DS.Space.s4)
            }
            // An app the menu picked holds no collections (prd §1048b).
            if showsDoors, selectedSeat == nil {
                walletHoldingsDoor(.nfts, figure: walletNFTCount, tone: DS.textSecondary,
                                   air: showsAccounts || positions > 0 ? 0 : DS.Space.s4)
            }
            if lens == .all, let percent = walletSavingsGoalPercent {
                walletLineDoor(String(localized: "Savings goal"), figure: percent, tone: DS.textSecondary) { feedSheet = .savingsGoal }
            }
        }
        // **AN APP PICKED LISTS WHAT IT HOLDS FOR YOU (prd §1618 item 2):**
        // Privy's apps (§1124) and an app's accounts (§1341) were Holdings'
        // and drew nowhere once its doors became All's alone.
        if selectedSeat != nil {
            let apps = walletAppRows(all)
            if !apps.isEmpty {
                // An app's own apps (Privy's), apart from its Accounts below.
                walletCard(String(localized: "Apps"), glyph: WalletSection.apps.glyph) {
                    ForEach(Array(apps.enumerated()), id: \.element.id) { i, row in
                        if case .single(let item) = row.kind, let thing = item.live {
                            shapedListRow(thing, index: i, nextEventID: nil, air: Self.rowAir)
                        }
                    }
                }
            }
            walletAccountsSection(appAccounts, nextEventID: nil)
        } else if showsDoors {
            // The Wallet apps you could add, last (prd §1974).
            walletAddApps
        }
    }

    /// One of All's doors, onto its own page (prd §2046).
    func walletHoldingsDoor(_ section: WalletSection, figure: String?, tone: Color = DS.textPrimary,
                            air: CGFloat = 0) -> some View {
        walletLineDoor(section.label, figure: figure, tone: tone, air: air) { chrome.walletSection = section }
            // Where back from this door's page lands (prd §1587).
            .id(Self.walletDoorAnchor(section))
    }

    /// A door of one line at the rows' rung: its name, its figure, a chevron.
    func walletLineDoor(_ name: String, figure: String?, tone: Color = DS.textPrimary, air: CGFloat = 0,
                        act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            HStack(spacing: DS.Space.s3) {
                Text(verbatim: name)
                    .dsText(.body17)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if let figure { walletRowFigure(figure, tone: tone) }
                Image(systemName: "chevron.right")
                    .dsGlyph(.caption, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
            .walletRowPitch()
            .padding(.top, air)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityLabel(Text(verbatim: [name, figure].compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    /// How many collections you show; nil while you have picked none.
    var walletNFTCount: String? {
        guard let entry = nftShelfEntry else { return nil }
        let count = DemoMode.isActive ? WalletNFTCollectionRows.collections(WalletNFTShelf.demoPieces()).count
            : WalletNFTStore.shared.book.picks(wallet: entry.address).count
        return count > 0 ? count.formatted() : nil
    }

    /// **PUBLIC IS ONE FIGURE, HOLDINGS' AND HOME'S (prd §1862).** What your
    /// wallets hold in the open and what Aave holds for you, never an app's
    /// money (Accounts on All) nor Private: Home said the balance less
    /// Private, $55K over Holdings' $24K.
    var walletPublicUSD: Double {
        let tokens = portfolioShown?.tokensOnly(appsApart: walletOnAll).positions ?? []
        let lent = walletLentStanding
        let lentUSD = lent.flatMap { $0.lend.standing(account: $0.account)?.usd } ?? 0
        return tokens.reduce(0) { $0 + $1.usd } + lentUSD
    }

    /// **ONE HOLDING, ONE LINE (prd §2046):** its mark, its name, one short
    /// grey fact, its figure.
    func walletPreviewRow<Mark: View>(_ name: String, line: String? = nil, lineInk: Color = DS.textSecondary,
                                      figure: String?, act: @escaping () -> Void,
                                      @ViewBuilder mark: () -> Mark) -> some View {
        Button {
            DSHaptic.selection()
            act()
        } label: {
            HStack(alignment: .center, spacing: DSRoomChassis.headGap) {
                mark()
                    .frame(width: DSRoomChassis.headGlyph)
                    .accessibilityHidden(true)
                walletLedgerWords(name, fact: line, factInk: lineInk)
                Spacer(minLength: DS.Space.s2)
                if let figure { walletRowFigure(figure) }
            }
            .frame(minHeight: WalletCardStyle.ledgerHead)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
        .accessibilityLabel(Text(verbatim: [name, line, figure].compactMap { $0 }.joined(separator: ". ")))
        .walletListRow()
    }

    /// **A TOKEN ON ONE NETWORK (prd §1973 item 4):** under its network's
    /// name, so the row is the token and its dollars there; no fact but the
    /// amber one when Ethereum disagrees (§1825). Its tap opens the token, on
    /// every network.
    func walletHeldRow(_ token: WalletPortfolio.Position, network: String, usd: Double, mask: String?) -> some View {
        let differs = network == "eth-mainnet" && HoldingsCheckStore.shared.mismatched(token)
        let unchecked = network == "eth-mainnet" && !differs && HoldingsCheckStore.shared.unchecked(token)
        return walletPreviewRow(token.symbol,
                                line: differs ? Self.mismatchWords : unchecked ? Self.uncheckedWords : nil,
                                lineInk: differs ? DS.attentionInk : DS.textSecondary,
                                figure: mask ?? WalletValue.exactMoney(usd),
                                act: { walletOpenToken(token) }) {
            AssetMark(name: token.symbol, size: DS.Mark.row)
        }
        .contextMenu { TokenHideMenu(position: token) { walletSetHidden($0, hidden: $1) } }
    }

    /// How many positions Holdings' Positions page lists, by kind.
    var walletPositionCount: Int {
        (hasLendingCard ? 1 : 0)
            + walletLive.hyperliquid.positions.count
            + walletLive.uniswap.positions.count
            + walletLive.aztecStaking.stakes.count
            + walletLive.zfiOrders.orders.count
    }

    // MARK: - The pages

    /// **THE LIST UNDER A PAGE (prd §1480).** Each page draws the sections
    /// that shipped elsewhere, moved and not redrawn: Your account is
    /// `MoveSecurity`, Permissions and Threats are Security's groups, Places
    /// and Fees are Spending's.
    @ViewBuilder
    func walletPageSections(_ section: WalletSection, all: [Thing], upcoming: [Thing],
                            nextEventID: UUID?) -> some View {
        switch section {
        case .yourAccount:
            walletAccountSection
        case .recoveryKey:
            // Its verdict leads the page: no box (prd §1969).
            Section {
                RecoveryCheckFigure().walletListRow()
            }
            RecoveryCheckRows()
        case .nodes:
            // How many networks read from your node leads the page: no box (prd §1969).
            Section {
                OwnNodeFigure().walletListRow()
            }
            OwnNodeRows()
        case .following:
            walletFollowingPage
        case .needsYou:
            walletNeedsYouPage(upcoming: upcoming, nextEventID: nextEventID)
        case .permissions:
            walletPermissionRows(standsEmpty: true)
        case .threats:
            // What gives your addresses away, by Nymis (prd §1701).
            let privacy = walletPrivacySlots
            walletPrivacySection(privacy)
            // What Walletbeat and ETHBEAT say about what you use (`BeatScan`).
            walletBeatSection
            // What your money relies on, and what is known about it (`KnownRisks`).
            walletKnownRisksSection
            // Empty rows only while the whole page is empty: with a
            // permission under it the page has rows (prd §1809).
            let allowed = selectedSeat == nil && !walletOnFollowing
                && (counts(\.delegations) + counts(\.approvals) > 0 || walletShowsAztecGrants)
            if walletSecurityCounts.flagged == 0 && privacy.isEmpty && !allowed && !walletShowsBeatScans
                && knownRisks.isEmpty { walletSkeletonRowsSection }
            // **PERMISSIONS ARE RISKS' (prd §1809, user: "we can finally
            // combine permissions and risk").** Both answer "is anything
            // unsafe?". The order is the user's: privacy, then what you
            // allowed, then what was found ("privacy first then the
            // permissions stuff then the threat stuff"). An app or
            // Following picked keeps Permissions as its own door.
            if selectedSeat == nil, !walletOnFollowing { walletPermissionRows(standsEmpty: false) }
            // **YOU CAN PUT THEM AWAY, AND IT SAYS SO (prd §1849, user: "i
            // want a user to be able to know they can dismiss the risks").**
            // Holding a row was the only way; one row marks every finding
            // as seen while any is not. **A seen finding leaves (prd §1919):**
            // each is stamped, then gone; with none left the page says All
            // seen, and the Seen row under the findings holds the rest.
            let flaggedThreats = walletLive.flagged.live
            let unseenThreats = flaggedThreats.filter { !ThreatsSeen.shared.contains($0.id) }
            let seenThreats = flaggedThreats.filter {
                ThreatsSeen.shared.contains($0.id) && walletThreatsLeaving[$0.id] == nil
            }
            // The findings' own head (`DSRisksStateRow`): how many are new,
            // the stamped ones counted until they leave, over the verb.
            let stamping = walletThreatsLeaving.count
            if !unseenThreats.isEmpty || stamping > 0 {
                DSRisksStateRow(new: unseenThreats.count + stamping)
                    .animation(DS.Motion.standard, value: unseenThreats.count + stamping)
                    .walletListRow()
                if !unseenThreats.isEmpty {
                    DSDoorRow(icon: "eye", title: Text("Mark all as seen")) {
                        walletMarkAllThreatsSeen(unseenThreats)
                    }
                    .walletListRow()
                }
            } else if !walletAllSeenHeld, !seenThreats.isEmpty {
                DSRisksStateRow(new: 0)
                    .walletListRow()
            }
            walletFlaggedSection(.poisoning, anchor: .poisoning,
                                 word: String(localized: "Address poisoning"))
            walletFlaggedSection(.spoofedSymbol, anchor: .fakeTokens,
                                 word: String(localized: "Fake tokens"))
            walletFlaggedSection(.fakeTransfer, anchor: .fakeTransfers,
                                 word: String(localized: "Fake transfers"))
            walletSeenThreatsSection(seenThreats)
        case .positions:
            if walletPositionCount == 0 { walletSkeletonRowsSection }
            walletPositionsSections
        case .apps:
            walletHolderAppsPage(all: all, nextEventID: nextEventID)
        case .nfts:
            if nftShelfWallet == nil {
                walletNFTChooseEachSection
            } else if nftShelfEntry == nil {
                walletNFTDoorSection
            }
            walletNFTListSection
        case .places:
            walletSpendingGroup(.places)
        case .fees:
            walletSpendingGroup(.fees)
        case .roundUps:
            walletSpendingGroup(.roundUps)
        case .watchlist:
            walletWatchlistPage
        case .watchedToken:
            walletWatchedTokenPage
        case .followedWallet:
            walletFollowedPage(all: all, nextEventID: nextEventID)
        default:
            EmptyView()
        }
    }

    private func counts(_ key: KeyPath<WalletSecurityCounts, Int>) -> Int {
        walletSecurityCounts[keyPath: key]
    }

    // Following's page and a followed wallet's are `FeedScreen+Followed.swift` (prd §1969).

    /// Needs you's page: a Safe signature waiting first (power over your
    /// money, §947), then the key nudges, the undated asks, the cards that
    /// ask, then the dated rows under their days. No cap: the page is the
    /// list.
    @ViewBuilder
    func walletNeedsYouPage(upcoming: [Thing], nextEventID: UUID?) -> some View {
        let groups = walletComingUpDays(upcoming)
        let needs = groups.first { $0.0 == Self.needsYouGroup }?.1 ?? []
        let dated = groups.filter { $0.0 != Self.needsYouGroup }
        let onAll = walletOnAll
        let cards = onAll ? SpendingReading.shared.cards.filter { Self.cardAsk($0) != nil } : []
        if walletNeedsCount(upcoming: upcoming) == 0 { walletSkeletonRowsSection }
        walletSignaturesSection(upcoming: upcoming)
        // Money of yours waiting on 0xBow, or refused (prd §1561).
        if walletShowsPrivate { WalletPrivateAsks() }
        // A limit order waiting for its price (prd §1673 item 7).
        if walletShowsPrivate { WalletOrderAsks() }
        if walletShowsPrivate { WalletAztecExitAsks() }
        if walletShowsPrivate { WalletFarmAsks() }
        Section {
            if onAll && YourAccountArrived.shown { AccountArrivedNudge().listRow }
            if onAll && RecoveryKeyNudge.shown { RecoveryKeyNudge().listRow }
            // The monthly check (prd §1515): one row when it is due.
            if onAll && RecoveryCheckNudge.shown { RecoveryCheckNudge().listRow }
            if onAll && OutsideKeyNudge.shown { OutsideKeyNudge().listRow }
        }
        if !needs.isEmpty {
            walletDaySections([(Self.needsYouGroup, needs)], boundary: nil,
                              named: [Self.needsYouGroup], headless: true, nextEventID: nextEventID)
                .environment(\.dsNeedsYouSeeable, true)
        }
        if !cards.isEmpty {
            walletCard(String(localized: "Cards"), glyph: ScopeTileGlyph.cards) {
                ForEach(cards) { card in
                    let app = BridgeCatalog.seatName(forSource: card.app)
                    Button {
                        DSHaptic.selection()
                        route.openSetup(forOffer: app)
                    } label: {
                        DSFeedRow(name: card.name, line: Text(verbatim: Self.cardAsk(card) ?? "")) {
                            BridgeIcon(name: app, size: DS.Face.row, circular: true)
                        } trailing: { EmptyView() }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .walletListRow()
                }
            }
        }
        if !dated.isEmpty {
            walletDaySections(dated, boundary: nil, nextEventID: nextEventID)
                .environment(\.dsNeedsYouSeeable, true)
        }
    }

    /// Holdings' Apps page (prd §1503): what each app holds for you, largest
    /// first, an app holding nothing left out (Home's Following still lists
    /// it), then what an app holds as it read it (§1341), which the total
    /// leaves out.
    @ViewBuilder
    func walletHolderAppsPage(all: [Thing], nextEventID: UUID?) -> some View {
        let apps = walletHolderGroups.apps
        let appAccounts = walletAccountRows(all)
        // Until the holdings have read, the page is its skeleton: the
        // uncounted accounts drew alone where the list lands, nameless, and
        // jumped under it a second later (2026-12-11).
        if apps.isEmpty && (appAccounts.isEmpty || portfolioShown == nil) {
            walletSkeletonRowsSection
        } else {
            walletHolderList(apps, section: .apps)
            walletAccountsSection(appAccounts, nextEventID: nextEventID, apart: !apps.isEmpty)
        }
    }

    /// A venue row's mark: its own name's when one is bundled ("Apple
    /// Cash"), else the app that holds it — an account named as its bank
    /// names it ("Savings") wears its app's, never a blank square (prd §1663).
    static func venueMark(_ holder: WalletPortfolio.Holder) -> String {
        guard BrandMark.image(for: holder.label) == nil,
              let seat = RoomAccounts.seats(for: CategoryFold.walletRoom).first(where: { $0.holds(holder.address) })
        else { return holder.label }
        return seat.mark
    }

    /// Linked's head (2026-12-07): "In 10 linked accounts", the figure, and
    /// the institution holding the most, "$17,452 of it at Chase".
    var walletLinkedFigure: some View {
        // An app's page is its figure alone: its title names it and its
        // rows are its accounts.
        let one = selectedSeat != nil
        let apps = one ? [] : homeApps
        let total = one ? walletHolderGroups.apps.reduce(0) { $0 + $1.usd } : homeAppsUSD
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        return DSOpening { DSTypedHead(
            caption: one ? nil : (apps.count == 1 ? String(localized: "In 1 linked account")
                                                  : String(localized: "In \(apps.count) linked accounts")),
            // No line under it: the rows say where the money is (user,
            // 2026-12-09).
            figure: mask ?? WalletValue.exactMoney(total.rounded())) }
            .dsOpeningEdge()
    }

    /// A linked account's name says whose it is (2026-12-07): an app's
    /// "Savings" reads "Apple Wallet · Savings". A bank's row and a name
    /// that is the app's own stay as they are.
    static func linkedName(_ holder: WalletPortfolio.Holder) -> String {
        let app = venueMark(holder)
        guard app != holder.label, !holder.label.contains(" · "),
              SimpleFINShape.connID(fromHolder: holder.address) == nil,
              holder.label.range(of: app, options: .caseInsensitive) == nil else { return holder.label }
        return "\(app) · \(holder.label)"
    }

    /// One group of Holdings' money, each holder its balance; a wallet's row
    /// narrows the Wallet to it.
    @ViewBuilder
    func walletHolderList(_ holders: [WalletPortfolio.Holder], section: WalletSection) -> some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        if !holders.isEmpty {
            walletCard(section.label, glyph: section.glyph) {
                ForEach(holders) { holder in
                    let isVenue = WalletPortfolio.isVenue(holder.address)
                    // Your own account keeps a name you gave it, else "Your account".
                    let watchedLabel = wallet.addresses.first { WalletWatch.sameAddress($0.address, holder.address) }
                        .map(\.label).flatMap { $0.isEmpty ? nil : $0 }
                    let name = isVenue ? (section == .apps ? Self.linkedName(holder) : holder.label)
                        : watchedLabel ?? (Self.isYourAccount(holder.address) ? String(localized: "Your account")
                                                                                : WalletStore.shortAddress(holder.address))
                    Button {
                        DSHaptic.selection()
                        if !isVenue { withAnimation(DS.Motion.standard) { chrome.walletScope = holder.address } }
                        // **AN APP'S ROW NARROWS TO THE APP (prd §1587, §83):**
                        // the Wallet's menu pick for its seat, else the app itself.
                        else if let seat = RoomAccounts.seats(for: CategoryFold.walletRoom).first(where: { $0.holds(holder.address) }) {
                            withAnimation(DS.Motion.standard) { chrome.walletScope = RoomAccounts.scopeID(seat) }
                        } else {
                            chrome.openApp(holder.label)
                        }
                    } label: {
                        DSFeedRow(name: name, trailingBesideLine: true) {
                            Group {
                                if let app = Self.privyApp(holder.address), app.logoURL != nil {
                                    // A Privy app wears its own logo, as Privy's
                                    // room draws it; the catalogue has none.
                                    PrivyAppMark(logoURL: app.logoURL)
                                } else if let bank = SimpleFINShape.connID(fromHolder: holder.address) {
                                    BankMark(connID: bank, size: DS.Face.row)
                                } else if isVenue {
                                    BridgeIcon(name: Self.venueMark(holder), size: DS.Face.row)
                                } else {
                                    WalletFace(address: holder.address, size: DS.Face.row, circular: true)
                                }
                            }
                        } trailing: {
                            // Linked's rows are whole dollars, as Home's line is, so
                            // they add up to it by eye (2026-12-07).
                            walletRowFigure(mask ?? (section == .apps ? WalletValue.exactMoney(holder.usd.rounded())
                                                                      : WalletValue.money(holder.usd)))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .dsHover()
                    .walletListRow()
                }
            }
        }
    }

    /// The Privy app a `privy:` holder names, for its logo.
    static func privyApp(_ holderID: String) -> PrivyHomeFeed.App? {
        guard holderID.hasPrefix(WalletPortfolio.privyHolderPrefix) else { return nil }
        let id = String(holderID.dropFirst(WalletPortfolio.privyHolderPrefix.count))
        return PrivyHomeStore.shared.apps.first { $0.id == id }
    }

    // MARK: - The pages' boxes

    /// **A PAGE'S BOX (prd §1480).** A page with a figure of its own draws
    /// it; a door's page states its count; Holdings' and Spending's pages
    /// keep their tile's figure, so the box says which tile you are in.
    @ViewBuilder
    func walletPageFigure(_ section: WalletSection, upcoming: [Thing]) -> some View {
        switch section {
        case .yourAccount:
            WalletYourAccountFigure(address: YourAccountDemo.shownAddress)
        case .recoveryKey:
            EmptyView()
        case .nodes:
            EmptyView()
        // Following has no box (prd §1969): its head is its first row, type.
        case .following:
            EmptyView()
        // **YOUR BALANCE, REACHED (prd §1710)**: the disc is what the
        // wallets hold, the delegates and modules the Delegations list holds
        // (§1677) reach their accounts', the grants sit inside at their dollars.
        default:
            EmptyView()
        }
    }

    /// Permissions' rows: who acts for you, what you approved, what Aztec
    /// apps hold, and what moves a Safe with nobody signing. On Risks the
    /// empty rows are Risks' own, so they are not drawn twice.
    @ViewBuilder
    func walletPermissionRows(standsEmpty: Bool) -> some View {
        // The authorizations you gave Aztec apps count as permissions too
        // (prd §1762): the page is not empty while one stands.
        if standsEmpty, counts(\.delegations) + counts(\.approvals) == 0, !walletShowsAztecGrants {
            // What you just took back, else the empty rows (§769).
            if JustRevoked.today(scope: chrome.walletScope).isEmpty { walletSkeletonRowsSection }
            else { walletRevokedTodaySection }
        }
        // Its own page opens on what apps can spend, with what you can do
        // about it under that (owner, 2026-12-15); on Risks the rows lead.
        if standsEmpty {
            walletPermissionsOpening
            walletApprovalReplies
            walletApprovalsSection
            walletActingSection
        } else {
            walletActingSection
            walletApprovalsSection
            walletApprovalReplies
        }
        // The co-signer's own approvals, one door to the record (prd §1861).
        walletCoSignerSection
        walletAztecGrantsSection
        // What can move a Safe of yours with nobody signing (prd §1786,
        // from Account's page): on All, or with your account picked.
        if let account = YourAccountDemo.shownAddress,
           chrome.walletScope == nil || WalletWatch.sameAddress(chrome.walletScope ?? "", account) {
            WalletUnsignedSection(part: .unsigned, onOpenSafe: walletOpenSafe, queueKey: Self.safeQueueKey(visible))
        }
    }

    /// Spending's group on its own page, as the Spending tile listed it.
    @ViewBuilder
    func walletSpendingGroup(_ section: WalletSection) -> some View {
        let reading = SpendingReading.shared
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        switch section {
        case .places:
            if reading.page.places.isEmpty { if reading.read { walletSkeletonRowsSection } else { walletTypingSection } }
            if !reading.page.places.isEmpty {
                // **HISTORY (owner, 2026-12-10):** after Most money and Most
                // transactions, every charge at a place, newest first; a row
                // opens its place's charges. The places themselves are the
                // charts above, so no list of them stands here.
                // Time runs on the page, as Transactions' days do.
                walletCard(String(localized: "History"), glyph: WalletSection.places.glyph, bubbled: false) {
                    let places = Dictionary(reading.page.places.map { ($0.name.lowercased(), $0) },
                                            uniquingKeysWith: { a, _ in a })
                    ForEach(Array(reading.placeCharges().enumerated()), id: \.offset) { _, charge in
                        statementChargeRow(charge, place: places[charge.place.lowercased()], mask: mask)
                    }
                }
            }
        case .fees:
            // The skeleton stands only until the first read (it stood
            // forever over a window with no sends).
            if reading.page.fees.isEmpty && !reading.read { walletTypingSection }
            // **NO SENDS DRAWS WHAT WOULD FILL IT (prd §769; 2026-12-07):**
            // the page was a zero over nothing. The list's name and its rows
            // as shapes; the figure's line ("No sends yet") says the rest, so
            // no footnote (Fable's pass, 2026-12-09).
            if reading.page.fees.isEmpty && reading.read {
                walletCard(String(localized: "By network"), glyph: WalletSection.fees.glyph) {
                    DSSkeletonRows()
                        .walletStackRow()
                        .accessibilityHidden(true)
                }
            }
            if !reading.page.fees.isEmpty {
                walletCard(String(localized: "By network"), glyph: WalletSection.fees.glyph) {
                    ForEach(reading.page.fees, id: \.name) { network in
                        statementFeeRow(network, of: reading.page.feesTotal, mask: mask)
                    }
                }
            }
        case .roundUps:
            // **THE RING, WHERE IT CAME FROM, THEN ONE DOOR (the canvas's
            // "Round-ups page (2)", 2026-12-07):** each send's change, then
            // how it works (Account). The door to its buys in Transactions
            // went (owner, 2026-12-10): it sent you off the page to read
            // what the list above already names.
            walletRoundUpsFrom
            Section {
                statementDoor(String(localized: "Settings")) {
                    chrome.openSettings()
                }
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Activity

    /// **ACTIVITY, THE STREAM (prd §1480 item 3).** Every transaction by day,
    /// no header, no cap but the room's own fetch, then the door to the whole
    /// history behind it.
    @ViewBuilder
    func walletActivitySections(_ all: [Thing], nextEventID: UUID?) -> some View {
        let moves = Self.walletMoves(all)
        let stream = walletStream(moves, cap: nil)
        if stream.rows.isEmpty {
            walletSkeletonRowsSection
        } else {
            walletStreamSections(stream.rows, ownMoves: stream.ownMoves, nextEventID: nextEventID,
                                 scaled: true)
            walletSeeAllSection(older: all.count >= min(Self.sourceRoomFetchLimit, rowBudget ?? .max) || selectedWallet != nil || selectedSeat != nil)
        }
    }

    /// What each move adds to Activity's box and its days (prd §2039): its
    /// dollars, its way, and whether the money stayed yours, read by the
    /// rows' own rule (§2025) so a figure never counts what a row draws grey.
    static func walletActivityEntries(_ things: [Thing]) -> [WalletActivityMoney.Entry] {
        let paired = Set(walletOwnPairs(things).flatMap { [$0.sent, $0.received] })
        return things.map { thing in
            let direction = thing.transferDirection
            let received: Bool? = direction == "received" ? true : direction == "sent" ? false : nil
            let named = thing.transferCounterparty?.isEmpty == false || thing.counterpartyAddress != nil
                || WalletCards.isSpend(thing)
            let words = named ? nil : WalletRowWords.read(thing.title)
            let stayed = paired.contains(thing.id) || (words?.stayed == true && words?.spent != true)
                || AppleWalletBridge.isCardPayment(thing)
            return .init(at: thing.capturedAt, usd: walletRowUSD(thing), received: received, stayed: stayed)
        }
    }

    /// The rows the pane's Activity holds before its door.
    static let walletPaneRows = 8

    /// **THE PANE'S ACTIVITY (prd §1742).** Beside a pane the Wallet's box
    /// stood over an empty column: the phone keeps every list behind a door
    /// (§1480) because it has one column, and the Mac has two. Under the box
    /// the pane lists the newest moves by day, then the door to Activity,
    /// which opens in the list column as every Wallet page does. Nothing
    /// while there are no moves: the box stands alone, as it did.
    @ViewBuilder
    func walletPaneActivity(_ all: [Thing], nextEventID: UUID?) -> some View {
        let moves = Self.walletMoves(all)
        let stream = walletStream(moves, cap: Self.walletPaneRows)
        if !stream.rows.isEmpty {
            walletCard(WalletSection.activity.label, glyph: WalletSection.activity.glyph) {
                walletStreamSections(stream.rows, ownMoves: stream.ownMoves, nextEventID: nextEventID)
                if moves.count > Self.walletPaneRows {
                    DSMoreRow(title: Text("All activity")) {
                        withAnimation(DS.Motion.standard) { chrome.walletSection = .activity }
                    }
                    .walletListRow()
                }
            }
        }
    }
}

/// **YOUR ACCOUNT'S BOX (prd §1480 item 6):** who it is — the face, the name,
/// the address to copy. The one place the WHOLE address stands (user,
/// 2026-10-31: "this is the one place seeing entire address maybe is
/// helpful"), centred as a person's page opens (the canvas's C): the face,
/// the name, the address in Receive's grid (§1586), then Copy address. The
/// grid copies on a tap too.
struct WalletYourAccountFigure: View {
    let address: String?
    @State private var profileOpen = false

    var body: some View {
        if let address {
            VStack(spacing: DS.Space.s1) {
                // **THE FACE AND THE NAME ARE YOURS TO SET HERE (prd §1860,
                // user: "on your account page user should be able to tap to
                // add their name and avatar just like in settings").** One
                // tap asks the name-and-photo question (`ProfileEditing`);
                // the name you gave leads, else the account's label.
                // **LEFT, IN THE ROWS' COLUMN, ABOUT HALF THE HEIGHT
                // (design pass D35, owner, 2026-12-10):** centred in the
                // box the face and name took ~270pt while every line under
                // them stands at the left edge; the box hugs them now
                // (`walletHeadHugs`).
                Button { profileOpen = true } label: {
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        WalletFace(address: address, size: DS.Face.seat, circular: true)
                        Text(verbatim: ProfileStore.shared.name
                                ?? WalletStore.shared.displayName(forWatched: address)
                                ?? WalletStore.yourAccountName)
                            .dsText(.heading24).foregroundStyle(DS.textPrimary)
                            .lineLimit(1)
                            .padding(.top, DS.Space.s1)
                            .contentTransition(.opacity)
                    }
                }
                .buttonStyle(RowPress())
                .accessibilityHint(Text("Changes your name or photo"))
                .profileEditing(isPresented: $profileOpen)
                // No address under the name (prd §1947, user: "is user going to
                // understand what that is … why do we have that one instead
                // of the others"): each account copies its own, in Your accounts.
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            DSFigureReading(number: String(localized: "No account yet"),
                            caption: String(localized: "Move makes one"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
