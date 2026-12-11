import SwiftData
import SwiftUI

/// **RECEIVE IS A WALLET OF CARDS (user, 2026-12-09, of the canvas "Receive
/// as a wallet of cards": "A! i LOVE IT").** Each place is a card in its own
/// colour; on the page one stands open with every line it had as a list, and
/// the others show their name and their rule, a tap bringing one up. The
/// second exception to "no plates" (prd §782), after Account's (§1937), and
/// the one place a colour names where money is: on this page a place is what
/// you are choosing, so its colour is the choice, not decoration.
///
/// **ONE OPEN CARD ON THE PAGE (spec 2026-12-10 item 1, owner: "ok re
/// receive page").** Every card, Public's too, shares one `front`; Public is
/// open by default and the last card opened is remembered (`ReceiveFront`).
/// Opening one keeps its mark and name where they stood, crossfades the
/// lines, and moves the stack on `glide` (item 2): the shut head and every
/// place's open head are the same 30pt row at the same inset.
struct ReceiveCard<Content: View>: View {
    let id: String
    let name: String
    let mark: String
    /// What a shut card says under its name: who can pay it, or what it takes.
    let line: String
    var tail: String? = nil
    let tint: Color
    /// The card's colour on the light theme's page, where `tint` stands too
    /// near the page's grey (Privacy Pools' pale card, spec item 6).
    var lightPageTint: Color? = nil
    /// A pale card: its words take the light theme's inks.
    var light = false
    /// The page's open card. Nil: the card stands alone, always open.
    var front: Binding<String>? = nil
    /// The stack's first card overlaps nothing.
    var first = true
    /// Another card lies over this one's foot. False for a stack's last
    /// card and a card alone: its foot is its own inset, never room kept
    /// for a card that is not there (design pass D27).
    var covered = true
    /// Where it stands among the page's cards, for VoiceOver: "3 of 5".
    var position: (index: Int, count: Int)? = nil
    /// A shut card's news, said in place of its rule in that state's ink
    /// (spec item 4): "0.05 ETH being checked by Privacy Pools".
    var news: ReceiveCardNews? = nil
    /// Money that reached this place while the page showed (spec item 5),
    /// one line under the card's own.
    var arrival: ReceiveCardNews? = nil
    /// The card's address, for its long press's Copy and Share (spec item
    /// 13). Nil: no long press (an address made or read on the tap).
    var address: String? = nil
    /// Copy from the long press, as the card's own Copy does.
    var copy: (() -> Void)? = nil
    /// The first open of a launch deals the stack: this card rises into its
    /// overlap `deal` × 40 ms after the page shows (spec item 11).
    var deal: Int? = nil
    @ViewBuilder var content: () -> Content

    /// How far a card lies over the one before it; it grows with the type
    /// (spec item 7).
    /// **LIKE CARDS IN A WALLET (owner, 2026-12-10: "the receive cards
    /// should be like actual credit cards so you shouldn't see these curves
    /// at their bottoms"):** the next card lies over at least the corner's
    /// radius, so only each card's top corners show, never a bottom curve
    /// or the page between two cards. Each covered card keeps that much air
    /// at its foot, so nothing on it is under the next one. Twice the
    /// radius: at one radius the card above still curved inside the next
    /// one's top corner (measured on the iPhone 17, 2026-12-10).
    @ScaledMetric(relativeTo: .body) private var scaledOverlap: CGFloat = DS.Radius.widget * 2 + DS.Space.s1
    private var overlap: CGFloat { max(scaledOverlap, DS.Radius.widget * 2 + DS.Space.s1) }
    /// The page's theme, read before the card sets its own.
    @Environment(\.colorScheme) private var pageScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var plate
    /// Dealt: the card lies at its overlap. False for the deal's first frame.
    @State private var dealt: Bool

    init(id: String, name: String, mark: String, line: String, tail: String? = nil, tint: Color,
         lightPageTint: Color? = nil, light: Bool = false, front: Binding<String>? = nil, first: Bool = true, covered: Bool = true,
         position: (index: Int, count: Int)? = nil, news: ReceiveCardNews? = nil, arrival: ReceiveCardNews? = nil,
         address: String? = nil, copy: (() -> Void)? = nil, deal: Int? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.id = id; self.name = name; self.mark = mark; self.line = line; self.tail = tail
        self.tint = tint; self.lightPageTint = lightPageTint; self.light = light; self.front = front
        self.first = first; self.covered = covered; self.position = position; self.news = news; self.arrival = arrival
        self.address = address; self.copy = copy; self.deal = deal; self.content = content
        _dealt = State(initialValue: deal == nil || first)
    }

    private var open: Bool { front.map { $0.wrappedValue == id } ?? true }
    private var fill: Color { pageScheme == .light ? (lightPageTint ?? tint) : tint }

