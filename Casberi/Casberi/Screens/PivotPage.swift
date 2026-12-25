import SwiftUI
import SwiftData

/// GENERATIVE SEARCH, v1: a page made from what you typed — a
/// person, an app, a category, a stretch of time or words — in a page's
/// shape: its name, the opening card, the tiles, the list in one bubble.
/// Composed by rules over what you keep, no model: the card names who or
/// what the page is about, its mark and name from the left, over facts that
/// are counted, never written; the list leads with the next dated thing,
/// else runs newest first; the tiles are the categories actually present.
/// Names among the results are chips that make their own page (a pivot);
/// the way back is the first chip.
struct PivotPage: View {
    let start: PivotQuery

    @Environment(\.modelContext) private var context
    @State private var trail: [PivotQuery] = []
    @State private var things: [Thing] = []
    @State private var composed = false
    @State private var tile = PivotTile(name: nil)
    @State private var shown = Self.firstRows
    @State private var opened: Thing?
    /// Inside its own stack a thing pushes.
    @Environment(\.dsInSheetStack) private var inSheetStack
    @State private var related: [Related] = []
    /// The person the page is about, found when it is composed, never in a
    /// body: the card wears their face.
    @State private var person: Contact?

    static let firstRows = 20
    static let moreRows = 30

    private var query: PivotQuery { trail.last ?? start }

    var body: some View {
        let rows = filtered
        let next = PivotCompose.next(in: rows)
        List {
            DSRoomTitleRow(title: query.title, pick: query.pick)
                .dsRoomTitleListRow(inSheet: true)
            Section { opening(rows, next: next) }
            if tiles.count > 1 {
                Section {
                    DSScopeTiles(sections: tiles, active: tile) { picked in
                        withAnimation(DS.Motion.standard) {
                            tile = picked
                            shown = Self.firstRows
                        }
                    }
                    .dsRoomTilesListRow()
                }
            }
            if !related.isEmpty || trail.count > 1 {
                Section { relatedRow }
            }
            if rows.isEmpty {
                if composed {
                    Section {
                        DSEmptyState(headline: Text("Nothing yet"),
                                     words: Text("Nothing you keep matches this."),
                                     scale: .list(rows: 3))
                            .frame(maxWidth: .infinity)
                            .pivotRowInsets()
                    }
                }
            } else {
                Section { list(Self.led(rows, by: next)) }
            }
        }
        .dsRoomList()
        .dsPageBackground()
        .task(id: query.id) { compose() }
        // Pushes inside the page's own stack.
        .dsOneSheet(item: $opened, pushes: { _ in inSheetStack }) { thing in
            ThingSheetView(thing: thing)
        }
    }

    // MARK: - The opening

    /// **THE PAGE OPENS ON WHO IT IS ABOUT.** The mark and the name on one
    /// line from the left, as a sheet about one thing leads, over the counted
    /// facts. It was a room's box holding the newest thing: a page about a
    /// person opened on one of their things, and the person was only the
    /// title. That thing now leads the list under the card.
    private func opening(_ rows: [Thing], next: Thing?) -> some View {
        DSOpening {
            HStack(spacing: DS.Space.s3) {
                mark
                    .accessibilityHidden(true)
                Text(verbatim: query.title)
                    .dsText(.heading24)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            if !rows.isEmpty {
                // Whole facts to a line, no loose dot (`DSFactLines`).
                DSFactLines(PivotCompose.facts(rows, next: next))
                    .foregroundStyle(DS.textSecondary)
            }
        }
        .walletOpeningRow()
    }

    /// The subject's own mark: a person's face, an app's icon, else the
    /// glyph a door to this page wears.
    @ViewBuilder
    private var mark: some View {
        switch query.subject {
        case .person:
            if let person {
                ContactFace(contact: person, size: DS.Face.shelf)
            } else {
                DSGlyphLead(glyph: query.doorGlyph, size: DS.Face.shelf)
            }
        case .app(let name):
            BridgeIcon(name: name, size: DS.Face.shelf, circular: true)
        case .category, .words, .span:
            DSGlyphLead(glyph: query.doorGlyph, size: DS.Face.shelf)
        }
    }

    // MARK: - The list

    /// The next dated thing still ahead leads the list, where the card's
    /// "Next" fact points; the rest run newest first.
    static func led(_ rows: [Thing], by next: Thing?) -> [Thing] {
        guard let next else { return rows }
        return [next] + rows.filter { $0.id != next.id }
    }

    /// **ONE BUBBLE.** A list that does not run by day stands in one bubble
    /// on the opening card's edge, the way to the rest its last row.
    private func list(_ rows: [Thing]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Keyed by value and read live (`ThingRowKeying`): a heal can
            // delete a row while this page holds it.
            ForEach(Array(rows.prefix(shown)).keyed) { item in
                if let thing = item.live { row(thing) }
            }
            if rows.count > shown {
                Button {
                    DSHaptic.tap()
                    withAnimation(DS.Motion.standard) { shown += Self.moreRows }
                } label: {
                    DSPushRowLabel(title: Text("More"), fact: Text("\(rows.count - shown) more"),
                                   tint: DS.textSecondary, opens: false) {
                        DSGlyphLead(glyph: "arrow.down", tint: DS.textSecondary)
                    }
                    .frame(minHeight: DSFeed.headHeight)
                }
                .buttonStyle(RowPress())
                .padding(.vertical, FeedScreen.rowAir)
            }
        }
        .pivotBubbleRow()
    }

