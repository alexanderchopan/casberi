import WidgetKit
import SwiftUI

/// Casberi's tiles. Every one of them reads the shared store or the app
/// group — none computes anything, none reaches the network, and none can
/// (see `WidgetPayload`).
///
/// Three widgets, each a small tile: Home's balance with Public and Private,
/// today's transactions as Home's rows, and the Watchlist. Plus the money
/// Live Activity. The Notes tile, the two Control Center note buttons and the
/// recording Live Activity went when Casberi stopped taking notes.
@main
struct CasberiWidgets: WidgetBundle {
    var body: some Widget {
        // The Mac carries no wallet: Feed only there.
        #if !targetEnvironment(macCatalyst)
        WalletWidget()
        #endif
        FeedWidget()
        #if !targetEnvironment(macCatalyst)
        WatchlistWidget()
        MoneyActivity()
        #endif
    }
}