    var body: some View {
        Group {
            if open {
                card {
                    VStack(alignment: .leading, spacing: 0) {
                        content()
                        if let arrival {
                            ReceiveFactLine(label: String(localized: "Received"), value: arrival.words, ink: arrival.ink)
                                .padding(.top, -DS.Space.s4)
                                .padding(.bottom, DS.Space.s4)
                                .transition(.opacity)
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(spoken(nil))
                .accessibilityAddTraits(front != nil ? .isSelected : [])
                .transition(.opacity)
            } else {
                Button {
                    // A crossfade with no travel under Reduce Motion: the
                    // page crossfades the stack whole (`receiveAddresses`).
                    withAnimation(DS.Motion.glide) { front?.wrappedValue = id }
                    ReceiveFront.last = id
                    DSHaptic.selection()
                } label: {
                    card { shutHead }
                }
                // A whole card is a slab: it dips as one (prd §965, spec item 8).
                .buttonStyle(PressSpring())
                .dsHover()
                .accessibilityLabel(spoken(news?.words ?? line))
                .accessibilityHint(Text("Shows its lines"))
                .transition(.opacity)
            }
        }
        .contextMenu { if address != nil || copy != nil { menu } }
        .environment(\.colorScheme, light ? .light : .dark)
        .environment(\.receiveOnCard, true)
        .padding(.top, first || !dealt ? 0 : -overlap)
        .onAppear {
            guard let deal, !dealt else { return }
            withAnimation(DS.Motion.glide.delay(Double(deal) * 0.04)) { dealt = true }
        }
    }

    /// The plate under either face. One id, so opening grows the plate it
    /// had rather than fading one in over another.
    private func card(@ViewBuilder _ inner: () -> some View) -> some View {
        inner()
            .padding(.horizontal, DS.Space.s4)
            // **THE CARDS FILL THE SHEET (owner, 2026-12-10: "bottom part of
            // the screen is empty … i don't think the solution is to make
            // the sheet shorter"):** `s4` over the head where it was `s3`,
            // and a shut card's foot `s4` where it was `s2`.
            .padding(.top, DS.Space.s4)
            // Room for the next card to lie over this one's foot, only
            // where one does: the open card's foot is then its lines' own
            // `s4`, as near its edge as the head (design pass D27).
            // A shut card nothing lies over keeps its top's `s4` under it.
            .padding(.bottom, covered ? overlap + (open ? 0 : DS.Space.s4) : (open ? 0 : DS.Space.s4))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: DS.Radius.widget, style: .continuous)
                    .fill(fill)
                    .matchedGeometryEffect(id: "plate", in: plate)
            }
            .contentShape(RoundedRectangle(cornerRadius: DS.Radius.widget, style: .continuous))
    }

    /// The open head's row (mark, name, tail) at the open head's height, its
    /// rule under the name, so the name does not move when the card opens.
    private var shutHead: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(spacing: DS.Space.s2) {
                ReceiveMark(image: mark, side: ReceiveMark.cardSide)
                Text(verbatim: name)
                    .dsText(ReceivePlace<EmptyView>.nameRung)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if let tail {
                    Text(verbatim: tail)
                        .dsText(.fact15).monospacedDigit()
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(minHeight: ReceivePlace<EmptyView>.headHeight)
            // At the largest sizes the rule wraps rather than cutting (spec item 7).
            Text(verbatim: news?.words ?? line)
                .dsText(.fact15)
                .foregroundStyle(news?.ink ?? DS.textSecondary)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .padding(.leading, ReceiveMark.cardSide + DS.Space.s2)
        }
        .frame(minHeight: DS.Hit.min, alignment: .leading)
    }

    @ViewBuilder private var menu: some View {
        if let copy {
            Button { copy() } label: { Label("Copy", systemImage: "doc.on.doc") }
                .buttonStyle(RowPress())
        }
        if let address {
            ShareLink(item: address) { Label("Share", systemImage: "square.and.arrow.up") }
                .buttonStyle(.plain)
        }
    }

    /// "Railgun, 3 of 5, Another Railgun balance only".
    private func spoken(_ rule: String?) -> Text {
        var said = Text(verbatim: name)
        if let position { said = said + Text(verbatim: ", ") + Text("\(position.index) of \(position.count)") }
        if let rule, !rule.isEmpty { said = said + Text(verbatim: ", " + rule) }
        return said
    }
}

/// A line a card says for itself, in its state's ink.
struct ReceiveCardNews: Equatable {
    let words: String
    let ink: Color
}

/// A card's colour, from its place's own mark. Fixed in both themes: the
/// card sets its words' theme itself (`light`).
enum ReceiveCardTint {
    static let aztec = Color(hex: "#2a1f47")
    static let pools = Color(hex: "#f2f1ec")
    /// Privacy Pools on the light theme's page: `pools` stood within a step
    /// of the page's `#f2f2f7` and lost its edge (spec item 6). Grey words
    /// (`#3c3c43d6`) still read at about 5.6:1 on it.
    static let poolsOnLight = Color(hex: "#e6e3d8")
    static let railgun = Color(hex: "#2c2c2e")
    /// Tacit's orange, deep enough that grey words still read on it.
    static let tacit = Color(hex: "#4f2c0a")
    static let account = Color(hex: "#12392a")
}

/// **THE CARD YOU LAST OPENED (spec 2026-12-10 item 1).** Remembered on this
/// device; nothing remembered, or a place that has gone, opens Public.
/// Persisted through `DefaultsWrite` (prd §721), read once per launch.
@MainActor
enum ReceiveFront {
    private static let key = "receive.front.v1"
    private static var cached: String??

