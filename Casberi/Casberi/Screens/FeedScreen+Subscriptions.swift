import SwiftUI
import SwiftData

/// THE WALLET'S SUBSCRIPTIONS (prd §1105), a tile again since §1111 (a group
/// of Coming up from §1107): each renewal stands on its calendar and their
/// monthly cost is the statement; the list is Add, then every one, most
/// expensive first.
extension FeedScreen {

    /// The seats a scoped room reads subscriptions from: every one on All
    /// (nil), the picked app's on an app pick, none on an address — a wallet
    /// address pays no subscription a reading here can see.
    var walletSubscriptionSources: Set<String>? {
        if let seat = selectedSeat { return seat.source.map { [$0] } ?? [] }
        return chrome.walletScope == nil ? nil : []
    }

    /// What re-reads the tile: a refresh, a change to the hand-added list, or
    /// the demo's pour landing (`DemoPoured`: a pour bumps no pulse).
    var walletSubscriptionsKey: String {
        let stamp = SubscriptionStore.shared.entries.values.map(\.at).max()?.timeIntervalSince1970 ?? 0
        return "\(chrome.refreshPulse):\(DemoPoured.shared.landed):\(SubscriptionStore.shared.entries.count):\(stamp)"
    }

    /// `-subscriptionsSheet add|<name>` — raise the add tray, or one
    /// subscription's sheet by name, once the tile has read (DEBUG; NSLogs
    /// `subscriptionsSheet:`), because a `simctl`-launched capture has no tap.
    func subscriptionsProbe() {
        #if DEBUG
        guard !Self.subscriptionsProbed,
              let raw = UserDefaults.standard.string(forKey: "subscriptionsSheet"), !raw.isEmpty else { return }
        Self.subscriptionsProbed = true
        let items = SubscriptionsReading.shared.items
        NSLog("[Casberi] subscriptionsSheet: %@ (%d items: %@)", raw, items.count,
              items.map { "\($0.name) \($0.monthly ?? -1)" }.joined(separator: ", "))
        if raw == "add" {
            feedSheet = .subscriptionAdd
        } else if let item = items.first(where: { $0.name.localizedCaseInsensitiveCompare(raw) == .orderedSame }) {
            feedSheet = .subscription(item.id)
        }
        #endif
    }

    /// `-delegationSheet YES|unknown|<0x…>` — with `-openRoom Wallet -openSection
    /// permissions`, raise the first delegation's sheet (or the named
    /// contract's) once the read has landed (DEBUG; NSLogs `delegationSheet:`
    /// with every delegation), because a `simctl`-launched capture has no tap
    /// (prd §1594).
    func delegationSheetProbe() {
        #if DEBUG
        guard !Self.delegationSheetProbed,
              let raw = UserDefaults.standard.string(forKey: "delegationSheet"), !raw.isEmpty else { return }
        let all = WalletDelegation.all(walletLive.acting)
        guard !all.isEmpty else { return }
        Self.delegationSheetProbed = true
        NSLog("[Casberi] delegationSheet: %@ (%d: %@)", raw, all.count,
              all.map { "\($0.name ?? "unknown") \($0.delegate) \($0.networks.joined(separator: ",")) app=\($0.app?.scheme ?? "-")" }
                .joined(separator: " | "))
        // `unknown` draws the red sheet over the first one's accounts: the
        // demo's only delegate is MetaMask's, and nothing names this contract.
        if raw == "unknown" {
            feedSheet = .delegation(WalletDelegation(delegate: "0x5e1d0c7a2b9f4e3d8c6a1b0f7e2d9c4a3b8f9f2c",
                                                     name: nil, vendor: nil,
                                                     networks: all[0].networks, accounts: all[0].accounts))
            return
        }
        feedSheet = .delegation(all.first { $0.delegate == raw.lowercased() } ?? all[0])
        #endif
    }

