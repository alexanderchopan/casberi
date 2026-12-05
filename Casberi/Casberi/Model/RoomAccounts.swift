import Foundation

/// THE APPS A MERGED ROOM'S ACCOUNT MENU LISTS (prd §1048b; every merged room
/// gets this menu). When a category becomes one room, its apps stop
/// being rooms of their own and become entries in the room's menu, and a pick
/// narrows the room to that app.
///
/// One table per room, read by the menu, the row filter and the total, so the
/// three cannot disagree about what an app owns. Every merged room has its
/// table here.
enum RoomAccounts {

    struct Seat: Equatable {
        /// The catalogue's name for it (`BridgeApp.name`), which is how the
        /// menu knows it is connected.
        let name: String
        /// The `Thing.source` its rows land under, when they ride this room.
        let source: String?
        /// The `WalletPortfolio` holder id its money sits under in the total,
        /// matched exactly or as a prefix ending in ":".
        let holder: String?
        /// The menu section it stands in.
        let group: String
        /// The mark the menu draws.
        let mark: String
        /// Where a door that names the app lands (prd §1738). `.pick` narrows
        /// the room to it and lists it in the room's menu. The others have no
        /// pick: their money is already a section of the Wallet, so the door
        /// lands on that section and the menu never lists them. Their rows
        /// still ride the room (`host(ofSource:)`).
        var landing: Landing = .pick

        enum Landing: Equatable {
            case pick
            /// Holdings, at Private: Privacy Pools and Railgun.
            case privateHoldings
            /// Your account, where its keys and signers are: Safe.
            case yourAccount
            /// Activity, where its rows are: Peer, no app since 2026-12-05.
            /// Its reader still lands your Peer trades, and they stand in the
            /// Wallet through this seat; there is nothing else to pick.
            case activity
        }

        /// Whether the room's menu lists it and a scope may name it.
        var picks: Bool { landing == .pick }

        /// Whether a row of `source` is this app's: its own source, its
        /// catalogue name, or a name it was renamed from (`Corpus.renamedSources`).
        func owns(_ source: String) -> Bool {
            source == self.source || source == name
                || Corpus.renamedSources[source]?.current == name
        }

        func holds(_ holderID: String) -> Bool {
            guard let holder else { return false }
            return holder.hasSuffix(":") ? holderID.hasPrefix(holder) : holderID == holder
        }
    }

    /// A seat's scope id. The Wallet's other scopes are addresses, and no
    /// address starts with this.
    static let seatPrefix = "seat:"

    static func scopeID(_ seat: Seat) -> String { seatPrefix + seat.name }

    static func isSeat(_ scope: String?) -> Bool { scope?.hasPrefix(seatPrefix) ?? false }

    /// The seat a scope names in `room`, or nil for All or an address.
    static func seat(_ scope: String?, in room: String) -> Seat? {
        guard let scope, scope.hasPrefix(seatPrefix) else { return nil }
        let name = String(scope.dropFirst(seatPrefix.count))
        return seats(for: room).first { $0.name == name }
    }

    /// Every app the room can list, in menu order. The menu shows the
    /// connected ones (`connected`).
    static func seats(for room: String) -> [Seat] {
        switch room {
        case CategoryFold.walletRoom: return wallet
        case readingRoom: return reading
        case agentsRoom: return agents
        case mediaRoom: return media
        case lifeRoom: return life
        case dayRoom: return day
        case workRoom: return work
        case socialRoom: return social
        case Pinboard.room: return notes
        default: return []
        }
    }

    /// Matched on the catalogue name or the row source: a seat can register
    /// under either ("Privacy Pools" is the offer, "Privacy Pools" lands
    /// the rows).
    static func connected(in room: String, names: Set<String>) -> [Seat] {
        seats(for: room).filter { names.contains($0.name) || ($0.source.map(names.contains) ?? false) }
    }

