import SwiftUI

/// What an app you link is, said as its row's grey line (owner, 2026-12-21:
/// "it should say bank, exchange, card, app"). Its category said "Wallet" on
/// nearly every row, which told nobody anything.
enum LinkKind {
    private static let exchanges: Set<String> = ["Coinbase", "Kraken", "Binance", "Gemini Exchange"]
    private static let cards: Set<String> = ["Apple Wallet", "MetaMask Card", "Plasma One", "ether.fi", "Privacy.com"]

    static func word(_ app: String) -> String {
        if app == SimpleFINShape.source { return String(localized: "Bank") }
        if exchanges.contains(app) { return String(localized: "Exchange") }
        if cards.contains(app) { return String(localized: "Card") }
        return String(localized: "App")
    }
}

/// **ONE LIST IN TWO PLACES (owner, 2026-12-21):** Linked, and Link an account
/// in the +. The app's mark, its name, what it is; a + to add, a grey check
/// once it is yours. A bank with no row of its own comes through SimpleFIN,
/// which the last row says.
struct LinkList: View {
    let names: [String]
    let open: (String) -> Void
    @Environment(BridgeStore.self) private var bridges

    var body: some View {
        let yours = Set(bridges.bridges.filter { $0.status != .paused }.map(\.name))
        LazyVStack(alignment: .leading, spacing: 0) {
            // First (owner, 2026-12-22: "we should make it first"): most
            // banks have no row of their own, and it was under every app.
            LinkMissing(open: open)
            ForEach(names, id: \.self) { name in
                LinkRow(name: name, line: LinkKind.word(name), app: name,
                        linked: yours.contains(name)) { open(name) }
            }
        }
    }
}

/// "Don't see yours? Add SimpleFIN": the head of the list, and the answer to a
/// bank's name the search does not know.
struct LinkMissing: View {
    let open: (String) -> Void
    @Environment(BridgeStore.self) private var bridges

    var body: some View {
        let app = SimpleFINShape.source
        let linked = bridges.bridges.contains { $0.name == app && $0.status != .paused }
        LinkRow(name: String(localized: "Don't see yours?"),
                line: linked ? String(localized: "Add it in SimpleFIN") : String(localized: "Add SimpleFIN"),
                app: app, linked: linked) { open(app) }
    }
}

private struct LinkRow: View {
    let name: String
    let line: String
    let app: String
    let linked: Bool
    let open: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            open()
        } label: {
            // One row with Track a subscription (owner, 2026-12-20).
            DSFeedRow(name: name, line: Text(verbatim: line)) {
                BridgeIcon(name: app, size: DS.Face.row, circular: true)
            } trailing: {
                Image(systemName: linked ? "checkmark" : "plus")
                    .dsGlyph(.body)
                    .foregroundStyle(linked ? DS.textTertiary : DS.newInk)
                    .dsSymbolSwap(linked)
            }
            .frame(minHeight: DSFeed.headHeight)
            .padding(.vertical, FeedScreen.rowAir)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }
}
