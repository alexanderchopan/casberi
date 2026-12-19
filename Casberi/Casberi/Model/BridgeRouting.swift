import SwiftUI

/// One bridge routing table (2026-07-07). Every bridge that owns a dedicated
/// screen appears exactly once here, carrying its catalog offer name (the
/// setup key) and its BridgeStore seat id (the connected key); the eight token
/// bridges fold in from `TokenBridge`. Both the setup route (an offer's
/// Connect) and the connected route (a seat's Open) read this one table, so
/// adding a bridge is one row — a missed case can never silently push an
/// EmptyView. Replaces the three hand-kept switches (AppsScreen's
/// `SetupDestination` + `connectedDestination`, the catalog row's id/"setup:"
/// routing).
enum BridgeRouter {

    /// A screen a bridge can navigate to.
    enum Destination: Identifiable, Hashable {
        case wallet
        /// Signing for a Safe: this phone as a co-signer, a paired Safe app,
        /// an Enclave owner (prd §425, §913). No offer since prd §1975 (Safe
        /// is Your account, not an app), so no seat opens it: a pairing link
        /// (`casberi://pair`) pushes it.
        case safe
        case exchange(ExchangeBridge.Venue)
        /// ENS (prd §534) — keyless with a FOLLOW list on screen, Walletbeat's
        /// exact reason: as `.token` it would inherit `finishesOnConnect ==
        /// true` and the raised sheet would dismiss itself the moment the first
        /// followed name registered the seat, and the first name almost always
        /// wants a second.
        case ens

        /// Walletbeat is keyless with a WATCH LIST on screen, so it needs its own
        /// destination rather than riding `.token`: as `.token` it would inherit
        /// `finishesOnConnect == true` and the raised sheet would dismiss itself the
        /// moment the first watched wallet registered the seat — and the first wallet
        /// almost always wants a second (prd §419).
        case walletbeat
        /// L2BEAT, for Walletbeat's exact reason (prd §428): keyless, with a WATCH
        /// LIST on screen, so as `.token` it would inherit `finishesOnConnect == true`
        /// and the raised sheet would dismiss itself the moment the first watched
        /// chain registered the seat — and the first chain almost always wants a second.
        case l2beat
        /// CardPointers (prd §420) — its own destination rather than `.token`
        /// because there is no token to paste: sign-in is a device flow, and
        /// the screen has a real state between "signed in" and "connected"
        /// (an account without CardPointers+), which `.token`'s
        /// `finishesOnConnect` would dismiss straight past.
        case cardPointers
        case acorns
        case rocketMoney
        // Privy Home (prd §803c) — a web sign-in, one account.
        case privy
        case token(TokenBridge)
        /// Apple Wallet (prd §313) — FinanceKit. Its own Destination rather
        /// than `.token` because it has no token at all: consent is Apple's
        /// own per-account prompt, and the screen must state the entitlement's
        /// terms BEFORE that prompt is raised.
        case appleWallet
        /// Stripe is a TokenBridge for its key and seat id, but its screen has
        /// its own connected state (a balance and what it watches), so it takes
        /// its own Destination for PostHog's reason — riding `.token` would
        /// give it `finishesOnConnect == true` and dismiss the raised sheet the
        /// moment the key registered the seat.
        case stripe
        /// Polar is a TokenBridge for its token and seat id, but its screen
        /// has its own connected state (a revenue reading and what it
        /// watches), so it takes its own Destination for Stripe's exact
        /// reason — riding `.token` would give it `finishesOnConnect ==
        /// true` and dismiss the raised sheet the moment the token
        /// registered the seat.
        case polar
        /// App Store Connect is a TokenBridge for its vault slot and seat id,
        /// but it takes THREE credentials (a `.p8`, a key ID, an issuer ID)
        /// and its connected state lists the apps it can see — so it takes its
        /// own Destination for PostHog's reason: riding `.token` would give it
        /// `finishesOnConnect == true` and drop the raised sheet the moment
        /// the key was stored, with no key ID entered yet.
        case appStoreConnect
        /// Wise is a TokenBridge for its token and seat id, but its screen
        /// RESOLVES a profile before it can read anything — Sentry's exact
        /// shape, and its exact reason: riding `.token` would finish the
        /// connect the moment the token landed, with no profile picked.
        case wise
        /// Tacit adds with one tap and opens with your co-signer's signature.
        case tacit
        /// SimpleFIN CLAIMS the pasted token for an Access URL and checks it
        /// with one read before keeping it — Wise's reason (prd §1663).
        case simplefin
        /// Every wallet transaction, day by day (2026-07-20) — the page behind
        /// the Wallet feed's "See all". Carries the feed's wallet scope so the
        /// door doesn't silently widen it; nil is every watched wallet.
        case walletHistory(scope: String?)
        /// One picked NFT collection's pieces, three across (prd §943) — the
        /// door on each collection row under the NFTs crown.
        case nftCollection(wallet: String, collection: String, name: String)
        /// The wallet's connection plumbing — chains, WalletConnect key, and
        /// Disconnect (prd §182, 2026-07-22, amending §139). §139 killed doors
        /// to READS ("every safety fact had a better home that isn't a page");
        /// this is configuration, set once and rarely revisited, and it was
        /// charging every visit to the manager rent it shouldn't pay. One door
        /// for the one thing on this screen that actually IS a settings page.
        case walletConnection
        /// A connected seat with no dedicated screen (the demo seats — Gmail,
        /// Calendar, …) — the generic detail page, never EmptyView.
        case detail(id: String)