    /// **THE SUBSCRIPTIONS TILE'S LIST (prd §1111).** Every one in the order
    /// it next charges, then, under its own name, what the monthly total
    /// leaves out (no price or no cadence, drawn grey), and Track last.
    ///
    /// No category map (2026-12-07, user: "a treemap which isn't supposed to
    /// be there"): the box states the whole, and the rows say the rest.
    @ViewBuilder
    var walletSubscriptionsSections: some View {
        let all = SubscriptionsReading.shared.items(in: walletSubscriptionSources)
        let counted = Self.subscriptionsByDate(all.filter { $0.monthly != nil || $0.amount == 0 })
        let left = Self.subscriptionsByDate(all.filter { $0.monthly == nil && $0.amount != 0 })
        let soon = Self.nextRenewals(counted)
        let rest = counted.filter { item in !soon.items.contains { $0.id == item.id } }
        if let day = soon.day, !soon.items.isEmpty {
            walletRenewalCard(day: day, items: soon.items,
                              total: counted.compactMap(\.monthly).reduce(0, +))
        }
        Section {
            // The tile names the list (prd §1111), so no group header.
            ForEach(rest) { item in walletSubscriptionButton(item) }
            if left.isEmpty { walletSubscriptionTrack }
        }
        if !left.isEmpty {
            walletCard(String(localized: "Not in the monthly total"), glyph: WalletSection.subscriptions.glyph) {
                ForEach(left) { item in walletSubscriptionButton(item) }
                walletSubscriptionTrack
            }
        }
    }

    /// **THE VERB ENDS THE LIST (2026-12-07):** as Watch a token and Follow
    /// an account do. It led, over the subscriptions it adds to. A pink +
    /// and pink words; it stands with none tracked, since it is how the
    /// first one gets here.
    private var walletSubscriptionTrack: some View {
        DSPushRow(title: Text(SubscriptionWords.track), tint: DS.pickInk, opens: false) {
            feedSheet = .subscriptionAdd
        } leading: {
            walletDoorLead(ScopeTileGlyph.new)
        }
        .walletListRow()
    }

    /// **THE NEXT RENEWAL IS A CARD (owner, 2026-12-11, board C: "Build C").**
    /// What charges on the next day anything charges, from today on, told to
    /// you on one bubble named for the day, most expensive first, each amount
    /// sized by its share of the month as Places sizes a place. The calendar
    /// says when; the card says what it will cost. The rest stay bare under it.
    static func nextRenewals(_ items: [Subscriptions.Item], now: Date = .now,
                             calendar cal: Calendar = .current) -> (day: Date?, items: [Subscriptions.Item]) {
        let today = cal.startOfDay(for: now)
        guard let day = items.compactMap(\.next).filter({ $0 >= today }).min() else { return (nil, []) }
        let due = items.filter { $0.next.map { cal.isDate($0, inSameDayAs: day) } ?? false }
        return (day, due.sorted { ($0.monthly ?? 0) > ($1.monthly ?? 0) })
    }

    /// The card: "Renews Jan 1" and how far off, then its rows.
    @ViewBuilder
    private func walletRenewalCard(day: Date, items: [Subscriptions.Item], total: Double) -> some View {
        let renews = items.allSatisfy { $0.cadenceDays != nil }
        let title = renews ? String(localized: "Renews \(WalletSubscriptionRow.day(day))")
                           : String(localized: "Next charge \(WalletSubscriptionRow.day(day))")
        SectionPanelGroup {
            SectionPanelName(name: title, glyph: WalletSection.subscriptions.glyph) {
                // The header ends in its own Spacer, so the words take the
                // width themselves (a second Spacer split it in half), yield
                // it to the day's name, and close the header's one gap before
                // that Spacer, so they end on the amounts' edge.
                Text(verbatim: Self.renewalDistance(day))
                    .dsText(.fact15).foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, -DSRoomChassis.headGap)
                    .layoutPriority(-1)
            }
        } rows: {
            Section {
                ForEach(items) { item in
                    walletSubscriptionButton(item, rung: HoldingsAssets.rung(worth: item.monthly ?? 0, of: total))
                }
            }
        }
        .environment(\.feedSectionPanelFilled, SectionPanel.bubbled)
        .environment(\.feedSectionTold, true)
    }

    /// "Today", "Tomorrow", "In 22 days".
    static func renewalDistance(_ day: Date, now: Date = .now, calendar cal: Calendar = .current) -> String {
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: day)).day ?? 0
        switch days {
        case ...0: return String(localized: "Today")
        case 1: return String(localized: "Tomorrow")
        default: return String(localized: "In \(days) days")
        }
    }

    /// The next charge first; one with no date after every dated one, by name.
    static func subscriptionsByDate(_ items: [Subscriptions.Item]) -> [Subscriptions.Item] {
        items.sorted { a, b in
            switch (a.next, b.next) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        }
    }

    private func walletSubscriptionButton(_ item: Subscriptions.Item,
                                          rung: HoldingsAssets.Rung? = nil) -> some View {
        Button {
            feedSheet = .subscription(item.id)
        } label: {
            WalletSubscriptionRow(item: item, rung: rung)
                .contentShape(Rectangle())
                // Just tracked: one pink pass as it lands (prd §1199).
                .arrivalWash(SubscriptionStore.shared.justTracked(item.id), hue: DS.brand)
        }
        .buttonStyle(RowPress())
        .contextMenu { stopTrackingMenu(item) }
        .dsHover()
        .walletListRow()
    }

    /// A plan's name as the row says it: the catalogue app's own name when
    /// the merchant is one (§1113's rule), else the merchant's name without
    /// its web suffix when that is a service we draw a mark for ("Netflix.com"
    /// is Netflix), else the name as the card wrote it.
    static func shownName(_ raw: String) -> String {
        if let offer = ServiceIdentity.offer(forPlan: raw, in: ServiceLinks.catalogue) { return offer }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex,
              name[name.index(after: dot)...].allSatisfy(\.isLetter) else { return raw }
        let base = String(name[..<dot])
        return BridgeIcon.hasMark(base) ? base : raw
    }

}

