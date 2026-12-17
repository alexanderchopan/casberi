import SwiftUI

/// **A MOVE'S RECEIPT IS A LIST (prd §2065, user, 2026-12-04, of the rows
/// drawn in the picker's own shape: "it's lovely!", then "Yes, all of
/// them").** The space under the chips holds a list while something is chosen;
/// once the move is answered it holds these, in the same rows: a mark in the
/// label column, what it is, and its grey line. Every fact the text lines said
/// is still said. Send, Swap and Sweep; the private pages' facts are
/// `MoveDeckFacts`, the same row.
struct MoveReadyReceipt: View {
    /// What comes back, and where.
    struct Gets {
        let figure: String
        let token: String
        let network: String?
        /// What it is worth, when its token has a price.
        let worth: String?
    }

    let title: String
    /// Nil until the quote lands, and for a send.
    let gets: Gets?
    /// Nil while it is being read.
    let preview: YourAccountChain.Preview?
    let networkFeeUSD: Double?
    /// The ledger's other lines: the price it moves, Round-ups.
    var others: [MoveDeckFacts.Fact] = []
    /// What an exchange's row says it is: the swap's way, a send's round-up.
    var through = String(localized: "Through")
    var warnings: [(text: String, red: Bool)] = []
    var checkedWith: [String] = []
    /// The network the simulation runs on, named while it runs.
    var network: String? = nil
    var open = false
    var onOpen: () -> Void = {}
    var onRaw: () -> Void = {}
    /// **THE SIDES ARE SAID ABOVE (prd §2076):** the pad's receipt leads
    /// with what leaves and where it goes, large; this list then drops its
    /// title and what comes back. Every row is one size (2026-12-05).
    var sidesSaid = false
    /// A sweep's approvals are exactly what its From line says leaves: an
    /// exchange that also swaps it says "Through" alone (2026-12-07).
    var takesSaid = false