    // MARK: - Tiles

    /// All, then each category the results hold.
    private var tiles: [PivotTile] {
        let present = Set(things.live.compactMap { PivotTile.category(of: $0) })
        let ordered = CategoryOrder.current.filter { present.contains($0) }
        return [PivotTile(name: nil)] + ordered.map { PivotTile(name: $0) }
    }

    private var filtered: [Thing] {
        let live = things.live
        guard let name = tile.name else { return live }
        return live.filter { PivotTile.category(of: $0) == name }
    }

    // MARK: - Rows

    private func row(_ thing: Thing) -> some View {
        let when: Date = thing.dueAt ?? thing.capturedAt
        let app: String = BridgeCatalog.seatName(forSource: thing.source)
        let line = Text(verbatim: app + " · " + when.formatted(.dateTime.month(.abbreviated).day()))
        let source = thing.source
        return Button { opened = thing } label: {
            DSFeedRow(name: thing.title, line: line) {
                BridgeIcon(name: source, size: DS.Mark.row)
            } trailing: { EmptyView() }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        // The air every list row has, inside the bubble.
        .padding(.vertical, FeedScreen.rowAir)
    }

    // MARK: - Pivots

    /// A name among the results that has a page of its own.
    struct Related: Identifiable, Hashable {
        let query: PivotQuery
        let label: String
        let glyph: String?
        var id: String { query.id }
    }

    private var relatedRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Space.s2) {
                if trail.count > 1 {
                    let back = trail[trail.count - 2]
                    chip(String(localized: "Back to \(back.title)"), glyph: "chevron.left") {
                        trail.removeLast()
                    }
                }
                ForEach(related) { r in
                    chip(r.label, glyph: r.glyph) {
                        if trail.isEmpty { trail = [start] }
                        trail.append(r.query)
                    }
                }
            }
            .padding(.horizontal, DSRoomChassis.inset)
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: DS.Space.s4, trailing: 0))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func chip(_ text: String, glyph: String?, act: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) {
                act()
                tile = PivotTile(name: nil)
                shown = Self.firstRows
            }
        } label: {
            Chip(text: text, glyph: glyph)
        }
        .buttonStyle(PressSpring())
    }

    // MARK: - Composing

    private func compose() {
        let q = query
        things = PivotCompose.things(for: q, context: context)
        if case .person(let id, _) = q.subject {
            person = ContactIndexSources.contacts.first { $0.id == id }
        } else {
            person = nil
        }
        related = PivotCompose.related(things.live, excluding: q)
        composed = true
    }
}

/// A category as a tile on a composed page; nil is All.
struct PivotTile: DSTileScope {
    let name: String?
    var id: String { name ?? "all" }
    var label: String { name ?? String(localized: "All") }
    var summary: String { name ?? String(localized: "Everything found") }
    var glyph: String { CategoryFold.glyph(for: name ?? "All") }

    /// The tile a thing stands under: its category, Reading's under Media.
    static func category(of thing: Thing) -> String? {
        guard let c = BridgeCatalog.category(forSource: thing.source) else { return nil }
        return c == RoomAccounts.readingRoom ? RoomAccounts.mediaRoom : c
    }
}