        /// **Connect raises; Open pushes** (prd §219, 2026-07-25, correcting
        /// §218's split). Connecting is one act, wherever it lands — paste a
        /// key, type a handle, pick a file — so it rises as a sheet over the
        /// page that sold it to you, and you never walk a door to do it.
        /// Coming BACK to a connection later is navigation, and that still
        /// pushes, through `destination(forID:)`.
        ///
        /// §218 split this by screen KIND instead — forms rose, watch-list
        /// managers pushed — on the theory that a manager is a place you
        /// return to. True, but it answered the wrong question: returning is
        /// Open's job, not Connect's. And since the catalog leads with Wallet,
        /// Markets and Social, nearly every app a person actually taps was on
        /// the pushing side, so the change was invisible where it mattered
        /// (user: "i don't see the form rising").
        ///
        /// One exception, and it's about mechanics, not taxonomy: **the wallet
        /// room pushes its own screens** (`.walletConnection`, `.walletHistory`)
        /// through `HomeRoute`, which is the stack BEHIND a sheet — so opening
        /// it in one would send its doors somewhere the person can't see. It's
        /// also where 0xBow's Connect landed (§209).
        /// **NOTHING raises on Mac (2026-08-20, user: "when you go to connect
        /// an app a small modal pops up").**
        ///
        /// The reasoning above is a TOUCH argument and it stays true on touch:
        /// a phone has one screen, so raising a form over the page that sold it
        /// to you really is cheaper than walking a door. A Mac window is not one
        /// screen, and Catalyst does not present this the way iOS does — a modal
        /// with no explicit sizing becomes a **form sheet**, a fixed ~540×620
        /// card floating in the middle of whatever the window's real size is.
        /// So the argument inverts on three counts:
        ///
        ///   • The card is the same size in a 2000pt window as in a 980pt one,
        ///     which is the definition of a layout made for another device.
        ///   • A Catalyst form sheet reports **compact** horizontal size class,
        ///     so `dsAdaptiveContentWidth()` — which every setup screen wears —
        ///     is a no-op inside it. The form gets phone layout in a phone-sized
        ///     box on a desktop.
        ///   • The rail lives OUTSIDE the navigation stack and survives a push,
        ///     so a pushed connect form keeps the app's primary navigation
        ///     beside it. A sheet covers it.
        ///
        /// Pushing costs nothing that raising was buying: there IS no back-stack
        /// to walk on a Mac (⌘[ and the chevron are one gesture, and the rail
        /// never left), and the one behaviour the sheet owned — a one-shot form
        /// leaving once its key lands — is preserved by `ConnectPushWatcher`,
        /// which pops on exactly the same signal after exactly the same beat.
        ///
        /// The iOS exception below is about MECHANICS rather than taxonomy (a
        /// room that pushes its own doors through the stack behind a sheet), and
        /// on Mac that exception is simply the universal case.
        var raisedByConnect: Bool {
            #if targetEnvironment(macCatalyst)
            return false
            #else
            switch self {
            case .wallet, .walletHistory, .walletConnection, .detail:
                return false
            default:
                return true
            }
            #endif
        }

