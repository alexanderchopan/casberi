import Foundation
import SwiftData
import WidgetKit
import SwiftUI

/// Fills the app group the widgets read from (2026-08-14): Home's
/// balance (published by Home), your newest notes, today's transactions
/// and the Watchlist.
///
/// Everything here already existed as a reading the app computes anyway —
/// the figures Home prints, the Watchlist's prices — and was simply never
/// handed across the process boundary. So this
/// adds no computation of its own; it is a publication step, not a feature
/// that runs work.
///
/// The Today widget, the kept-ask widget and their payloads went with the ask
/// (2026-10-01). What they left in the app group is cleared here, once per
/// pass, until it is gone (`retiredKeys`).
@MainActor
enum WidgetPublish {

    /// Publishes every payload and reloads the wallet's timeline only when its
    /// bytes actually changed.
    static func publishAll(context: ModelContext) {
        // The demo doctrine: nothing the demo composes reaches a widget.
        guard !kept else { return }
        guard let group = UserDefaults(suiteName: SharedStore.appGroup) else { return }
        // The Wallet tile is Home's own figures, published by Home as it
        // draws them (`home(_:)`), never re-derived here.
        watchlist(group)

        if WidgetPayload.write(notes(context: context), key: WidgetNotes.key,
                               stampKey: WidgetNotes.stampKey, defaults: group) {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetNotes.kind)
        }
        transactions(context: context)