    static var last: String? {
        get {
            if let cached { return cached }
            let read = UserDefaults.standard.data(forKey: key).flatMap { String(data: $0, encoding: .utf8) }
            cached = .some(read)
            return read
        }
        set {
            cached = .some(newValue)
            if let newValue { DefaultsWrite.set(Data(newValue.utf8), forKey: key) } else { DefaultsWrite.remove(key) }
        }
    }

    /// The stack has been dealt this launch (spec item 11): it deals once.
    static var dealt = false
}

private struct ReceiveOnCardKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// On a Receive card a verb takes the card's own ink: the pick's pink
    /// does not read on every colour.
    var receiveOnCard: Bool {
        get { self[ReceiveOnCardKey.self] }
        set { self[ReceiveOnCardKey.self] = newValue }
    }
}

/// **MONEY THAT ARRIVES WHILE RECEIVE SHOWS (spec 2026-12-10 item 5).** The
/// page looks at what has landed since it opened: received transfers to your
/// public account in the store, and Privacy Pools' one-time addresses money
/// reached. The notifier's rule (`MoneyArrival.pick`): no dust, nothing
/// flagged, nothing unpriced, several arrivals one line. Privacy Pools' ETH
/// is unpriced here, so only its dollars count.
@MainActor
enum ReceiveArrivals {
    /// What a place had when the page opened.
    struct Mark: Equatable {
        var publicSince: Date
        var poolsWaiting: Set<String>
    }

    /// The card a read landed money at, what it came to, and whether its
    /// line has settled to grey (8 s).
    struct Landed: Equatable {
        let place: String
        let usd: Double
        var settled = false

        var news: ReceiveCardNews {
            let figure = MoneyArrival.plus(usd).dropFirst()  // "$120", not "+$120"
            return settled
                ? ReceiveCardNews(words: String(figure), ink: DS.textSecondary)
                : ReceiveCardNews(words: String(figure) + " · " + String(localized: "just now"), ink: DS.confirmInk)
        }
    }

    static func mark(_ context: ModelContext, account: String) -> Mark {
        Mark(publicSince: legs(context, account: account).map(\.at).max() ?? Date(),
             poolsWaiting: Set(FreshReceive.shared.entries.filter { $0.state == .waiting }.map(\.id)))
    }

    /// What landed since `mark`, newest place first, or nil; and the mark moved past it.
    static func take(_ context: ModelContext, account: String, since mark: inout Mark) -> Landed? {
        var found: Landed?
        let pools = FreshReceive.shared.entries.filter { mark.poolsWaiting.contains($0.id) && $0.state != .waiting }
        if !pools.isEmpty {
            mark.poolsWaiting.subtract(pools.map(\.id))
            let usd = pools.reduce(0.0) { sum, entry in
                guard entry.symbol == "USDC" || entry.symbol == "USDG", let units = amount(entry.state) else { return sum }
                return sum + units / 1_000_000
            }
            if usd >= MoneyArrival.floor { found = Landed(place: "pools", usd: usd) }
        }
        let all = legs(context, account: account)
        if let arrival = MoneyArrival.pick(all, since: mark.publicSince, earlier: 1) {
            mark.publicSince = arrival.newest
            found = Landed(place: "public", usd: arrival.usd)
        }
        return found
    }

    private static func amount(_ state: FreshAddress.State) -> Double? {
        switch state {
        case .waiting: nil
        case .moving(let a), .moved(let a, _), .tooLittle(let a), .failed(let a), .needsGas(let a), .sent(let a, _, _, _, _):
            Double(a)
        }
    }

    /// Received transfers to your public account, the last day's.
    private static func legs(_ context: ModelContext, account: String) -> [MoneyArrival.Leg] {
        let received = "received"
        let since = Date().addingTimeInterval(-86_400)
        var d = FetchDescriptor<Thing>(predicate: #Predicate<Thing> { $0.transferDirection == received && $0.capturedAt > since },
                                       sortBy: [SortDescriptor(\.capturedAt, order: .reverse)])
        d.fetchLimit = 50
        let mine = account.lowercased()
        return ((try? context.fetch(d)) ?? [])
            .filter { $0.isLive && $0.walletAddress?.lowercased() == mine }
            .map { t in
                MoneyArrival.Leg(at: t.capturedAt, usd: t.transferUSD,
                                 symbol: MoneyArrival.symbol(ofAmount: t.transferAmount), flagged: t.isFlagged,
                                 from: t.transferCounterparty, network: nil)
            }
    }
}