/// What a page is made of, read from the store on the main actor.
@MainActor
enum PivotCompose {
    /// The newest things read for the matches no predicate can make (a
    /// sender's domain, a category, a handle): light columns, bounded.
    static let window = 2_000
    static let cap = 400

    /// The counted facts under the box: how many and from
    /// how many apps, the newest, the next, and money moved — arithmetic, so
    /// nothing in it can be wrong in a way a sentence could.
    static func facts(_ rows: [Thing], next: Thing?) -> String {
        var parts: [String] = []
        let apps = Set(rows.map(\.source)).count
        parts.append(apps > 1 ? String(localized: "\(rows.count) things from \(apps) apps")
                              : String(localized: "\(rows.count) things"))
        if let newest = rows.first {
            parts.append(String(localized: "Newest \(PivotWords.relative(newest.capturedAt))"))
        }
        if let next, let due = next.dueAt {
            parts.append(String(localized: "Next \(PivotWords.relative(due))"))
        }
        let moved = rows.compactMap(\.transferUSD).reduce(0) { $0 + abs($1) }
        if moved >= 1 {
            parts.append(BalancePrivacy.shared.value(WalletValue.money(moved)) + " " + String(localized: "moved"))
        }
        return parts.joined(separator: " · ")
    }

    /// The next dated thing still ahead, which the box leads with.
    static func next(in rows: [Thing], now: Date = .now) -> Thing? {
        rows.filter { ($0.dueAt ?? .distantPast) >= now }
            .min { ($0.dueAt ?? now) < ($1.dueAt ?? now) }
    }

