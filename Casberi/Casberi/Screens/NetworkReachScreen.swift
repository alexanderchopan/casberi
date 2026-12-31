import SwiftUI

/// **Who sees what** (redrawn 2026-12-09). The registry
/// says what the app MAY reach and why; the ledger says what it DID this
/// week. The page groups every service by what it sees (`ReachExposure`),
/// read off the registry so it cannot drift: the hosts that refuse Tor lead,
/// open; what sees your IP, what goes through Tor and your apps follow,
/// folded to their name and count. One line a row: the name, and what it
/// learns in grey. A tap opens the service: what it does, its route, its
/// hosts and its week. An app's row is a door to its seat.
///
/// **The screen's ceiling is stated, not implied.** The ledger records where
/// it can see (`NetworkLedger`'s own doc): pictures loading into rows and the
/// two live wallet-app connections are not in it, and a host you named
/// yourself (a feed, a store, a saved site) is filed under the app that asked
/// for it. A receipts page that looks complete while missing whole classes of
/// request is worse than none.
struct NetworkReachScreen: View {
    /// Raised over the Add thread from About: pulled down, it is back there,
    /// so nothing here pushes or goes back on the page underneath.
    var overThread = false
    @Environment(BridgeStore.self) private var store
    @Environment(HomeRoute.self) private var route
    @State private var entries: [NetworkLedger.Entry] = []
    @State private var confirmForget = false
    /// The sections a person opened. The exceptions start open; the rest
    /// fold to a name and a count, so the page reads at a glance.
    @State private var open: Set<ReachExposure.Group> = [.direct]
    @State private var opened: Opened?

    private var connectedNames: Set<String> {
        Set(store.bridges.filter { $0.status == .connected }.map(\.name))
    }

    // MARK: - The ledger, resolved

    /// One observed host, paired with the service the registry says it
    /// belongs to (`NetworkLedger.Entry.resolvedService`, the ONE rule shared
    /// with the Settings door).
    private struct Receipt: Identifiable {
        let entry: NetworkLedger.Entry
        let service: String?
        var id: String { entry.host }
    }

    private var receipts: [Receipt] {
        entries.map { Receipt(entry: $0, service: $0.resolvedService) }
    }

    /// A host the registry never declared: the finding. Always empty, until
    /// the day it isn't.
    private var undeclared: [Receipt] { receipts.filter { $0.service == nil } }

    private var total: Int { entries.reduce(0) { $0 + $1.count } }

    // MARK: - The registry, with its week folded in

    fileprivate struct ServiceRow: Identifiable {
        let endpoint: NetworkReach.Endpoint
        let requests: Int
        let last: Date?
        var throughTor = 0
        /// An app's row folds its endpoints under the app's name.
        var name: String? = nil
        var title: String { name ?? endpoint.service }
        var id: String { title }
    }

    private var rows: [ServiceRow] {
        var requests: [String: Int] = [:]
        var tor: [String: Int] = [:]
        var last: [String: Date] = [:]
        for receipt in receipts {
            guard let service = receipt.service else { continue }
            requests[service, default: 0] += receipt.entry.count
            tor[service, default: 0] += receipt.entry.throughTor ?? 0
            last[service] = max(last[service] ?? .distantPast, receipt.entry.last)
        }
        return NetworkReach.endpoints.map {
            ServiceRow(endpoint: $0, requests: requests[$0.service] ?? 0, last: last[$0.service],
                       throughTor: tor[$0.service] ?? 0)
        }
    }

    /// A group's services, busiest first. Your apps lists only what is
    /// connected or reached this week: an app you never connected sees
    /// nothing.
    private func members(_ group: ReachExposure.Group) -> [ServiceRow] {
        let live = Set(NetworkReach.reachingNow(connected: connectedNames).map(\.service))
        let mine = rows
            .filter { ReachExposure.group($0.endpoint) == group }
            .filter { group != .apps || $0.requests > 0 || live.contains($0.endpoint.service) }
        guard group == .apps else { return mine.sorted { $0.requests > $1.requests } }
        // One row an app: its endpoints (Telegram and its messages) fold
        // under the app's name, their requests summed.
        var order: [String] = []
        var folded: [String: ServiceRow] = [:]
        for row in mine {
            let app = row.endpoint.bridge ?? row.endpoint.service
            if var held = folded[app] {
                held = ServiceRow(endpoint: held.endpoint, requests: held.requests + row.requests,
                                  last: [held.last, row.last].compactMap { $0 }.max(), name: app)
                folded[app] = held
            } else {
                order.append(app)
                folded[app] = ServiceRow(endpoint: row.endpoint, requests: row.requests, last: row.last, name: app)
            }
        }
        return order.compactMap { folded[$0] }.sorted { $0.requests > $1.requests }
    }

