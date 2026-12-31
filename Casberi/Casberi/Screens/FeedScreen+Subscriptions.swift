import SwiftUI
import SwiftData

/// THE WALLET'S SUBSCRIPTIONS, a tile again (a group
/// of Coming up before): each renewal stands on its calendar and their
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
            homeAdd(.subscription)
        } else if let item = items.first(where: { $0.name.localizedCaseInsensitiveCompare(raw) == .orderedSame }) {
            feedSheet = .subscription(item.id)
        }
        #endif
    }

    /// `-delegationSheet YES|unknown|<0x…>` — with `-openRoom Wallet -openSection
    /// permissions`, raise the first delegation's sheet (or the named
    /// contract's) once the read has landed (DEBUG; NSLogs `delegationSheet:`
    /// with every delegation), because a `simctl`-launched capture has no tap.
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

    /// A plan's name as the row says it: the catalogue app's own name when
    /// the merchant is one, else the merchant's name without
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

/// One subscription in the list: its face, its name and what it costs a
/// month. A second line only when the price rose. When it renews is on the
/// calendar, and the date, the yearly price and the card are in its sheet.
struct WalletSubscriptionRow: View {
    let item: Subscriptions.Item
    /// Say the day it next charges: where no calendar stands over the list.
    var renews = false

    var body: some View {
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        // The app's own name when the card's merchant is a catalogue app
        // ("Netflix.com" is Netflix), else the merchant's.
        let name = FeedScreen.shownName(item.name)
        SubscriptionRow(name: name, line: Self.line(item, mask: mask, renews: renews)) {
            figure(mask: mask, style: .price20)
        }
    }

    @ViewBuilder
    private func figure(mask: String?, style: DSTextStyle) -> some View {
        if item.amount == 0 {
            Text(verbatim: SubscriptionWords.free)
                .dsText(.price20).foregroundStyle(DS.textSecondary)
        } else if let monthly = item.monthly {
            Text(verbatim: mask ?? CardSpendRoom.money(monthly, code: item.currency))
                .dsText(style).monospacedDigit().foregroundStyle(DS.textPrimary)
        } else if let amount = item.amount {
            Text(verbatim: mask ?? CardSpendRoom.money(amount, code: item.currency))
                .dsText(.price20).monospacedDigit().foregroundStyle(DS.textTertiary)
        }
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// "Was $10.00", on a price that rose; nothing on any other.
    static func line(_ item: Subscriptions.Item, mask: String?, renews: Bool = false) -> Text? {
        let was = item.was.map {
            Text("Was \(mask ?? CardSpendRoom.money($0, code: item.currency))")
                .foregroundStyle(DS.attentionInk).fontWeight(.medium)
        }
        guard renews, let next = item.next else { return was }
        let day = Text("Renews \(day(next))")
        return was.map { $0 + Text(verbatim: " · ") + day } ?? day
    }
}

// MARK: - Stop tracking from the row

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

/// **A ROW'S HOLD STOPS IT, WHEREVER THE ROW STANDS**:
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
                chrome.flash(String(localized: "Stopped tracking"), detail: item.name)
            } label: {
                Label(String(localized: "Stop tracking"), systemImage: "minus.circle")
            }
        }
    }
}