    static func isConnected(_ seat: Seat, names: Set<String>) -> Bool {
        names.contains(seat.name) || (seat.source.map(names.contains) ?? false)
    }

    /// Whether `source` is an app folded into a merged room, and which room
    /// (prd §1048, step 4): its rows ride that room, it has no room of its
    /// own, and every door that named its room lands in the merged room
    /// scoped to it. Nil for a source that is its own room.
    static func host(ofSource source: String) -> (room: String, seat: Seat)? {
        // Day's apps are Day's in the catalogue since prd §1347, so no room
        // has to be asked first. Notes is asked LAST: Obsidian, Apple Journal
        // and Day One left Life for the Notes category (§1347) and their rows
        // stand in Notes (§1235), so Notes hosts them; Notion joined them
        // (prd §1358).
        for room in mergedRooms + [Pinboard.room] {
            if let seat = seats(for: room).first(where: { $0.owns(source) }) {
                return (room, seat)
            }
        }
        return nil
    }

    /// Every room that has absorbed apps. Each is named for its category,
    /// so the category's tray row and the room are one name (the Wallet's
    /// balance room always was).
    static let mergedRooms: [String] = [CategoryFold.walletRoom, agentsRoom, mediaRoom,
                                          lifeRoom, dayRoom, workRoom, socialRoom]

    /// The Reading room (prd §1049, §1050d, §1051a, built §1052) folded into
    /// Media (prd §1204). The name stays as the source a shared article is
    /// stamped with (`ShareHome`) and the key of Media's Read half; no room
    /// carries it, and a door that names it lands on Media's Read.
    static let readingRoom = "Reading"

    /// The Agents room (prd §1049, built §1054).
    static let agentsRoom = "Agents"

    /// The Media room (prd §1049, §1050b, built §1055).
    static let mediaRoom = "Media"

    /// The Life and Day rooms (prd §1049, §1050c, built §1056). Life is a
    /// category; Day is not since the six categories (2026-12-05): it is the
    /// Feed's section of Life's calendars and to-dos (`dayGroup`), and its
    /// room on iPad and the Mac.
    static let lifeRoom = "Life"
    static let dayRoom = "Day"

    /// The Build room (prd §1049, built §1057 as Work; Build since the six
    /// categories, 2026-12-05).
    static let workRoom = "Build"

    /// What the Build room was called (2026-12-05): a door that still names
    /// it (a stored order, a link, a widget) lands in Build.
    static let legacyWorkRoom = "Work"

    /// The Social room (prd §1068): the networks fold in, the last category
    /// to become one room.
    static let socialRoom = "Social"

    /// The merged room a category opens, nil while the category still opens
    /// its apps' own rooms.
    static func room(ofCategory category: String) -> String? {
        if category == readingRoom { return mediaRoom }
        return mergedRooms.contains(category) ? category : nil
    }

    /// Every source a room's query, its row filter and its safety-net probe
    /// fetch: the room alone, or the room with every app it folded in.
    static func roomSources(_ room: String) -> [String] {
        let seats = seats(for: room)
        let names = Set(seats.map(\.name))
        // Rows stamped under a seat's old name still belong to it (§647).
        let renamed = Corpus.renamedSources.filter { names.contains($0.value.current) }.keys.sorted()
        // Media's query also reads the rows a share stamped "Reading"
        // (`ShareHome`): the Reading room folded into Media (prd §1204), and
        // a share from a device on an older build still lands there.
        let legacy = room == mediaRoom ? [readingRoom] : []
        return [room] + legacy + seats.compactMap(\.source) + renamed
    }

    /// Whether a row is Media's Read half (prd §1204): an app that was
    /// Reading's, or a share stamped "Reading". Everything else in Media is
    /// Play. Read the set once per body, never per row.
    static var readSources: Set<String> { Set(roomSources(readingRoom)) }

    /// Whether a row of `source` belongs in `room` as a folded app's row.
    static func rides(room: String, source: String) -> Bool {
        source != room && roomSources(room).contains(source)
    }