        /// Whether the raised sheet leaves ON ITS OWN once the connection goes
        /// live. A one-shot credential is FINISHED at that moment — staying
        /// would leave someone staring at a manager they reached by pasting a
        /// key. A watch list is not: the first handle usually wants a second
        /// and a third, and dropping the sheet after one would be the app
        /// deciding you were done. Those stay up until they're closed.
        var finishesOnConnect: Bool {
            switch self {
            case .token, .privy, .exchange,
                 // Tacit's Add is one tap and lands on its Wallet page.
                 .tacit:
                true
            default:
                false
            }
        }

        var id: String {
            switch self {
            case .wallet:         "wallet"
            case .safe:           "safe"
            // The venue's own raw value IS the seat id ("kraken", "coinbase"),
            // so the Row above and this can't drift apart.
            case .exchange(let venue): venue.rawValue
            case .ens:            "ens"
            case .walletbeat:     "walletbeat"
            case .l2beat:         "l2beat"
            case .cardPointers:   "cardpointers"
            case .tacit:          TacitAccount.seatID
            case .acorns:         AcornsLive.seatID
            case .rocketMoney:    RocketMoneyLive.seatID
            case .privy:          PrivyHomeFeed.seatID
            case .token(let b):   b.bridgeID
            case .appleWallet:    AppleWalletBridge.seatID
            case .stripe:         TokenBridge.stripe.bridgeID
            case .polar:          TokenBridge.polar.bridgeID
            case .appStoreConnect: TokenBridge.appStoreConnect.bridgeID
            case .wise:            TokenBridge.wise.bridgeID
            case .simplefin:       TokenBridge.simplefin.bridgeID
            case .walletHistory(let scope): "wallethistory:\(scope ?? "all")"
            case .nftCollection(let wallet, let collection, _): "nftcollection:\(wallet):\(collection)"
            case .walletConnection: "walletconnection"
            case .detail(let id): "detail:\(id)"
            }
        }
    }

    /// One dedicated bridge: its catalog offer name, its seat id, its screen.
    private struct Row {
        let offer: String
        let id: String
        let destination: Destination
    }

    /// The dedicated built-in bridges. Token bridges append from
    /// `TokenBridge.allCases`, so their eight setup screens need no rows here.
    private static let rows: [Row] = [
        Row(offer: "Wallet",    id: "wallet", destination: .wallet),
        // (Privacy Pools, Railgun and Safe had rows here until prd §1975:
        // built into Your account, no offers, no seats.)
        // MetaMask Card has no screen of its own (2026-09-20, the shape Gnosis
        // Pay set in prd §222 until §1318 removed it). CONNECT routes to the
        // wallet manager, because watching the wallet is the only real action
        // — the §209 reasoning. What it must never route to is the generic
        // BridgeDetailScreen: that carries a Remove button, and this seat is a
        // MIRROR of "has a watched wallet spent on a card", so removing it
        // would silently re-register on the next foreground — exactly the dead
        // control the honesty rule forbids. OPEN no longer comes here at all:
        // the spends live in the feed, where every other landed thing lives,
        // so it opens that room (`roomSource(forID:)`).
        Row(offer: "MetaMask Card", id: "metamaskcard", destination: .wallet),
        // Plasma One, the same for the same reasons (prd §1311).
        Row(offer: "Plasma One", id: "plasmaone", destination: .wallet),
        // (Aave, Morpho, Uniswap, Hyperliquid and Aerodrome had rows here
        // until prd §515. They are not seats any more: all five land under
        // `source: "Wallet"`, so this table pointed Connect at the wallet
        // manager — a screen that cannot say why you are on it — and Open at
        // the Wallet room, which the Wallet seat's own Open already opens.
        // What the wallet reads for you is stated on the Wallet offer now;
        // `roomSource` below carries the rule that kept them out.)
        Row(offer: "ether.fi",    id: "etherfi",     destination: .wallet),
        // Read-only exchange seats (prd §163) — Wallet group by ruling: their
        // balances merge into the combined total, so they belong beside the
        // wallets they join.
        Row(offer: "Coinbase",  id: "coinbase", destination: .exchange(.coinbase)),
        Row(offer: "Kraken",    id: "kraken",   destination: .exchange(.kraken)),
        Row(offer: "Binance",   id: "binance",  destination: .exchange(.binance)),
        Row(offer: "Gemini Exchange", id: "geminiExchange", destination: .exchange(.geminiExchange)),
        Row(offer: "ENS",        id: "ens",        destination: .ens),
        Row(offer: "Walletbeat", id: "walletbeat", destination: .walletbeat),
        Row(offer: "ETHBEAT",     id: "l2beat",     destination: .l2beat),
        Row(offer: "CardPointers", id: "cardpointers", destination: .cardPointers),
        Row(offer: "Acorns", id: AcornsLive.seatID, destination: .acorns),
        Row(offer: "Rocket Money", id: RocketMoneyLive.seatID, destination: .rocketMoney),
        Row(offer: "Privy", id: PrivyHomeFeed.seatID, destination: .privy),
        Row(offer: "Apple Wallet", id: AppleWalletBridge.seatID, destination: .appleWallet),
        Row(offer: "Stripe", id: "stripe", destination: .stripe),
        Row(offer: "Polar", id: "polar", destination: .polar),
        Row(offer: "App Store Connect", id: "appstoreconnect", destination: .appStoreConnect),
        Row(offer: "Wise", id: "wise", destination: .wise),
        Row(offer: TacitAccount.name, id: TacitAccount.seatID, destination: .tacit),
        Row(offer: "SimpleFIN", id: "simplefin", destination: .simplefin),
    ] + TokenBridge.allCases.filter {
        $0 != .stripe && $0 != .polar && $0 != .appStoreConnect
            && $0 != .wise && $0 != .simplefin
    }.map {
        Row(offer: $0.rawValue, id: $0.bridgeID, destination: .token($0))
    }