    /// Where the words above stand (`MoveReceipt.column(chipsAbove:)`).
    @Environment(\.moveWordsColumn) private var column
    @Environment(\.movePaper) private var paper

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !sidesSaid { MoveListHeader(text: title, first: true) }
            if let gets, !sidesSaid {
                MoveReceiptRow(title: gets.figure, sub: getsLine(gets)) {
                    MoveRowMark(token: gets.token, network: gets.network, size: MoveDeck.lead)
                }
            }
            // A warning stands over what it warns about, never under it.
            ForEach(Array(warnings.enumerated()), id: \.offset) { _, w in
                MoveReceiptRow(title: w.text, ink: w.red ? DS.destructiveInk : DS.attentionInk) {
                    MoveReceiptGlyph(symbol: "exclamationmark.circle.fill", ink: w.red ? DS.destructive : DS.attention)
                }
            }
            if let preview {
                let stops = Self.stops(preview, through: through, takesSaid: takesSaid)
                ForEach(Array(stops.enumerated()), id: \.offset) { _, stop in
                    MoveReceiptRow(title: stop.title, sub: stop.sub) { mark(stop.exchange) }
                }
                MoveReceiptRow(title: MoveDetails.feeWords(preview, usd: networkFeeUSD),
                               sub: String(localized: "Fee on \(preview.network.name)")) {
                    MoveRowMark(network: MoveSentence.networkMark(preview.network), size: MoveDeck.lead)
                }
                MoveDeckFacts(facts: others)
                check(preview.checked)
                if preview.signerSigns {
                    MoveReceiptRow(title: String(localized: "Your co-signer signs this too")) { MoveFactMark(lead: .symbol("key.fill")) }
                }
                detailsDoor
                if open { opened(preview) }
            } else {
                MoveReceiptRow(title: MoveDetails.waitingWords(network), ink: DS.textSecondary) { DSSpinner() }
            }
        }
        // On the paper, its lines keep the bubbles' inner edge.
        .padding(.horizontal, paper ? DSBubble.outset : 0)
        .transition(.opacity)
    }

    // MARK: - What comes back

    /// "$19.94 · at least 0.005143 ETH", each part when it is known: the
    /// dollars are the figure's over them, so they come first.
    private func getsLine(_ g: Gets) -> String? {
        guard let least else { return g.worth }
        guard let worth = g.worth else { return String(localized: "At least \(least)") }
        return String(localized: "\(worth) · at least \(least)")
    }

    private var least: String? {
        // Across pays exactly what it quoted, unless it swaps on arrival.
        if let leg = preview?.sold.compactMap(\.across).first {
            return leg.swap.map { "\(MoveSentence.figure($0.minimum, decimals: $0.buy.decimals)) \($0.buy.symbol)" }
        }
        guard case .returnsAtLeast(let units, let token) = preview?.checked else { return nil }
        return "\(MoveSentence.figure(units, decimals: token.decimals)) \(token.symbol)"
    }

    // MARK: - Where it goes

    struct Stop: Equatable {
        let exchange: String?
        let title: String
        var sub: String?
    }

    /// Every exchange the swap passes through, once, with what it may take:
    /// who may spend is a security fact, so an approval whose exchange is not
    /// among them keeps a row of its own.
    static func stops(_ p: YourAccountChain.Preview, through: String, takesSaid: Bool = false) -> [Stop] {
        var out: [Stop] = []
        func add(_ exchange: String?, _ title: String, _ sub: String? = nil) {
            guard !out.contains(where: { $0.title == title }) else { return }
            out.append(Stop(exchange: exchange, title: title, sub: sub))
        }
        for s in p.sold {
            if let wrap = s.wrap {
                add(nil, YourAccountSwap.words(wrap))
            } else if let route = s.route {
                add(route.venue.exchange, YourAccountSwap.brief(route))
            }
            if let leg = s.across {
                add("Across", "Across · " + YourAccountSwap.percent(pips: leg.feePips), YourAccountAcross.time(leg.seconds))
                if let words = YourAccountAcross.arrivalBrief(leg) { add(leg.swap?.route.venue.exchange, words) }
            }
        }
        for a in p.approvals {
            let takes = String(localized: "Can take \(a.figure) \(a.symbol)")
            if let n = out.firstIndex(where: { $0.exchange == a.spender }) {
                // Said already: the exchange swaps what the From line names.
                if takesSaid { continue }
                out[n].sub = [out[n].sub, takes].compactMap { $0 }.joined(separator: " · ")
            } else {
                out.append(Stop(exchange: a.spender, title: a.spender, sub: takes))
            }
        }
        // One shape a row: an exchange with nothing more to say is what it goes through.
        return out.map { stop in
            var s = stop
            if s.sub == nil, s.exchange != nil { s.sub = through }
            return s
        }
    }

    @ViewBuilder private func mark(_ exchange: String?) -> some View {
        if let exchange, let asset = MoveSentence.exchangeMarks[exchange] {
            MoveRowMark(network: asset, size: MoveDeck.lead)
        } else {
            MoveReceiptGlyph(symbol: "arrow.left.arrow.right.circle.fill", ink: DS.textSecondary)
        }
    }

    // MARK: - The check

    /// Green only when this exact swap was simulated (§83).
    private func check(_ c: YourAccountPreview.Checked) -> some View {
        let (title, ink, symbol, hue): (String, Color, String, Color) = switch c {
        case .lands, .returnsAtLeast: (String(localized: "Succeeds"), DS.confirmInk, "checkmark.circle.fill", DS.confirm)
        case .fails: (String(localized: "Would fail"), DS.destructiveInk, "xmark.circle.fill", DS.destructive)
        case .notChecked: (String(localized: "Not simulated"), DS.textPrimary, "questionmark.circle.fill", DS.textSecondary)
        }
        return MoveReceiptRow(title: title, sub: String(localized: "Simulation"), ink: ink) {
            MoveReceiptGlyph(symbol: symbol, ink: hue)
        }
    }

    // MARK: - Details

    private var detailsDoor: some View {
        Button {
            onOpen()
            DSHaptic.selection()
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text("Details").dsText(.body20)
                Image(systemName: open ? "chevron.up" : "chevron.down").dsGlyph(.caption, weight: .semibold)
                    .dsSymbolSwap(open)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(open ? DS.textPrimary : DS.textSecondary)
            .padding(.leading, column)
            .frame(maxWidth: .infinity, minHeight: DS.Hit.min, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }

    @ViewBuilder private func opened(_ p: YourAccountChain.Preview) -> some View {
        if !checkedWith.isEmpty {
            // One source a line: a list's own name holds commas.
            if paper {
                // On the paper a row's grey line is its name at the left and
                // its title the answer at the right: this row's title IS the
                // name, so the lists printed small and cut at the left with
                // "Checked with" in the answer's place (2026-12-08). Its
                // name, then one source a line.
                MoveReceiptRow(title: String(localized: "Checked with"), ink: DS.textSecondary) { EmptyView() }
                ForEach(checkedWith, id: \.self) { source in
                    MoveReceiptRow(title: source) { EmptyView() }
                }
            } else {
                MoveReceiptRow(title: String(localized: "Checked with"), sub: checkedWith.joined(separator: "\n")) { MoveFactMark(lead: .symbol("checkmark.shield.fill")) }
            }
        }
        if p.hash != nil {
            Button(action: onRaw) {
                MoveReceiptRow(title: String(localized: "Raw transaction"), door: true) { MoveFactMark(lead: .symbol("doc.text")) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
        }
    }
}

/// A section's name in a Move list (prd §1916, §2019).
struct MoveListHeader: View {
    let text: String
    var first = false
    /// A group under the pad's pills is the pad's word, grey, as the token
    /// list's groups are (user, 2026-12-06): Send's To list drew them bold
    /// over the same places Swap's From list drew grey (2026-12-08).
    var quiet = false
    @Environment(\.dsInBubble) private var bubbled

    var body: some View {
        Text(verbatim: text)
            .dsText(quiet ? .label15 : .heading20)
            .fontWeight(quiet ? .medium : .bold)
            .foregroundStyle(quiet ? DS.textSecondary : DS.textPrimary)
            // The list's first head stands on its top: the deck's own gap
            // under the receipt is its air.
            .padding(.top, first || bubbled ? 0 : MoveDeck.sectionAir)
            .padding(.bottom, MoveDeck.headGap)
            // Inside a bubble the word starts at the marks' edge.
            .padding(.leading, bubbled ? DSBubble.markEdge : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .containerValue(\.bubbleHead, true)
    }
}