    static func things(for q: PivotQuery, context: ModelContext) -> [Thing] {
        var found: [UUID: Thing] = [:]
        func add(_ list: [Thing]) { for t in list where t.isLive { found[t.id] = t } }
        lazy var recent: [Thing] = {
            var d = FetchDescriptor<Thing>(sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
            d.fetchLimit = window
            // Every column the matches and the facts read, so none faults a
            // row in one at a time on the main actor.
            d.propertiesToFetch = FeedScreen.lightColumns
                + [\Thing.authorEmail, \Thing.authorHandle, \Thing.transferUSD, \Thing.dueAt,
                   \Thing.sourceRef, \Thing.walletAddress, \Thing.counterpartyAddress]
            return (try? context.fetch(d)) ?? []
        }()
        // A span narrows the fetch itself, so a busy app's month is not lost
        // behind its newest rows.
        let start = q.span?.start ?? .distantPast, end = q.span?.end ?? .distantFuture
        switch q.subject {
        case .person(let id, let name):
            if let contact = ContactIndexSources.contacts.first(where: { $0.id == id }) {
                let ids = ContactSheet.things(for: contact, context: context, limit: cap).map(\.id)
                if !ids.isEmpty {
                    var d = FetchDescriptor<Thing>(predicate: #Predicate { ids.contains($0.id) })
                    d.fetchLimit = cap
                    add((try? context.fetch(d)) ?? [])
                }
            }
            // Named as a sender or in a title too — "Uma Patel <uma@…>",
            // "Design review with Uma" — on word boundaries, so "Uma" never
            // finds "Pumas".
            let folded = name.lowercased()
            if folded.count >= 3 {
                add(recent.filter { thing in
                    PivotWords.wordRange(of: folded, in: thing.title.lowercased()) != nil
                        || PivotWords.wordRange(of: folded, in: (thing.authorHandle ?? "").lowercased()) != nil
                })
            }
        case .app(let name):
            var d = FetchDescriptor<Thing>(predicate: #Predicate {
                $0.source == name && $0.capturedAt >= start && $0.capturedAt < end
            }, sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
            d.fetchLimit = cap
            add((try? context.fetch(d)) ?? [])
            // Its seat under another source name, its mail, its charges — by
            // whole words, and never for a name too short to be one ("X").
            let word = name.lowercased().replacingOccurrences(of: " ", with: "")
            let spoken = name.lowercased()
            add(recent.filter { thing in
                BridgeCatalog.seatName(forSource: thing.source) == name
                    || (word.count >= 3 && PivotWords.wordRange(of: word, in: (thing.authorEmail ?? "").lowercased()) != nil)
                    || (spoken.count >= 3 && PivotWords.wordRange(of: spoken, in: thing.title.lowercased()) != nil)
            })
        case .category(let name):
            add(recent.filter { PivotTile.category(of: $0) == name })
        case .words(let words):
            var d = FetchDescriptor<Thing>(predicate: #Predicate {
                $0.title.localizedStandardContains(words) && $0.capturedAt >= start && $0.capturedAt < end
            }, sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
            d.fetchLimit = cap
            add((try? context.fetch(d)) ?? [])
            let folded = words.lowercased()
            add(recent.filter { thing in
                PivotWords.wordRange(of: folded, in: (thing.authorHandle ?? "").lowercased()) != nil
                    || PivotWords.wordRange(of: folded, in: (thing.authorEmail ?? "").lowercased()) != nil
            })
        case .span:
            guard let span = q.span else { break }
            let start = span.start, end = span.end
            var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.capturedAt >= start && $0.capturedAt < end },
                                           sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
            d.fetchLimit = cap
            add((try? context.fetch(d)) ?? [])
            add(recent.filter { thing in thing.dueAt.map { span.contains($0) } ?? false })
        }
        // Words typed after a token narrow the page to the things that say
        // them, in the title or the body.
        let narrow = q.narrow?.trimmingCharacters(in: .whitespaces) ?? ""
        func says(_ t: Thing) -> Bool {
            narrow.isEmpty || [t.title, t.postText ?? "", t.summary ?? "", t.authorHandle ?? ""]
                .contains { $0.localizedStandardContains(narrow) }
        }
        return found.values
            .filter { $0.isLive && PivotWords.inSpan(q.span, captured: $0.capturedAt, due: $0.dueAt) && says($0) }
            .sorted { $0.capturedAt > $1.capturedAt }
            .prefix(cap)
            .map { $0 }
    }

    /// The people and apps among the results that have a page of their own,
    /// the most frequent first, the page's own subject left out.
    static func related(_ things: [Thing], excluding q: PivotQuery) -> [Related] {
        var apps: [String: Int] = [:]
        for t in things { apps[BridgeCatalog.seatName(forSource: t.source), default: 0] += 1 }
        var people: [String: (Contact, Int)] = [:]
        let byKey = Dictionary(ContactIndexSources.contacts
            .filter { !$0.isUnnamed && !ContactIndexSources.isYours($0) }
            .flatMap { c in c.identities.map { ($0.key, c) } },
                               uniquingKeysWith: { a, _ in a })
        for t in things {
            let keys = ContactIndex.keys(source: t.source, kind: t.kind.rawValue, sourceRef: t.sourceRef,
                                         authorHandle: t.authorHandle, walletAddress: t.walletAddress,
                                         counterpartyAddress: t.counterpartyAddress,
                                         authorEmail: t.authorEmail, isNotification: false)
            if let c = keys.lazy.compactMap({ byKey[$0] }).first {
                people[c.id] = (c, (people[c.id]?.1 ?? 0) + 1)
            }
        }
        var out: [Related] = []
        for (c, _) in people.values.sorted(by: { $0.1 > $1.1 }).prefix(4) {
            let r = PivotQuery(subject: .person(id: c.id, name: c.name), span: q.span, spanLabel: q.spanLabel)
            if r.id != q.id { out.append(Related(query: r, label: c.name, glyph: "person")) }
        }
        for (app, _) in apps.sorted(by: { $0.value > $1.value }).prefix(4) {
            let r = PivotQuery(subject: .app(app), span: q.span, spanLabel: q.spanLabel)
            if r.id != q.id { out.append(Related(query: r, label: app, glyph: nil)) }
        }
        return out
    }

    typealias Related = PivotPage.Related

    /// What the words could make a page of, best first:
    /// a person, an app you have, a category, then the words themselves —
    /// each narrowed by a time phrase when one was said.
    static func resolve(_ words: String, apps: [String], categories: [String]) -> [PivotQuery] {
        let time = PivotWords.timeSpan(in: words)
        let rest = (time?.rest ?? words).trimmingCharacters(in: .whitespaces)
        func q(_ s: PivotQuery.Subject) -> PivotQuery {
            PivotQuery(subject: s, span: time?.span, spanLabel: time?.label)
        }
        var out: [PivotQuery] = []
        // A name that is also a month ("April", "June") is still a person or
        // an app: offered first, with no span.
        if time != nil {
            let whole = words.trimmingCharacters(in: .whitespaces)
            for c in ContactIndexSources.contacts
                where !c.isUnnamed && !ContactIndexSources.isYours(c)
                    && (TraySearch.match(c.name, whole, anyWord: true).map { $0 <= .prefix } ?? false) {
                out.append(PivotQuery(subject: .person(id: c.id, name: c.name)))
                if out.count == 2 { break }
            }
            for app in apps where TraySearch.match(app, whole) == .exact {
                out.append(PivotQuery(subject: .app(app)))
            }
        }
        if rest.isEmpty { return Array((out + (time == nil ? [] : [q(.span)])).prefix(4)) }
        if let cat = categories.first(where: { $0.caseInsensitiveCompare(rest) == .orderedSame }) {
            out.append(q(.category(cat)))
        }
        let people = ContactIndexSources.contacts
            .filter { !$0.isUnnamed && !ContactIndexSources.isYours($0) }
            .compactMap { c -> (Contact, TraySearch.Match)? in
                guard let m = TraySearch.match(c.name, rest, anyWord: true), m <= .word else { return nil }
                return (c, m)
            }
            .sorted { $0.1 < $1.1 }
        for (c, _) in people.prefix(2) { out.append(q(.person(id: c.id, name: c.name))) }
        let named = apps.compactMap { app -> (String, TraySearch.Match)? in
            guard let m = TraySearch.match(app, rest), m <= .prefix else { return nil }
            return (app, m)
        }.sorted { $0.1 < $1.1 }
        for (app, _) in named.prefix(2) { out.append(q(.app(app))) }
        if rest.count >= 3 { out.append(q(.words(rest))) }
        return Array(out.prefix(4))
    }
}

extension PivotQuery {
    /// The tray's offer for this page, its span after a dot.
    var offer: String {
        guard let spanLabel, subject != .span else { return offerTitle }
        return offerTitle + " · " + spanLabel
    }