    /// Where an offer's Connect leads (setup route), keyed by catalog name.
    /// `nil` = the offer has no dedicated screen — its Connect runs
    /// `BridgeConnect` instead of pushing.
    static func destination(forOffer name: String) -> Destination? {
        return rows.first { $0.offer == name }?.destination
    }

    /// Where a connected seat opens (connected route), keyed by BridgeStore id.
    /// Unknown ids — the demo seats — fall to the generic detail screen.
    static func destination(forID id: String) -> Destination {
        rows.first { $0.id == id }?.destination ?? .detail(id: id)
    }

    /// A catalog offer's `BridgeStore` id — the join the catalog screens need
    /// to ask a seat about itself before it is connected (prd §515: which verb
    /// a wallet-riding seat wears, and what its page says under it). Nil for an
    /// offer with no row, which is every offer that registers no seat.
    static func id(forOffer name: String) -> String? {
        rows.first { $0.offer == name }?.id
    }

    /// The ROOM a connected seat opens INSTEAD of pushing a screen, keyed by
    /// `BridgeStore` id — a real `Thing.source`, never the catalog name. That
    /// is `RoomDoor`'s rule and it matters for the same reason: the two differ
    /// where the catalog brands a seat more fully than the bridge stamps it,
    /// and naming the catalog form lands on a room that can never hold a row,
    /// INVISIBLY (the pop happens, the filter is written, and the empty state
    /// looks like an honest empty state).
    ///
    /// Every entry is a WALLET-RIDING seat with no screen of its own (prd
    /// §494, 2026-08-26). Their Open used to push the wallet MANAGER, which is a
    /// roster of addresses — one step short of the thing the tile advertises:
    /// "Aerodrome · never miss the weekly vote" opened onto a list of wallets,
    /// with the lock's countdown another tap away through that screen's own
    /// `RoomDoor`. These seats are EVIDENCE-gated (`WalletSeatEvidence`), so
    /// one exists only once a real position has been SEEN — which leaves
    /// "show me it" as the only honest thing Open can mean here.
    ///
    /// It had seven entries until prd §515 and has two. The five DeFi
    /// protocols (Aave, Morpho, Uniswap, Hyperliquid, Aerodrome) all land
    /// `source: "Wallet"` (prd §349) — so what this table did for them was
    /// point Open at the room the WALLET seat's own Open opens, which is
    /// §494's fix working exactly as designed and revealing that the seat, not
    /// the door, was the mistake. They are not offers any more. The onchain
    /// cards and ether.fi land under sources of their own and stay: their rows' comment
    /// already said the spends "live in the feed, where every other landed
    /// thing lives", and no other seat opens those rooms.
    ///
    /// Two routes are deliberately UNCHANGED. **Connect** still lands on the
    /// manager (`destination(forOffer:)` above): watching a wallet is the only
    /// real action, and before one is watched there is nothing in a room to
    /// see. **Fix** still lands there too — a broken seat is repaired in the
    /// manager, and sending it to a room would be the dead control the honesty
    /// rule forbids. Only Open moves.
    ///
    /// 0xBow, Railgun and Safe ride wallets too and are NOT here: each
    /// owns a screen carrying something the room can't (a fill history, a
    /// signature queue, this phone's signer key), so pushing it is not a step
    /// short of anything.
    static func roomSource(forID id: String) -> String? {
        switch id {
        // NOTHING MAY ANSWER "Wallet" HERE (prd §515). A seat whose rows land
        // under another seat's source has no room of its own, so its icon is
        // a second door to a room that already has one — which is exactly what
        // Aave, Morpho, Uniswap, Hyperliquid and Aerodrome were until they
        // stopped being offers. The rule is mechanical — `setup-copy-audit.py`
        // check 7e: a catalog seat lands rows under a source of its own, or it
        // is not a seat.
        case "metamaskcard": MetaMaskCardBridge.source
        case "plasmaone": PlasmaOneCard.source
        case "etherfi":   EtherFiCash.source
        default: nil
        }
    }

