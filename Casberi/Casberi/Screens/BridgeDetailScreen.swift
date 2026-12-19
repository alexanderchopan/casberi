import SwiftUI
import SwiftData

/// A bridge's detail — the app, what it can do (sentences), and its
/// controls: Reconnect when broken, Pause, Disconnect with keep-or-purge. No "ask before acting" switch, and the reason has narrowed
/// rather than gone away (2026-08-29): no bridge writes back to a SOURCE, so a
/// per-bridge writes toggle would still be a dead control. The one write this
/// app can make — Safe's co-signature (prd §425/§426) — is not governed by a
/// standing switch by design: it is asked for per transaction, on the sheet,
/// behind Face ID, which is a stronger consent than a toggle set once and
/// forgotten. A writes toggle returns only if a bridge ever gains a write that
/// runs unattended.
struct BridgeDetailScreen: View {
    let bridgeID: String
    @Environment(BridgeStore.self) private var store
    @Environment(\.modelContext) private var modelContext
    /// The page's one presentation (`AccountPage.sheet`).
    @State private var sheet: AccountPageSheet?

    private var bridge: BridgeApp? {
        store.bridges.first { $0.id == bridgeID }
    }

    /// ON THE ACCOUNT PAGE since prd §639 (2026-09-06). This was the one
    /// manage screen off the chassis, and the one that said "Remove" where
    /// every other screen says "Disconnect". The "Last delivered" receipt is
    /// the Activity row now; the keep-or-purge dialog is
    /// `BridgeDisconnectSection`'s, not a second copy; Pause is the exit row.
    /// What stays is what only this screen knows: the seat's own capability
    /// sentences, and the Photos-on-limited-access remedy.
    var body: some View {
        if let bridge {
            AccountPage(
                name: bridge.name, seatID: bridge.id, source: bridge.name,
                state: AccountPageState.of(name: bridge.name, seatID: bridge.id,
                                           connected: true, store: store),
                // A seat with no dedicated screen holds no store of its own
                // to clear — the seat IS the connection.
                teardown: {},
                sheet: $sheet,
                act: { actBlock(bridge) },
                more: { EmptyView() },
                keySheet: { EmptyView() }
            )
        }
    }

    /// The act slot. A seat needing attention leads with its remedy; a
    /// healthy one, which has nothing to add, leads with what it reads —
    /// sentences, not scopes, the store's own.
    @ViewBuilder private func actBlock(_ bridge: BridgeApp) -> some View {
        if bridge.status == .attention {
            // The component, not a glass pill (prd §613). This
            // is a manage page's one verb, which is what §190
            // made the slab FOR — and glass is the floating
            // layer's material by §8, never content's.
            DSSlabButton(tile: .reconnect, title: String(localized: "Reconnect"),
                         systemImage: "arrow.triangle.2.circlepath") {
                store.reconnect(bridge.id)
                DSHaptic.success()
            }
        } else if !bridge.can.isEmpty {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                ForEach(Array(bridge.can.enumerated()), id: \.element) { i, sentence in
                    Text(sentence)
                        .dsText(.body20).foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .staggerIn(index: i)
                }
            }
        }
    }
}