/// One subscription in the list: its face, its name, what it costs a month,
/// and one line — a word when it carries one, then when it renews and what
/// pays it.
struct WalletSubscriptionRow: View {
    let item: Subscriptions.Item
    /// On the next renewal's card: its amount at its share's rung, and a line
    /// that says its history, since the card names the day.
    var rung: HoldingsAssets.Rung? = nil

    var body: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        // The app's own name when the card's merchant is a catalogue app
        // ("Netflix.com" is Netflix, §1113's rule), else the merchant's.
        let name = FeedScreen.shownName(item.name)
        if let rung, rung > .plain {
            HStack(spacing: DS.Space.s3) {
                SubscriptionFace(name: name)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        // Only the number grows, as on Places.
                        Text(verbatim: name)
                            .dsText(.body17).foregroundStyle(DS.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: DS.Space.s2)
                        figure(mask: mask, style: Self.figure(rung))
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    Self.renewalLine(item, mask: mask)
                        .dsText(.fact15).foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(minHeight: FeedScreen.holdingsPitch(rung))
        } else {
            SubscriptionRow(name: name,
                            line: rung == nil ? Self.line(item, mask: mask) : Self.renewalLine(item, mask: mask)) {
                figure(mask: mask, style: .price17)
            }
        }
    }

    @ViewBuilder
    private func figure(mask: String?, style: DSTextStyle) -> some View {
        if item.amount == 0 {
            Text(verbatim: SubscriptionWords.free)
                .dsText(.price17).foregroundStyle(DS.textSecondary)
        } else if let monthly = item.monthly {
            Text(verbatim: mask ?? CardSpendRoom.money(monthly, code: item.currency))
                .dsText(style).monospacedDigit().foregroundStyle(DS.textPrimary)
        } else if let amount = item.amount {
            Text(verbatim: mask ?? CardSpendRoom.money(amount, code: item.currency))
                .dsText(.price17).monospacedDigit().foregroundStyle(DS.textTertiary)
        }
    }

    /// A share's rung on the card: half the month and more at 28, a tenth
    /// at 20, the rest the row's 17 (the board's sizes; Places' hero is a
    /// page's single figure, so it stops a step under).
    static func figure(_ rung: HoldingsAssets.Rung) -> DSTextStyle {
        switch rung {
        case .hero: .price28
        case .large: .price20
        case .medium, .plain: .price17
        }
    }