    /// Open a CONNECTED seat — the one door every catalog Open takes, so the
    /// tile, the shelf row, the Open capsule, the product page and the
    /// `-openBridgeDetail` probe can never disagree about where a seat leads.
    ///
    /// POP FIRST when it is a room. `sourceRequest` is read by `MainSurface`,
    /// which sits BEHIND this pushed stack — asking before popping changes the
    /// room nobody is looking at (`RoomDoor`'s lesson, spelled again here
    /// because this fires from a different stack).
    @MainActor
    static func open(seatID id: String, route: HomeRoute, chrome: ShellChrome) {
        if let room = roomSource(forID: id) {
            route.path = []
            chrome.sourceRequest = room
        } else {
            route.pushBridge(destination(forID: id))
        }
    }
}

/// Renders a `BridgeRouter.Destination` — the single place a bridge screen is
/// constructed, so every `navigationDestination` call site defers here.
struct BridgeDestinationView: View {
    let destination: BridgeRouter.Destination

    var body: some View {
        switch destination {
        case .wallet:         WalletScreen()
        case .safe:           SafeScreen()
        case .ens:            ENSScreen()
        case .walletbeat:     WalletbeatScreen()
        case .l2beat:         L2beatScreen()
        case .cardPointers:   CardPointersScreen()
        case .exchange(let venue): ExchangeSetupScreen(venue: venue)
        case .acorns:         AcornsScreen()
        case .rocketMoney:    RocketMoneyScreen()
        case .privy:          PrivyScreen()
        case .token(let b):   TokenSetupScreen(bridge: b)
        case .appleWallet:    AppleWalletScreen()
        case .stripe:         StripeScreen()
        case .polar:          PolarScreen()
        case .appStoreConnect: AppStoreConnectScreen()
        case .wise:            WiseScreen()
        case .tacit:           TacitScreen()
        case .simplefin:       SimpleFINScreen()
        case .walletHistory(let scope): WalletHistoryScreen(scope: scope)
        case .nftCollection(let wallet, let collection, let name):
            WalletNFTCollectionScreen(wallet: wallet, collection: collection, name: name)
        case .walletConnection: WalletConnectionScreen()
        case .detail(let id): BridgeDetailScreen(bridgeID: id)
        }
    }
}

