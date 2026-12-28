import SwiftUI

/// **ONE LIST IN TWO PLACES (owner, 2026-12-21):** Linked, and Link an account
/// in the +. The app's mark and its name; a + to add, a grey check once it is
/// yours. No "Bank / Exchange / Card / App" line since 2026-12-23 (owner: "the
/// more words we remove the better"). A bank with no row of its own comes through SimpleFIN,
/// which the last row says.
struct LinkList: View {
    let names: [String]
    let open: (String) -> Void
    @Environment(BridgeStore.self) private var bridges
    static func row(_ name: String) -> String { "link." + name }

    var body: some View {
        let yours = Set(bridges.bridges.filter { $0.status != .paused }.map(\.name))
        LazyVStack(alignment: .leading, spacing: 0) {
            // First (owner, 2026-12-22: "we should make it first"): most
            // banks have no row of their own, and it was under every app.
            LinkMissing(open: open)
            ForEach(names, id: \.self) { name in
                LinkRow(name: name, line: nil, app: name,
                        linked: yours.contains(name)) { open(name) }
                    // Its page opens out of it.
                    .background { PageRow(id: Self.row(name)) }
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
    let line: String?
    let app: String
    let linked: Bool
    let open: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            open()
        } label: {
            // One row with Track a subscription (owner, 2026-12-20).
            DSFeedRow(name: name, line: line.map { Text(verbatim: $0) }) {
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