    private func requests(to direct: ReachExposure.Direct) -> Int {
        entries.filter { direct.hosts.contains($0.host) }.reduce(0) { $0 + $1.count }
    }

    private static let destinations: [String: BridgeRouter.Destination] =
        Dictionary(NetworkReach.endpoints.compactMap { e in
            owner(of: e).flatMap(BridgeRouter.destination(forOffer:)).map { (e.service, $0) }
        }, uniquingKeysWith: { a, _ in a })

    private static func owner(of endpoint: NetworkReach.Endpoint) -> String? {
        if BridgeCatalog.offers.contains(where: { $0.name == endpoint.service }) { return endpoint.service }
        return NetworkReach.bridge(forService: endpoint.service)
    }

    /// What a tap opened.
    fileprivate enum Opened: Identifiable {
        case service(ServiceRow)
        case direct(ReachExposure.Direct, requests: Int)
        var id: String {
            switch self {
            case .service(let row): "service:\(row.id)"
            case .direct(let direct, _): "direct:\(direct.id)"
            }
        }
    }

    // MARK: - Body

    var body: some View {
        List {
            Section {
                // A pushed PAGE's title, at a page's top inset (design pass
                // D43): it was set as a sheet's, under a reserved bar.
                // Its path says where back goes, as every pushed page's does.
                Group {
                    if !overThread, route.sheet == nil, SettingsHome.bandSearches {
                        DSRoomTitleRow(title: String(localized: "Data"), pick: String(localized: "Who sees what"),
                                       onTitle: { route.goBack() })
                    } else {
                        DSRoomTitleRow(title: String(localized: "Who sees what"))
                    }
                }
                .dsRoomTitleListRow()
                // The page's answer in its opening, as every page's.
                DSOpening(spacing: DS.Space.s1) {
                    DSTypedHead(caption: String(localized: "Can see your IP"), figure: seeing.formatted())
                    Text(lede)
                        .dsText(.label15).foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .dsOpeningEdge()
                .padding(.top, DS.Space.s4)
                .reachRow()
            }

            // The finding first: a host with no service has no group to hide in.
            if !undeclared.isEmpty {
                plate(String(localized: "Not on the list"), count: undeclared.count, group: nil) {
                    ForEach(undeclared) { hostRow($0).reachRow() }
                }
            }

            let direct = ReachExposure.direct()
            if !direct.isEmpty {
                plate(TorRoute.available ? String(localized: "Refuse Tor")
                                         : String(localized: "Refuse Tor on iPhone"),
                      count: direct.count, group: .direct) {
                    if open.contains(.direct) {
                        ForEach(direct) { item in
                            let count = requests(to: item)
                            row(lead: ReachExposure.brand(item.name), glyph: "network",
                                name: item.name,
                                // Design pass D46: the section already says
                                // "Refuse Tor"; a row names only its exception.
                                learns: item.always ? nil
                                                    : String(localized: "When Tor is refused"),
                                ink: DS.attentionInk) {
                                opened = .direct(item, requests: count)
                            }
                        }
                    }
                }
            }

            ForEach([ReachExposure.Group.ip, .tor, .apps], id: \.self) { group in
                let items = members(group)
                if !items.isEmpty {
                    plate(title(group), count: items.count, group: group) {
                        if open.contains(group) {
                            ForEach(items) { item in serviceRow(item, group: group) }
                        }
                    }
                }
            }

            Section {
                if total > 0 {
                    HStack {
                        Text("Requests this week").dsText(.body20).foregroundStyle(DS.textPrimary)
                        Spacer(minLength: DS.Space.s2)
                        Text(verbatim: total.formatted())
                            .dsText(.body20).monospacedDigit().foregroundStyle(DS.textSecondary)
                    }
                    .padding(.top, DS.Space.s6)
                    .reachRow()
                    DSFootnote(prose: ceiling, scale: .page).reachRow()
                    Button(role: .destructive) {
                        DSHaptic.tap()
                        confirmForget = true
                    } label: {
                        Text("Forget these receipts")
                            .dsText(.body20).foregroundStyle(DS.destructiveInk)
                            .frame(minWidth: DS.Hit.min, minHeight: DS.Hit.min, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .reachRow()
                }
            }
        }
        .listStyle(.plain)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .dsAdaptiveContentWidth()
        .dsPageBackground()
        .dsSoftScrollEdges()
        // The name is in the content and the way back is the dock's seat, so
        // nothing stands at the top edge, as Settings' page: the
        // inline bar this kept on the phone pushed the title ~50pt down.
        .navigationTitle(Text("Who sees what"))
        .toolbar(.hidden, for: .navigationBar)
        // The ledger is read on appear, never in a body.
        .onAppear {
            entries = NetworkLedger.shared.snapshot()
            #if DEBUG
            // `-reachOpen all|<group>` — open folded sections headlessly.
            if let raw = UserDefaults.standard.string(forKey: "reachOpen") {
                open = raw == "all" ? Set(ReachExposure.Group.allCases)
                                    : open.union(ReachExposure.Group.allCases.filter { "\($0)" == raw })
                NSLog("reachOpen| %@ direct=%d ip=%d tor=%d apps=%d", raw, ReachExposure.direct().count,
                      members(.ip).count, members(.tor).count, members(.apps).count)
            }
            #endif
        }
        .sheet(item: $opened) { item in
            ReachDetail(opened: item).dsReadSheet().padSheet()
        }
        .confirmationDialog("Forget these receipts?",
                            isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget", role: .destructive) {
                NetworkLedger.shared.forget()
                entries = []
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Forgetting them changes nothing about what's reached.")
        }
    }

    /// Never "your reads go through Tor": some hosts refuse it, and the Mac
    /// has no Tor yet.
    /// What can see where you are: the sections under it that do, summed, so
    /// the figure is theirs added up.
    private var seeing: Int {
        members(.ip).count + ReachExposure.direct().count
            + (TorRoute.available ? 0 : members(.tor).count)
    }

    private var lede: String {
        TorRoute.available
            ? String(localized: "Casberi has no server. Most wallet reads go through Tor.")
            : String(localized: "Casberi has no server. Tor isn't on this Mac yet.")
    }

    private func title(_ group: ReachExposure.Group) -> String {
        switch group {
        case .direct: String(localized: "Refuse Tor")
        case .ip: String(localized: "See your IP")
        case .tor: TorRoute.available ? String(localized: "Through Tor") : String(localized: "Through Tor on iPhone")
        case .apps: String(localized: "Your apps")
        }
    }

    private var ceiling: String {
        String(localized: "Hosts you named are filed under their app. Not recorded: scrolled pictures and live wallet connections.")
    }

    // MARK: - Rows

    /// A section's name, its count and the fold. The name is the button: a
    /// group you cannot open draws no chevron.
    @ViewBuilder
    private func sectionName(_ name: String, count: Int, group: ReachExposure.Group?) -> some View {
        let label = HStack(spacing: DS.Space.s2) {
            Text(verbatim: name).dsText(.heading24).foregroundStyle(DS.textPrimary)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: count.formatted())
                .dsText(.body20).monospacedDigit().foregroundStyle(DS.textSecondary)
            if let group {
                Image(systemName: "chevron.down")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .rotationEffect(.degrees(open.contains(group) ? 0 : -90))
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, DS.Space.s4)
        .padding(.bottom, DS.Space.s2)
        .padding(.horizontal, DSRoomChassis.rowInset)
        .contentShape(Rectangle())
        if let group {
            Button {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) {
                    if open.contains(group) { open.remove(group) } else { open.insert(group) }
                }
            } label: { label }
            .buttonStyle(RowPress())
            .accessibilityValue(open.contains(group) ? Text("Open") : Text("Folded"))
        } else {
            label
        }
    }

    /// **A SECTION IS A PLATE, AS RISKS' ARE (owner, 2026-12-24).** The page
    /// opened on the wallet's card and then listed bare folding sections;
    /// its name stands over the bubble and its rows on the bubble's fill
    /// (`SectionPanelGroup`). A folded section is its name alone.
    @ViewBuilder
    private func plate<Rows: View>(_ name: String, count: Int, group: ReachExposure.Group?,
                                   @ViewBuilder rows: () -> Rows) -> some View {
        SectionPanelGroup(anchor: name) {
            sectionName(name, count: count, group: group)
        } rows: {
            Section { rows() }
        }
        .environment(\.feedSectionPanelFilled, group.map(open.contains) ?? true)
    }

    @ViewBuilder
    private func serviceRow(_ item: ServiceRow, group: ReachExposure.Group) -> some View {
        if group == .apps {
            let count = item.requests > 0 ? item.requests.formatted() : nil
            let door = Self.destinations[item.endpoint.service]
            row(lead: item.title, glyph: "app", name: item.title,
                learns: count, ink: DS.textSecondary) {
                if let door, !overThread { route.pushBridge(door) } else { opened = .service(item) }
            }
        } else {
            row(lead: ReachExposure.brand(item.endpoint.service), glyph: glyph(item.endpoint),
                name: item.endpoint.service,
                learns: ReachExposure.learns(service: item.endpoint.service),
                ink: DS.textSecondary) {
                opened = .service(item)
            }
        }
    }

    private func glyph(_ endpoint: NetworkReach.Endpoint) -> String {
        switch endpoint.reach {
        case .always: endpoint.service == "Maps" ? "map" : "link"
        case .whenConnected: endpoint.throughTor ? "network" : "globe"
        }
    }

    /// One line: a mark, the name, what it learns at the trailing edge.
    private func row(lead: String, glyph: String, name: String, learns: String?, ink: Color, action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.tap()
            action()
        } label: {
            HStack(spacing: DS.Space.s3) {
                ReachMark(brand: lead, glyph: glyph)
                let title = Text(verbatim: name)
                    .dsText(.body20).foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                let fact = learns.map {
                    Text(verbatim: $0).dsText(.label15).monospacedDigit().foregroundStyle(ink)
                }
                // The fact beside the name where both fit whole, else under it.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: DS.Space.s2) {
                        title
                        Spacer(minLength: DS.Space.s2)
                        fact?.lineLimit(1)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        title
                        fact?.fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(minHeight: DSFeed.headHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .reachRow()
    }

    private func hostRow(_ receipt: Receipt) -> some View {
        HStack(spacing: DS.Space.s3) {
            Image(systemName: "questionmark.circle")
                .dsGlyph(.subhead)
                .foregroundStyle(DS.attention)
                .frame(width: DS.Mark.list, height: DS.Mark.list)
            Text(receipt.entry.host)
                .dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: receipt.entry.count.formatted())
                .dsText(.label15).monospacedDigit().foregroundStyle(DS.attentionInk)
        }
        .frame(minHeight: DSFeed.headHeight)
    }
}

/// A row's mark: the brand's own art when the app carries it, else a bare
/// glyph. Never a plate behind a letter.
private struct ReachMark: View {
    let brand: String
    let glyph: String

    var body: some View {
        if BridgeIconArt.image(BridgeIconArt.assetName(for: brand)) != nil {
            BridgeIcon(name: brand, size: DS.Face.list, circular: true)
        } else {
            // No brand: the glyph on the row's lead disc, the size of the
            // brand discs beside it, never a bare globe (design pass D45).
            DSGlyphLead(glyph: glyph, tint: DS.textSecondary, size: DS.Face.list)
                .frame(width: DS.Mark.list, height: DS.Mark.list)
                .accessibilityHidden(true)
        }
    }
}

/// One service, opened: what it learns, what it does, its route, its hosts
/// and its week, as lines.
private struct ReachDetail: View {
    let opened: NetworkReachScreen.Opened

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s6) {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    HStack(spacing: DS.Space.s3) {
                        ReachMark(brand: brand, glyph: "network")
                            .scaleEffect(DS.Face.shelf / DS.Mark.list, anchor: .topLeading)
                            .frame(width: DS.Face.shelf, height: DS.Face.shelf, alignment: .topLeading)
                            .accessibilityHidden(true)
                        Text(verbatim: name).dsText(.heading24).foregroundStyle(DS.textPrimary)
                            .lineLimit(2).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    }
                    if let status {
                        Text(verbatim: status.words)
                            .dsText(.body20).foregroundStyle(status.attention ? DS.attentionInk : DS.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                ForEach(lines, id: \.label) { line in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: line.label).dsText(.label15).foregroundStyle(DS.textSecondary)
                        Text(verbatim: line.value)
                            .dsText(line.long ? .subhead15 : .body20)
                            .foregroundStyle(line.long ? DS.textSecondary : DS.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(.horizontal, DSRoomChassis.rowInset)
            .padding(.top, DS.Space.s6)
            .padding(.bottom, DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .dsPageBackground()
    }

    private var name: String {
        switch opened {
        case .service(let row): row.endpoint.service
        case .direct(let direct, _): direct.name
        }
    }

    private var brand: String { ReachExposure.brand(name) }

    private var status: (words: String, attention: Bool)? {
        switch opened {
        case .direct(let direct, _):
            let learns = ReachExposure.learns(direct: direct.name)
            return (learns.map { String(localized: "Sees your IP · \($0)") } ?? String(localized: "Sees your IP"), true)
        case .service(let row):
            return ReachExposure.learns(service: row.endpoint.service).map { ($0, false) }
        }
    }

    private struct Line { let label: String; let value: String; var long = false }

    private var lines: [Line] {
        switch opened {
        case .direct(let direct, let requests):
            var out = [Line(label: String(localized: "Why not Tor"),
                            value: direct.always ? String(localized: "It refuses every Tor exit, so it's read directly")
                                                 : String(localized: "Tor first; direct only if every circuit refuses, and the move says so"))]
            out.append(Line(label: String(localized: "Asked by"), value: direct.services.formatted(.list(type: .and))))
            out.append(Line(label: String(localized: "Hosts"), value: direct.hosts.joined(separator: "\n")))
            out.append(Line(label: String(localized: "This week"), value: Self.week(requests, nil)))
            return out
        case .service(let row):
            // The route and the week lead; the full account of what it
            // does closes, small, for whoever wants it.
            return [Line(label: String(localized: "Route"), value: route(row)),
                    Line(label: String(localized: "This week"), value: Self.week(row.requests, row.last)),
                    Line(label: String(localized: "Hosts"), value: row.endpoint.hosts.joined(separator: "\n")),
                    Line(label: String(localized: "Does"), value: row.endpoint.purpose, long: true)]
        }
    }

    /// What went through Tor, read off the receipts.
    private func route(_ row: NetworkReachScreen.ServiceRow) -> String {
        guard row.endpoint.throughTor else { return String(localized: "Directly. It sees your IP") }
        if !TorRoute.available { return String(localized: "Directly on this Mac. Tor isn't here yet") }
        var line: String
        if row.requests == 0 { line = String(localized: "Through Tor") }
        else if row.throughTor == row.requests { line = String(localized: "All through Tor") }
        else { line = String(localized: "\(row.throughTor) of \(row.requests) through Tor") }
        let direct = row.endpoint.refusesTor
        if !direct.isEmpty {
            line += ". " + String(localized: "\(direct.formatted(.list(type: .and))) read directly")
        }
        return line
    }

    private static func week(_ count: Int, _ last: Date?) -> String {
        guard count > 0 else { return String(localized: "No requests") }
        let words = count == 1 ? String(localized: "1 request") : String(localized: "\(count) requests")
        guard let last else { return words }
        return words + " · " + last.formatted(.relative(presentation: .named))
    }
}

private extension View {
    /// A row in the page's column, on nothing, no separator.
    func reachRow() -> some View {
        listRowInsets(EdgeInsets(top: DS.Space.s1, leading: DSRoomChassis.rowInset,
                                 bottom: DS.Space.s1, trailing: DSRoomChassis.rowInset))
            // The plate's fill inside a section, the page outside one.
            .feedRowBackground()
            .listRowSeparator(.hidden)
    }
}