    private static let safes = String(localized: "Safes")
    private static let appWallets = String(localized: "App accounts")
    private static let exchanges = String(localized: "Exchanges and banks")
    private static let cards = String(localized: "Cards")
    private static let trades = String(localized: "Trades and privacy")
    private static let names = String(localized: "Names")

    /// A category's catalogue members as seats, A to Z (§995's order for a
    /// room's picks): a room whose apps have no money to slice and no screen
    /// of their own needs no table of its own, so a new app in the category
    /// joins the menu with nothing to add here. `group` is empty: the menu
    /// draws flat.
    private static func catalogSeats(_ category: String) -> [Seat] {
        BridgeCatalog.allOffers.filter { BridgeCatalog.category(of: $0) == category }
            .map { Seat(name: $0.name, source: $0.name, holder: nil, group: "", mark: $0.name) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Reading's (prd §1049): RSS, Substack, Bookmarks, NerdWallet, L2BEAT
    /// and Walletbeat (§1051a). Since §1204 not a
    /// room but Media's Read half: the apps whose catalogue group is Reading
    /// or Saves, which the catalogue files under Media.
    private static let reading: [Seat] = media.filter { seat in
        BridgeCatalog.allOffers.contains { $0.name == seat.name && readGroups.contains($0.group) }
    }

    /// The catalogue groups that read (prd §1204).
    static let readGroups: Set<String> = ["Reading", "Saves"]

    /// Agents' (prd §1049): every agent, its imported history and its keyed
    /// conversations alike.
    private static let agents = catalogSeats(agentsRoom)

    /// Media's (prd §1049, §1050b): YouTube, Twitch,
    /// Podcasts, Steam, Pinterest and Photos.
    private static let media = catalogSeats(mediaRoom)

    /// Life's room (prd §1049): Files and Dropbox. Mail is Social's since the
    /// six categories (2026-12-05). The calendars and to-dos are Life's in
    /// the catalogue but stand in Day, and the apps you write in stand in
    /// Notes, so neither is this room's: each row keeps one host.
    private static let life = catalogSeats(lifeRoom).filter { seat in
        !day.contains { $0.name == seat.name } && !Pinboard.writtenSources.contains(seat.name)
    }

    /// Notes' (prd §1235): the apps you write in, picked from their tray
    /// icons, so "Notes · Obsidian". Obsidian, Apple Journal and Day One are
    /// the Notes category's since §1347, Notion with them since §1358.
    private static let notes: [Seat] = Pinboard.writtenSources.sorted {
        $0.localizedStandardCompare($1) == .orderedAscending
    }.map { Seat(name: $0, source: $0, holder: nil, group: "", mark: $0) }

    /// Day's (prd §1049): Calendar, Reminders, Todoist, Cal.com and Calendly,
    /// the catalogue's Schedule group, which files under Life.
    private static let day: [Seat] = BridgeCatalog.allOffers.filter { $0.group == dayGroup }
        .map { Seat(name: $0.name, source: $0.name, holder: nil, group: "", mark: $0.name) }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    /// The catalogue group whose apps the Day section is built from (prd
    /// §1239): calendars and to-dos, the Day category's (§1347).
    static let dayGroup = "Schedule"

    /// Whether a row is Day's: it stands in Day's section, never in Life's.
    static func isDaySource(_ source: String) -> Bool {
        day.contains { $0.owns(source) }
    }

    /// Work's (prd §1049): every builder seat, Dodo Payments included.
    private static let work = catalogSeats(workRoom)

    /// Social's (prd §1068): X, Instagram, TikTok, Snapchat, Telegram,
    /// Threads and Bluesky, Contacts since 2026-10-30, and Gmail and iCloud
    /// Mail since the six categories (2026-12-05). Contacts lands no
    /// row (§916), so it never reaches the menu.
    private static let social = catalogSeats(socialRoom)

    /// The Wallet's (prd §1048; Bitrefill since §1051a). L2BEAT and Walletbeat
    /// are Reading's (§1051a), not the Wallet's.
    private static let wallet: [Seat] = [
        Seat(name: "Safe", source: SafeBridge.sourceName,
             holder: nil, group: safes, mark: "Safe", landing: .yourAccount),
        Seat(name: "Privy", source: PrivyHomeFeed.source,
             holder: WalletPortfolio.privyHolderPrefix, group: appWallets, mark: "Privy"),
        Seat(name: ExchangeBridge.Venue.coinbase.display, source: nil,
             holder: ExchangeBridge.Venue.coinbase.rawValue, group: exchanges, mark: "Coinbase"),
        Seat(name: ExchangeBridge.Venue.kraken.display, source: nil,
             holder: ExchangeBridge.Venue.kraken.rawValue, group: exchanges, mark: "Kraken"),
        Seat(name: ExchangeBridge.Venue.binance.display, source: nil,
             holder: ExchangeBridge.Venue.binance.rawValue, group: exchanges, mark: "Binance"),
        Seat(name: ExchangeBridge.Venue.geminiExchange.display, source: nil,
             holder: ExchangeBridge.Venue.geminiExchange.rawValue, group: exchanges,
             mark: "Gemini Exchange"),
        Seat(name: "Wise", source: WiseShape.source,
             holder: WalletCash.holderPrefix + "wise", group: exchanges, mark: "Wise"),
        Seat(name: "SimpleFIN", source: SimpleFINShape.source,
             holder: SimpleFINShape.holderPrefix, group: exchanges, mark: "SimpleFIN"),
        Seat(name: "Acorns", source: AcornsLive.source,
             holder: nil, group: exchanges, mark: "Acorns"),
        Seat(name: "Apple Wallet", source: AppleWalletBridge.sourceName,
             holder: WalletCash.holderPrefix + "applewallet:", group: cards, mark: "Apple Wallet"),
        Seat(name: "MetaMask Card", source: MetaMaskCardBridge.source,
             holder: nil, group: cards, mark: "MetaMask Card"),
        Seat(name: "ether.fi", source: EtherFiCash.source,
             holder: nil, group: cards, mark: "ether.fi"),
        Seat(name: "Plasma One", source: PlasmaOneCard.source,
             holder: nil, group: cards, mark: "Plasma One"),
        Seat(name: "Privacy.com", source: WalletCards.privacySource,
             holder: nil, group: cards, mark: "Privacy.com"),
        Seat(name: "CardPointers", source: CardPointersIngest.source,
             holder: nil, group: cards, mark: "CardPointers"),
        Seat(name: "Rocket Money", source: RocketMoneyLive.source,
             holder: nil, group: cards, mark: "Rocket Money"),
        Seat(name: "Bitrefill", source: "Bitrefill",
             holder: WalletCash.holderPrefix + "bitrefill", group: cards, mark: "Bitrefill"),
        // Not an app (2026-12-05): no offer, no record, never in the menu.
        // The seat stays so Peer's rows keep riding the Wallet's query and
        // Activity, and "Peer" never becomes a room of its own.
        Seat(name: "Peer", source: PeerBridge.sourceName,
             holder: nil, group: trades, mark: "Peer", landing: .activity),
        Seat(name: "Privacy Pools", source: PrivacyPoolsBridge.sourceName,
             holder: nil, group: trades, mark: "Privacy Pools", landing: .privateHoldings),
        Seat(name: "Railgun", source: RailgunBridge.sourceName,
             holder: nil, group: trades, mark: "Railgun", landing: .privateHoldings),
        Seat(name: TacitAccount.name, source: nil,
             holder: nil, group: trades, mark: TacitAccount.name, landing: .privateHoldings),
        Seat(name: "ENS", source: ENSWatch.source,
             holder: nil, group: names, mark: "ENS"),
    ]
}