        sweepRetired(group)
    }

    /// The payloads of widgets that no longer exist: the hero, the
    /// Today and kept-ask tiles with the pictures the Today rows led with
    /// (2026-10-01), the Category widget — plus the brief's request
    /// flag. Cleared rather than left in the app group forever; a no-op once
    /// they are gone.
    static let retiredKeys = ["widget.lede", "widget.ledeAt", "widget.themes", "widget.themesAt",
                              "widget.dayLead", "widget.dayLeadAt",
                              "widget.asks", "widget.asksAt",
                              "widget.deadlines", "widget.deadlinesAt",
                              "widget.safe", "widget.safeAt",
                              "widget.requests", "widget.requestsAt",
                              "widget.people", "widget.peopleAt",
                              // The Category widget's shelves.
                              "widget.shelves", "widget.shelvesAt",
                              // The Watchlist widget, gone with Markets;
                              // it came back on `widget.watch`.
                              "widget.watchlist", "widget.watchlistAt",
                              // The wallet's line and week's flow, and the
                              // Feed's counts, replaced by Home's figures and
                              // Activity's rows.
                              "widget.wallet", "widget.walletAt", "widget.flow", "widget.flowAt",
                              "widget.feed", "widget.feedAt",
                              // Each app's newest, now your transactions.
                              "widget.feedRows", "widget.feedRowsAt",
                              // The Daily Brief quick action's and the brief
                              // control's flag, left by an older build.
                              "brief.request"]
    static let retiredImageFolder = "WidgetLeads"

    private static func sweepRetired(_ group: UserDefaults) {
        for key in retiredKeys where group.object(forKey: key) != nil {
            group.removeObject(forKey: key)
        }
        if let dir = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroup)?
            .appendingPathComponent(retiredImageFolder, isDirectory: true),
           FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// The Notes widget's shelf: your two newest notes.
    ///
    /// Notes reads its own fetch — the room's `source == "You"` — because a
    /// note from March is still the newest note, and the newest-600 slice of a
    /// busy corpus has long since dropped it.
    static func notes(context: ModelContext) -> WidgetShelf {
        var d = FetchDescriptor<Thing>(
            predicate: #Predicate { $0.source == "You" },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 400
        let notes = ((try? context.fetch(d)) ?? []).live
            .filter(Pinboard.inRoom)
            .sorted { $0.capturedAt > $1.capturedAt }
        return WidgetShelf(room: Pinboard.room, name: String(localized: "Notes"),
                           glyph: "note.text", rows: rows(notes, stamp: { $0.capturedAt }))
    }

    /// The Transactions tile, written and reloaded on a change. Home asks again
    /// when its money or Hide balances changes, not only on a foreground.
    static func transactions(context: ModelContext) {
        guard !kept, let group = UserDefaults(suiteName: SharedStore.appGroup) else { return }
        let read = today(context: context)
        for (row, face) in zip(read.feed.rows, read.faces) {
            // A letter is white on Home's dark disc whatever the phone's theme:
            // one picture is kept, and the tile may be read in either.
            drawMark(row.mark, HomeDayFaces(faces: [face])
                .background { if !face.pictured { Circle().fill(.black) } }
                .environment(\.colorScheme, .dark))
        }
        sweepMarks()
        if WidgetPayload.write(read.feed, key: WidgetFeedTile.key,
                               stampKey: WidgetFeedTile.stampKey, defaults: group) {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetFeedTile.kind)
        }
    }

    /// Today's transactions by the Transactions page's own rules: its rows,
    /// names and dollars. A warned row is left out, since its name and mark may
    /// be a copy, and so is a second leg of a move between your own accounts.
    /// Hide balances withholds the day whole, as Home drops its faces.
    static func today(context: ModelContext, now: Date = .now) -> (feed: WidgetFeed, faces: [HomeDayFace]) {
        let day = Calendar.current.startOfDay(for: now)
        guard !BalancePrivacy.shared.hidden else { return (.withheld(day: day), []) }
        let sources = RoomAccounts.roomSources(CategoryFold.walletRoom)
        var fetch = FetchDescriptor<Thing>(
            predicate: #Predicate { sources.contains($0.source) && $0.capturedAt >= day && $0.capturedAt <= now },
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        fetch.fetchLimit = FeedScreen.walletFeedFetchLimit
        let things = FeedScreen.walletMoves(FeedScreen.yourMoney((try? context.fetch(fetch)) ?? []))
        let second = Set(FeedScreen.walletOwnPairs(things).map(\.received))
        var faces: [String: HomeDayFace] = [:]
        var items: [WidgetFeed.Row] = []
        for (thing, entry) in zip(things, FeedScreen.walletActivityEntries(things)) {
            guard entry.received != nil, !second.contains(thing.id), !SubscriptionsSource.isBill(thing),
                  let face = FeedScreen.homeDayFace(thing) else { continue }
            // Whole dollars, as every figure on Home; the name gets the room.
            let dollars = entry.usd.flatMap { $0 < 0.005 ? nil : MoneyFormat.wholeUSD($0) }
            let amount = thing.transferAmount ?? ""
            guard let money = dollars ?? (amount.contains { ("1"..."9").contains($0) } ? amount : nil) else { continue }
            let into = entry.received == true && !entry.stayed
            let id = thing.id.uuidString
            faces[id] = face
            items.append(WidgetFeed.Row(id: id, mark: mark(face), name: String(face.name.prefix(60)),
                                        money: entry.stayed ? money : (into ? "+" : "\u{2212}") + money,
                                        into: into, at: thing.capturedAt))
        }
        let cut = WidgetFeedTile.rows(items)
        return (WidgetFeed(day: day, rows: cut.rows, more: cut.more), cut.rows.compactMap { faces[$0.id] })
    }

    /// A picture's name on disk: by who it is, and apart once a letter becomes
    /// a picture, so the new face is drawn at once.
    private static func mark(_ face: HomeDayFace) -> String {
        switch face.mark {
        case .token(let symbol): return WidgetFeedTile.tokenMark(symbol)
        case .person(let address, let initials):
            return WidgetFeedTile.whoPrefix + String(address.prefix(80)) + (initials.map { " " + $0 } ?? "")
        case .shop(let name), .place(let name), .app(let name):
            return WidgetFeedTile.whoPrefix + String(name.prefix(60)) + (face.pictured ? "" : " letter")
        }
    }

    /// Marks of who you paid, once nothing has redrawn them for a while: the
    /// folder never becomes a list of everyone you ever paid.
    private static func sweepMarks() {
        guard let dir = marksFolder,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let who = String(WidgetFeedTile.markFile(WidgetFeedTile.whoPrefix).dropLast(4))
        for file in files where file.lastPathComponent.hasPrefix(who) {
            let drawn = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let drawn, Date().timeIntervalSince(drawn) > 9 * 86_400 { try? FileManager.default.removeItem(at: file) }
        }
    }

    private static var marksFolder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroup)?
            .appendingPathComponent(WidgetFeedTile.marksFolder, isDirectory: true)
    }

    private static func rows(_ things: [Thing], stamp: (Thing) -> Date) -> [WidgetShelf.Row] {
        things.prefix(WidgetNotes.rowCap).map { thing in
            let words = SecretScan.redacted(thing.title).split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return WidgetShelf.Row(id: thing.id.uuidString,
                                   title: String((words.isEmpty ? thing.source : words).prefix(140)),
                                   source: thing.source, at: stamp(thing))
        }
    }

    /// One picture, once a week unless `always`: a group's marks change with
    /// what is in it.
    private static func drawMark(_ name: String, _ face: some View, always: Bool = false) {
        guard let dir = marksFolder else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(WidgetFeedTile.markFile(name))
        let made = (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate]) as? Date
        if !always, let made, Date().timeIntervalSince(made) < 7 * 86_400 { return }
        let renderer = ImageRenderer(content: face)
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { return }
        try? data.write(to: file, options: .atomic)
    }

    /// One of Home's cards for the Wallet tile, its colours and its mark
    /// handed over with it.
    static func card(_ name: String?, usd: Double, count: Int = 1, band: HomePlaceBand.Tint,
                     mark: String, face: some View) -> WidgetWalletHome.Card {
        drawMark(mark, face, always: mark == "linked" || mark == "rest")
        func hex(_ style: UIUserInterfaceStyle) -> String {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
            UIColor(style == .light ? band.onLight ?? band.fill : band.fill)
                .resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&r, green: &g, blue: &b, alpha: nil)
            return String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
        }
        // A word's ink is fixed on a colour and the theme's on the app's grey.
        let ink: Bool? = band.ink == DS.textPrimary ? nil : band.ink != .white
        return WidgetWalletHome.Card(name: name, usd: usd, count: count, mark: mark,
                                     dark: hex(.dark), light: hex(.light), darkInk: ink)
    }

    /// The demo's money stays off your Home Screen. `-widgetDemo YES` lets it
    /// through in a debug build, to look at the tiles full.
    private static var kept: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "widgetDemo") { return false }
        #endif
        return DemoMode.isActive
    }

    /// Home's balance for the Wallet tile, handed over by Home
    /// from the figures it draws (`FeedScreen.homeWidgetFigures`), so the tile
    /// and Home can never state two totals. Reloads only on a change.
    static func home(_ figures: WidgetWalletHome?) {
        // No wallet tile on the Mac.
        #if targetEnvironment(macCatalyst)
        return
        #else
        guard !kept, let figures,
              let group = UserDefaults(suiteName: SharedStore.appGroup) else { return }
        if WidgetPayload.write(figures, key: WidgetWallet.key,
                               stampKey: WidgetWallet.stampKey, defaults: group) {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetWallet.kind)
        }
        #endif
    }

    /// Your first four watched tokens and the day's move of each,
    /// read off what Home's Watchlist row reads. Called on every foreground
    /// and again when the prices land (`WatchlistPrices.refreshIfStale`).
    static func watchlist(_ group: UserDefaults? = UserDefaults(suiteName: SharedStore.appGroup)) {
        // No Watchlist tile on the Mac.
        #if targetEnvironment(macCatalyst)
        let mac = true
        #else
        let mac = false
        #endif
        guard !mac, !kept, let group else { return }
        // Prices live in memory: before this launch has read them, publishing
        // would blank every move the tile already holds.
        guard WatchlistPrices.shared.readAt != nil || Watchlist.shared.tokens.isEmpty else { return }
        let quotes = WatchlistPrices.shared.quotes
        let rows = Watchlist.shared.tokens.prefix(WidgetWatchlist.rowCap).map {
            WidgetWatch.Row(symbol: $0.symbol.uppercased(), dayPct: quotes[$0.id]?.change)
        }
        for row in rows { drawMark(WidgetFeedTile.tokenMark(row.symbol), AssetMark(name: row.symbol, size: DS.Mark.row)) }
        if WidgetPayload.write(WidgetWatch(rows: Array(rows)), key: WidgetWatchlist.key,
                               stampKey: WidgetWatchlist.stampKey, defaults: group) {
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetWatchlist.kind)
        }
    }

    #if DEBUG
    /// `-widgetProbe YES` — what the wallet widget would draw this launch, one
    /// NSLog per line, read back through the SAME reader the widget uses, so
    /// it tests the round trip rather than the gather.
    static func probe(context: ModelContext) {
        let group = UserDefaults(suiteName: SharedStore.appGroup)
        publishAll(context: context)

        if let home = WidgetWallet.published(defaults: group) {
            let age = Date.now.timeIntervalSince(home.asOf) / 3600
            NSLog("[Casberi] widgetWallet| total=%@ day=%@ public=%@ private=%@ hidden=%@ age=%.1fh",
                  home.total.map { String(format: "%.2f", $0) } ?? "withheld",
                  home.dayPct.map { String(format: "%+.2f%%", $0) } ?? "unknown",
                  home.publicUSD.map { String(format: "%.2f", $0) } ?? "none",
                  home.privateUSD.map { String(format: "%.2f", $0) } ?? "none",
                  home.hidden ? "YES" : "no", age)
        } else {
            NSLog("[Casberi] widgetWallet| none — Home has not drawn a balance on All")
        }
        if let watch = WidgetWatchlist.published(defaults: group) {
            NSLog("[Casberi] widgetWatchlist| rows=%d", watch.rows.count)
            for row in watch.rows {
                NSLog("[Casberi] widgetWatchlist| %@ %@", row.symbol,
                      row.dayPct.map { String(format: "%+.2f%%", $0) } ?? "unread")
            }
        } else {
            NSLog("[Casberi] widgetWatchlist| none")
        }

        if let shelf = WidgetNotes.published(defaults: group) {
            NSLog("[Casberi] widgetNotes| rows=%d newest=%@",
                  shelf.rows.count, shelf.rows.first?.title ?? "none")
        } else {
            NSLog("[Casberi] widgetNotes| none")
        }
        if let feed = WidgetFeedTile.published(defaults: group) {
            NSLog("[Casberi] widgetFeed| current=%@ rows=%d more=%d hidden=%@",
                  feed.isCurrent() ? "YES" : "no", feed.rows.count, feed.more, feed.hidden ? "YES" : "no")
            for row in feed.rows {
                NSLog("[Casberi] widgetFeed| %@ | %@ | mark=%@", row.name, row.money,
                      FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroup)
                        .map { FileManager.default.fileExists(atPath: $0.appendingPathComponent(WidgetFeedTile.marksFolder)
                            .appendingPathComponent(WidgetFeedTile.markFile(row.mark)).path) } == true ? "YES" : "no")
            }
        } else {
            NSLog("[Casberi] widgetFeed| none")
        }
    }
    #endif
}