    /// On the card: a price rise first, then since when and what it has cost
    /// ("Since March · $1,800 so far"); one Casberi has never seen charged
    /// says what pays it, or how it is billed.
    static func renewalLine(_ item: Subscriptions.Item, mask: String?) -> Text {
        var rest: [String] = []
        if let since = item.since {
            let sameYear = Calendar.current.isDate(since, equalTo: .now, toGranularity: .year)
            let when = sameYear ? since.formatted(.dateTime.month(.wide)) : since.formatted(.dateTime.year())
            rest.append(String(localized: "Since \(when)"))
            if let paid = item.paid, paid > 0 {
                rest.append(String(localized: "\(mask ?? CardSpendRoom.money(paid, code: item.currency)) so far"))
            }
        } else {
            if item.isYearly, let amount = item.amount, amount > 0 {
                rest.append(String(localized: "\(mask ?? CardSpendRoom.money(amount, code: item.currency)) yearly"))
            }
            if let pays = item.paysWith { rest.append(pays) }
        }
        let tail = Text(verbatim: rest.joined(separator: " · "))
        guard let was = item.was else { return tail }
        let word = Text("Price rise · was \(mask ?? CardSpendRoom.money(was, code: item.currency))")
            .foregroundStyle(DS.attentionInk).fontWeight(.semibold)
        return rest.isEmpty ? word : word + Text(verbatim: " · ") + tail
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Price rise · was $10.00 · Renews Oct 24 · Apple Card".
    static func line(_ item: Subscriptions.Item, mask: String?) -> Text {
        var rest: [String] = []
        if item.isYearly, let amount = item.amount, amount > 0 {
            rest.append(String(localized: "\(mask ?? CardSpendRoom.money(amount, code: item.currency)) yearly"))
        }
        if let next = item.next {
            if next < Calendar.current.startOfDay(for: .now) {
                rest.append(String(localized: "Expected \(day(next))"))
            } else if item.cadenceDays == nil {
                rest.append(String(localized: "Next charge \(day(next))"))
            } else {
                rest.append(String(localized: "Renews \(day(next))"))
            }
        }
        if let pays = item.paysWith { rest.append(pays) }
        let tail = Text(verbatim: rest.joined(separator: " · "))
        guard let was = item.was else { return tail }
        let word = Text("Price rise · was \(mask ?? CardSpendRoom.money(was, code: item.currency))")
            .foregroundStyle(DS.attentionInk).fontWeight(.semibold)
        return rest.isEmpty ? word : word + Text(verbatim: " · ") + tail
    }
}

// MARK: - Stop tracking from the row (prd §1301)

extension FeedScreen {
    /// A plan you track by hand stops from its row's hold, the sheet's act one
    /// step nearer (user, 2026-10-14: "yes do all", of "let a hold on the row
    /// offer Stop tracking, skipping the sheet"). Choosing it from the menu is
    /// the consent, so no second dialog; the notice says what happened, and
    /// tracking it again is the tray's one tap. A card's plan draws no menu:
    /// what a card shows stays (the sheet's own rule).
    @ViewBuilder
    func stopTrackingMenu(_ item: Subscriptions.Item) -> some View {
        StopMenus.plan(item, context: modelContext, chrome: chrome)
    }

}

/// **A ROW'S HOLD STOPS IT, WHEREVER THE ROW STANDS (prd §1301, §1317)**:
/// its room's list and Sources' list under the box draw the same menu, so a
/// change to what stopping does reaches both.
@MainActor
enum StopMenus {
    /// A plan you track by hand; a card's plan draws no menu.
    @ViewBuilder
    static func plan(_ item: Subscriptions.Item, context: ModelContext, chrome: ShellChrome) -> some View {
        if let manualID = item.manualID {
            Button(role: .destructive) {
                SubscriptionStore.shared.remove(manualID)
                // The list reads its own fetch, so it is read again now.
                Task { await SubscriptionsReading.shared.refresh(context) }
                chrome.flash(String(localized: "Stopped tracking \(item.name)"))
            } label: {
                Label(String(localized: "Stop tracking"), systemImage: "trash")
            }
        }
    }

    /// What you follow (§1301). Where stopping also takes what it brought in
    /// (`FollowingReading.prunes`), the menu asks once more inside itself,
    /// since that removal cannot be taken back.
    @ViewBuilder
    static func follow(_ item: Following.Item, _ room: Following.Room,
                       context: ModelContext, chrome: ShellChrome) -> some View {
        let stop = {
            FollowingReading.shared.stop(item, context: context)
            FollowingReading.shared.refresh(room, context: context)
            chrome.flash(String(localized: "Stopped following \(item.name)"))
        }
        if item.removable {
            if FollowingReading.prunes(item.seat) {
                Menu {
                    Button(role: .destructive, action: stop) {
                        Text("\(room.stopWord) and remove what it brought in")
                    }
                } label: {
                    Label(room.stopWord, systemImage: "trash")
                }
            } else {
                Button(role: .destructive, action: stop) {
                    Label(room.stopWord, systemImage: "trash")
                }
            }
        }
    }
}