    /// The offer's own words, the span left to the row's line.
    var offerTitle: String {
        switch subject {
        case .person(_, let name): String(localized: "Everything with \(name)")
        case .app(let name): String(localized: "Everything from \(name)")
        case .category(let name): String(localized: "Everything in \(name)")
        case .words(let w): String(localized: "Everything that says “\(w)”")
        case .span: String(localized: "Everything from \(spanLabel ?? "")")
        }
    }
}

private extension View {
    func pivotRowInsets() -> some View {
        listRowInsets(.init(top: DS.Space.s2, leading: DSRoomChassis.rowInset,
                            bottom: DS.Space.s2, trailing: DSRoomChassis.rowInset))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// The list's one bubble as a row of the List: the opening card's grey
    /// and shape, on its edge, the rows inside in the page's column.
    func pivotBubbleRow() -> some View {
        padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeLensStack.front, in: HomeLensStack.shape)
            // A card in the money card's grey has its lit edge.
            .cardEdge(HomeLensStack.shape)
            .dsOpeningEdge()
            .padding(.top, DS.Space.s2)
            .walletStackRow()
    }
}

/// THE NAMES ON A THING ARE PAGES: its person, then its app.
/// The thing sheet's From card reads the person; nothing comes
/// back for a note of yours or a thing whose person the app does not know.
enum ThingPivotDoors {
    @MainActor
    static func queries(for thing: Thing) -> [PivotQuery] {
        guard thing.isLive, thing.source != NoteSheetSource.keptSource else { return [] }
        var out: [PivotQuery] = []
        let keys = ContactIndex.keys(source: thing.source, kind: thing.kind.rawValue, sourceRef: thing.sourceRef,
                                     authorHandle: thing.authorHandle, walletAddress: thing.walletAddress,
                                     counterpartyAddress: thing.counterpartyAddress,
                                     authorEmail: thing.authorEmail, isNotification: false)
        if !keys.isEmpty {
            let wanted = Set(keys)
            if let c = ContactIndexSources.contacts.first(where: { c in
                !c.isUnnamed && !ContactIndexSources.isYours(c) && c.identities.contains { wanted.contains($0.key) }
            }) {
                out.append(PivotQuery(subject: .person(id: c.id, name: c.name)))
            }
        }
        let app = BridgeCatalog.seatName(forSource: thing.source)
        if !app.isEmpty { out.append(PivotQuery(subject: .app(app))) }
        return out
    }
}

extension PivotQuery {
    /// The glyph a door to this page wears.
    var doorGlyph: String {
        switch subject {
        case .person: "person"
        case .app: "square.grid.2x2"
        case .category(let name): CategoryFold.glyph(for: name)
        case .words, .span: "text.magnifyingglass"
        }
    }
}