/// The connect form as a RAISED sheet (prd §218, 2026-07-25) — the bridge's
/// own setup screen, unedited, over the page that sold it to you.
///
/// It owns one rule the pushed route doesn't need: **a one-shot form leaves
/// when it's done.** The moment such a bridge's seat reads `.connected`, the
/// sheet dismisses itself, so nobody is left staring at a manager they arrived
/// at by pasting a key. A watch list stays up — see `finishesOnConnect`. The
/// seat is watched rather than a per-screen callback because there are ~35 of
/// these screens and not one of them had to change to gain this behaviour:
/// `BridgeStore` already records the exact moment a connection becomes real,
/// and it's the same record the product page's proof pill and
/// `BridgeDetailScreen` read.
struct ConnectFormSheet<Deeper: View>: View {
    let destination: BridgeRouter.Destination
    /// The steps taken inside the sheet (`HomeRoute.sheetPath`, prd §1132):
    /// an account page's own doors stack here instead of pushing behind it.
    @Binding var path: [HomeRoute.Node]
    @ViewBuilder let deeper: (HomeRoute.Node) -> Deeper
    @Environment(BridgeStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// Live and healthy. `.attention` deliberately doesn't count — the Fix
    /// path raises this same sheet, and it should stay up until the
    /// connection actually works again.
    private var live: Bool {
        store.bridges.first { $0.id == destination.id }?.status == .connected
    }

    var body: some View {
        NavigationStack(path: $path) {
            BridgeDestinationView(destination: destination)
                // "Done", not "Close" (prd §560, 2026-09-01) — this was the
                // one site in the family with the other word. A connect form
                // is finished rather than abandoned: you either connected or
                // you did not, and both are done.
                .dsSheetDismiss { dismiss() }
                .navigationDestination(for: HomeRoute.Node.self) { deeper($0).dsSheetStep() }
        }
        .environment(\.dsInSheetStack, true)
        // THE GRABBER WENT WITH THE WORD (prd §560, 2026-09-01). A
        // `presentationDragIndicator(.visible)` was here, and this was the
        // only nav sheet that had one: a tray exits by its grabber and a nav
        // sheet by its button, one exit affordance per family, never both
        // stacked above one another. Drag-to-dismiss is untouched — the
        // indicator is the AFFORDANCE, not the gesture.
        //
        // **This sheet had NO sizing of any kind, and it is the one that got
        // reported (2026-08-20, user: "these modals are way too small, user has
        // to scroll to read them in a tiny box").**
        //
        // Mac stopped raising this at all earlier the same day, so the Mac pass
        // never looked at it as a sheet — but an iPad presents it as a form
        // sheet exactly like a Mac did, and it holds a WHOLE setup screen:
        // a hero card, an "Open X settings" button, three steps of instructions,
        // a toggle and a folder picker, in a ~540x620 box. `.page` gives it the
        // window instead.
        //
        // The general lesson, which is why `dsPageSheet` is now idiom-gated
        // rather than `#if targetEnvironment(macCatalyst)`: "the Mac is the odd
        // one out" was the wrong frame. Every REGULAR idiom sizes its sheets,
        // and iPad had been quietly living with the same box all along.
        //
        // `dsNavSheet` is that `.page` plus the presented corner, as the
        // family's one chassis (prd §560).
        .dsNavSheet()
        .onChange(of: live) { _, isLive in
            // A beat, so the screen's own success moment (the icon's coin
            // flip, the proof line counting up) is seen rather than cut off
            // by the dismissal it triggers.
            guard isLive, destination.finishesOnConnect else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                dismiss()
            }
        }
    }
}

/// `ConnectFormSheet`'s one rule, kept for the PUSHED form Mac gets instead
/// (2026-08-20 — see `Destination.raisedByConnect` for why Mac pushes).
///
/// A one-shot form is FINISHED the moment its credential lands, and leaving
/// someone staring at a manager they arrived at by pasting a key is the thing
/// the sheet's self-dismissal exists to prevent. That reasoning is about the
/// FORM, not about the presentation, so it survives the move: same signal (the
/// seat reaching `.connected`), same 700ms beat so the screen's own success
/// moment is seen, and a pop instead of a dismiss.
///
/// **It pops only if this screen is still on top.** `goBack()` removes the last
/// node unconditionally, so a person who navigated onward inside the setup
/// screen during the beat would otherwise have a frame they were reading pulled
/// out from under them. Equality is exact — `Destination` is `Hashable` because
/// `HomeRoute.Node` requires it — so the guard can name the very frame it means.
///
/// Applied to EVERY pushed `.bridge` rather than only to connect pushes, which
/// is safe by construction: `onChange` fires on a CHANGE, and an Open push is
/// already connected at mount, so `live` never transitions and the timer never
/// starts. A destination that isn't `finishesOnConnect` is excluded outright.
private struct ConnectPushWatcher: ViewModifier {
    let destination: BridgeRouter.Destination
    @Environment(BridgeStore.self) private var store
    @Environment(HomeRoute.self) private var route

    private var live: Bool {
        store.bridges.first { $0.id == destination.id }?.status == .connected
    }

    func body(content: Content) -> some View {
        content.onChange(of: live) { _, isLive in
            guard isLive, destination.finishesOnConnect else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                // `topNode`, not `path.last`: in the Accounts pane (prd §876)
                // the form is the pane's top, and `path.last` is `.apps`.
                guard route.topNode == .bridge(destination) else { return }
                route.goBack()
            }
        }
    }
}

extension View {
    /// See `ConnectPushWatcher`: the Mac's pushed form, and since prd §1132
    /// a form stacked inside the phone's one sheet. A form at the sheet's
    /// root is `ConnectFormSheet`, which owns the same rule itself.
    func connectPushWatcher(_ destination: BridgeRouter.Destination) -> some View {
        modifier(ConnectPushWatcher(destination: destination))
    }
}
