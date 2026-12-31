import SwiftData
import SwiftUI

/// **RECEIVE IS A WALLET OF CARDS (user, 2026-12-09, of the canvas "Receive
/// as a wallet of cards": "A! i LOVE IT").** Each place is a card in its own
/// colour; on the page one stands open with every line it had as a list, and
/// the others show their name and their rule, a tap bringing one up. The
/// second exception to "no plates", after Account's, and
/// the one place a colour names where money is: on this page a place is what
/// you are choosing, so its colour is the choice, not decoration.
///
/// **ONE DECK, ONE MOTION (owner, 2026-12-10: "it's motion isn't great, i
/// think the public and private section titles could be cards themselves").**
/// A place is Home's own card (`HomePlaceBand`), the same on Home
/// and on Receive's page, on the page itself. A card is ONE view open or
/// shut: its head (mark, name, tail, Copy) never changes, and its rule and
/// its lines are revealed in place (`ReceiveReveal`), so opening one grows
/// that card and every card under it slides down with it on `glide`, in
/// one layout. Nothing crossfades from one face to another.
struct ReceiveCard<Content: View>: View {
    let id: String
    let name: String
    let mark: String
    /// Who can pay it, for VoiceOver, and what the head says where there is
    /// nothing to copy.
    let line: String
    var tail: String? = nil
    /// The page's open private card. Nil: the card is always open, Public's
    /// or one alone (owner, 2026-12-10: Public never shuts to a sliver).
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
    /// The head's Copy (`copies`). Nil draws none: an
    /// address the account cannot follow.
    var copy: (() -> Void)? = nil
    /// Copy says Copied, and the tail lights, for as long as it holds.
    var copied = false
    /// The least it takes of the token asked, sent with the address.
    var least: String? = nil
    /// The demo's Share, which sends nothing: its addresses are no one's.
    var later: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    /// Home's row, as `HomeHoldingLine` stands it.
    @ScaledMetric(relativeTo: .title3) private var homePitch: CGFloat = HomeHoldingPitch.line
    @Environment(\.homeStack) private var stack
    private var roomy: Double { covered || stack.least > 0 ? stack.tall : 1 }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The page that keeps an opening card in view, when one holds the deck.
    @Environment(\.receiveFollow) private var follow
    /// A finger is on the card: the WHOLE card dips, its colour with its words.
    @State private var pressed = false

    init(id: String, name: String, mark: String, line: String, tail: String? = nil,
         front: Binding<String>? = nil, first: Bool = true, covered: Bool = true,
         position: (index: Int, count: Int)? = nil, news: ReceiveCardNews? = nil, arrival: ReceiveCardNews? = nil,
         address: String? = nil, copy: (() -> Void)? = nil, copied: Bool = false, least: String? = nil, later: (() -> Void)? = nil,
         @ViewBuilder content: @escaping () -> Content) {
        self.id = id; self.name = name; self.mark = mark; self.line = line; self.tail = tail
        self.front = front
        self.first = first; self.covered = covered; self.position = position; self.news = news; self.arrival = arrival
        self.address = address; self.copy = copy; self.copied = copied; self.least = least; self.later = later; self.content = content
    }

    private var open: Bool { front.map { $0.wrappedValue == id } ?? true }
    /// A card that opens also shuts: a tap on it, its lines included
    /// (owner, 2026-12-14). Public takes no `front` and never shuts.
    private var shuts: Bool { front != nil && open }

    /// **WHAT A TAP DOES (owner, 2026-12-14, of Public: "what should happen
    /// when you do if anything").** A card that opens, opens and shuts, and
    /// only its Copy copies. Public is always open and has one address, so
    /// the whole card is its Copy: it dips and says Copied. With no address
    /// to give, nothing happens and nothing dips.
    private var acts: Bool { front != nil || copy != nil }

    /// **COPY IS ON EVERY CARD THAT ANSWERS.** Someone who knows where they
    /// want to be paid copies in one tap, with nothing asked. Asked a token
    /// or a network, a card that does not answer gives up its Copy while it
    /// is shut, so the ones to copy from are the lit ones; open it and Copy
    /// is back beside who can pay it. A long press copies from any card.
    private var copies: Bool { copy != nil && (open || !dark) }
    @Environment(\.receiveDark) private var dark

    /// Asked a token or a network, who can pay the card that answers, for
    /// VoiceOver: the one line that stops a payment sent to the wrong place.
    @Environment(\.receiveSays) private var says
    @Environment(\.receiveLacks) private var lacks
    @Environment(\.receiveAsked) private var asked
    @Environment(\.receiveSoon) private var soon
    @Environment(\.dynamicTypeSize) private var typeSize
    /// How soon its money is ready stands by a shut card's Copy: open, the
    /// Ready line says it in full. News and Copied take the room first.
    private var ready: String? { open || dark || copied || news != nil ? nil : soon }

    /// **SHARE, BESIDE COPY ON THE OPEN CARD.** An address is given to
    /// someone, as often as it is pasted. With a token or a network asked,
    /// what goes out says so before the address ("USDC on Base"), so whoever
    /// pays is told the two things that send a payment astray.
    private var shares: String? {
        guard open, let address, !address.isEmpty else { return nil }
        return ReceiveWords.shared(address, asked: asked, least: least)
    }

    /// Its glyph, not its word: beside Copy the word left "Privacy Pools"
    /// cut short, and the name is what tells the cards apart.
    private func shareKey() -> some View {
        Image(systemName: "square.and.arrow.up")
            .dsGlyph(.body, weight: .semibold)
            .foregroundStyle(DS.textPrimary)
            .padding(.horizontal, DS.Space.s3)
            .frame(minHeight: HomePlaceBand.chip)
            .keyInside()
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func act() {
        if front == nil { copy?() } else { toggle() }
    }

    /// A tap on the lines has no press of its own to report.
    private func dip() {
        pressed = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            pressed = false
        }
    }

    private func toggle() {
        // Under Reduce Motion the deck takes its new shape at once:
        // no travel (spec item 7).
        withAnimation(reduceMotion ? nil : follow == nil ? DS.Motion.standard : ReceiveDeck.open) { front?.wrappedValue = open ? "" : id }
        DSHaptic.card()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                act()
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    head
                }
                .contentShape(Rectangle())
            }
            // A whole card is a slab: it dips as one (spec item 8).
            // **THE CARD DIPS, NOT ITS WORDS (owner, 2026-12-11: "the
            // movement could be better"):** `PressSpring` here scaled the
            // head inside a still card; the press is reported and the whole
            // card, colour and all, takes the dip below.
            .buttonStyle(ReceiveCardPress(pressed: $pressed))
            .dsHover()
            .accessibilityLabel(front == nil && copy != nil ? Text("Copy the \(name) address")
                                : spoken(open ? nil : news?.words ?? (dark ? lacks : [says ?? line, ready.map { String(localized: "Ready: \($0)") },
                                                                                      ready == nil ? nil : least.map { String(localized: "At least \($0)") }]
                                    .compactMap { $0 }.joined(separator: ", "))))
            .accessibilityHint(shuts ? Text("Hides its lines") : open ? Text(verbatim: "") : Text("Shows its lines"))
            // Copy stands over the head, outside the card's own press, so
            // opening a card never copies. Copy opens it too.
            .overlay(alignment: .topTrailing) {
                if copies {
                    HStack(spacing: DS.Space.s2) {
                        if let shares {
                            ShareLink(item: shares) {
                                shareKey().frame(minHeight: DS.Hit.min).contentShape(Rectangle())
                            }
                            .buttonStyle(PressKeyInside())
                            .accessibilityLabel(Text("Share the \(name) address"))
                        } else if open, let later {
                            Button(action: later) {
                                shareKey().frame(minHeight: DS.Hit.min).contentShape(Rectangle())
                            }
                            .buttonStyle(PressKeyInside())
                            .accessibilityLabel(Text("Share the \(name) address"))
                        }
                        copyButton
                            // Public's head already copies, and says so.
                            .accessibilityHidden(front == nil)
                    }
                    .frame(height: homePitch * roomy)
                    .transition(.opacity)
                }
            }
            if let follow {
                ReceiveReveal(shown: open ? 1 : 0) {
                    lines.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { follow.lines[id] = $0 }
                }
            } else if open {
                // On Home the card is part of a list's row, which cannot follow
                // a height that changes every frame: it opens as Home's own do.
                lines.padding(.top, DS.Space.s1).transition(.homeHoldingOpens)
            }
        }
        .padding(.horizontal, DS.Space.s4)
        // Room for the next card to lie over this one's foot, only where
        // one does (design pass D27). The last runs on to its foot.
        .padding(.bottom, covered ? HomePlaceBand.corner : HomePlaceBand.run + homePitch * stack.run)
        .frame(maxWidth: .infinity, minHeight: homePitch * stack.least + (stack.least > 0 ? HomePlaceBand.run : 0), alignment: .topLeading)
        // Home's cards are cut from a filled rectangle; drawn the same
        // way here, their corners match Home's to the pixel.
        .background { Rectangle().fill(HomePlaceBand.face) }
        .clipShape(shape)
        .cardEdge(shape, brand: true)
        .scaleEffect(pressed && acts ? 0.97 : 1)
        .animation(DS.Motion.press, value: pressed)
        .contentShape(shape)
        // An open card's lines shut it too, and Public's copy; a Copy or a
        // field on them keeps its own tap.
        .gesture(TapGesture().onEnded { dip(); act() }, including: open && acts ? .all : .subviews)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(front != nil && open ? .isSelected : [])
        .contextMenu { if address != nil || copy != nil { menu } }
        .environment(\.receiveOnCard, true)
        .cardShade()
        // As drawn, before its overlap; its foot is where the next card lies
        // over it.
        .onGeometryChange(for: CGRect.self) { geo in
            var frame = geo.frame(in: .named(ReceiveFollow.space))
            if covered { frame.size.height -= HomePlaceBand.corner }
            return frame
        } action: { follow?.moved(id, to: $0) }
        .padding(.top, first ? 0 : -HomePlaceBand.corner)
    }

    /// What the open card says.
    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A card that does not answer says what it would take, over its
            // lines: the one sentence that says why it is dark.
            if open, dark, let lacks {
                Text(verbatim: lacks)
                    .dsText(.label15)
                    .foregroundStyle(DS.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: FeedScreen.homePlacePitch, alignment: .leading)
            }
            content()
            if let arrival {
                ReceiveFactLine(label: String(localized: "Received"), value: arrival.words,
                                // The status green does not read on Safe's
                                // green: the card's own ink.
                                ink: arrival.ink == DS.textSecondary ? DS.textSecondary : DS.textPrimary)
                    .padding(.top, -DS.Space.s4)
                    .padding(.bottom, DS.Space.s4)
                    .transition(.opacity)
            }
        }
        // The air between a line's word and its value takes the tap
        // too: on Tacit it fell through and the card stayed open.
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var shape: UnevenRoundedRectangle { HomePlaceBand.shape(last: !covered) }

    /// The very row Home draws a place with, open or shut, so the mark and the
    /// name cannot stand a pixel apart from Home's, and room for Copy. Where
    /// Copy has just copied, the line leads with the address's end, to check
    /// it by.
    private var head: some View {
        HStack(spacing: 0) {
            HomeHoldingLine(name: name, nameInk: DS.textPrimary, fact: said.isEmpty ? nil : said,
                            factInk: DS.textPrimary.opacity(0.6), act: nil) {
                AssetMark(name: name, size: DS.Mark.row)
            }
            .environment(\.homeHoldingTall, roomy)
            if copies {
                if let ready, !typeSize.isAccessibilitySize {
                    Text(verbatim: ready)
                        .dsText(.label15)
                        .foregroundStyle(DS.textSecondary)
                        .fixedSize()
                        .padding(.trailing, DS.Space.s2)
                        .transition(.opacity)
                }
                if shares != nil || (open && later != nil) { shareKey().hidden().padding(.trailing, DS.Space.s2) }
                copyWord.hidden()
            }
        }
    }

    /// **A HEAD IS ITS NAME AND ITS COPY, OPEN OR SHUT.** Who can pay it is
    /// the open card's first line (`ReceiveWords.paidBy`): beside the name it
    /// stood under some names and beside others by its length, pushed a name
    /// to the top of its card, and moved the head as the card opened. The
    /// head says more only for news (money being checked), for the address's
    /// end while Copied stands, to check it by, and for why there is nothing
    /// to copy. VoiceOver always hears the rule (`spoken`).
    private var said: String {
        // Nothing to copy: the line is why.
        if copy == nil { return line }
        // Asked a token and a network, the least it takes stands under the
        // name before anything is copied: less is never moved in.
        guard open else { return news?.words ?? (ready == nil ? nil : least.map { String(localized: "At least \($0)") }) ?? "" }
        return copied ? tail ?? "" : ""
    }

    /// **COPY IS THE VERBS' OWN BUBBLE (owner, 2026-12-15).** The shape of
    /// Buy, Earn, Send and Swap on the card in front, so the stack reads as
    /// one set. It takes the card's own ink: no green reads on every colour.
    private var copyWord: some View {
        (copied ? Text("Copied") : Text("Copy"))
            .dsText(.body20)
            .fontWeight(.semibold)
            .foregroundStyle(DS.textPrimary)
            .contentTransition(.opacity)
            .fixedSize()
            .padding(.horizontal, DS.Space.s3)
            .frame(minHeight: HomePlaceBand.chip)
            .keyInside()
            // At the largest type the place's name keeps the room: grown as
            // far, Copy broke "Privacy" in two.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var copyButton: some View {
        // What you need to know about an address is on the card as you copy
        // it: who can pay it, where, and its end to check by.
        Button {
            copy?()
            // Copy opens the card.
            if front != nil, !open { toggle() }
        } label: {
            copyWord
                .frame(minHeight: DS.Hit.min)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressKeyInside())
        .accessibilityLabel(Text("Copy the \(name) address"))
        // The inline "Copied" is said, not only drawn (spec 2026-12-10 item 41).
        .onChange(of: copied) { _, now in
            if now { AccessibilityNotification.Announcement(String(localized: "Copied")).post() }
        }
    }

    @ViewBuilder private var menu: some View {
        if let copy {
            // Copied from a shut card, it opens: what you need to know about
            // an address is on the card as you copy it, with its end to check by.
            Button {
                copy()
                if front != nil, !open { toggle() }
            } label: { Label("Copy", systemImage: "doc.on.doc") }
                .buttonStyle(RowPress())
        }
        if let address {
            ShareLink(item: ReceiveWords.shared(address, asked: asked, least: least)) { Label("Share", systemImage: "square.and.arrow.up") }
                .buttonStyle(RowPress())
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

/// **THE PAGE MOVES WITH THE CARD, ONCE (owner, 2026-12-14: "the way the
/// cards move isn't quite great").** The page used to scroll 200 ms after a
/// tap, a second motion on its own curve, to a height the card had not
/// reached. Where a card will end is known before it moves (its lines are
/// laid out at full height while shut), so the page travels in step with the
/// card's own growth and only as far as the open card needs.
struct ReceiveDeckScroll<Content: View>: View {
    /// The open private card, nil or "" for none.
    let front: String?
    private let content: Content
    @State private var position = ScrollPosition()
    @State private var follow = ReceiveFollow()

    init(front: String?, @ViewBuilder content: () -> Content) {
        self.front = front
        self.content = content()
    }

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .coordinateSpace(.named(ReceiveFollow.space))
                .environment(\.receiveFollow, follow)
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: [CGFloat].self) { geo in
            // `containerSize` is already net of the insets (measured
            // 2026-12-14: a 713pt view, 190 inset, reads 523): taking them
            // off again scrolled the page 240pt too far.
            [geo.contentOffset.y + geo.contentInsets.top, geo.containerSize.height]
        } action: { _, now in
            follow.offset = now[0]
            follow.visible = now[1]
        }
        // A finger on the page takes it.
        .onScrollPhaseChange { _, phase in
            if phase == .interacting || phase == .tracking { follow.stop() }
        }
        .onChange(of: front) { old, now in follow.open(now ?? "", shutting: old ?? "") }
        .onAppear { follow.scroll = { position.scrollTo(y: $0) } }
    }
}

/// Where the deck's cards are, and the one trip the page is making. Plain
/// storage: a card reporting its frame redraws nothing.
@MainActor
final class ReceiveFollow {
    nonisolated static let space = "receiveDeck"

    var offset: CGFloat = 0
    var visible: CGFloat = 0
    var scroll: ((CGFloat) -> Void)?
    /// Each card's lines at full height, open or shut.
    var lines: [String: CGFloat] = [:]
    private var frames: [String: CGRect] = [:]
    private var trip: (id: String, from: CGFloat, to: CGFloat, height: CGFloat, grows: CGFloat)?

    /// Where the page stood before a card opened, for its shutting.
    private var home: CGFloat?

    /// A finger took the page: no trip, and no way back.
    func stop() { trip = nil; home = nil }

    func open(_ id: String, shutting old: String) {
        trip = nil
        if id.isEmpty {
            // Shut: the page goes back the way it came.
            defer { home = nil }
            guard let home, let card = frames[old], growth(old) > 0, abs(home - offset) > 0.5 else { return }
            trip = (old, offset, home, card.height, -growth(old))
            return
        }
        guard let card = frames[id], visible > 0 else { return }
        let grows = growth(id)
        guard grows > 0 else { return }
        // A card above that shuts as this one opens brings it up.
        let above = frames[old].map { $0.minY < card.minY } ?? false
        let top = card.minY - (above ? growth(old) : 0)
        let foot = top + card.height + grows
        // Its foot in view, and never at its head's cost.
        let to = max(0, min(max(offset, foot - visible), top))
        if home == nil { home = offset }
        guard abs(to - offset) > 0.5 else { return }
        trip = (id, offset, to, card.height, grows)
    }

    func moved(_ id: String, to frame: CGRect) {
        frames[id] = frame
        guard let trip, trip.id == id else { return }
        let part = max(0, min(1, (frame.height - trip.height) / trip.grows))
        scroll?(trip.from + (trip.to - trip.from) * part)
        if part >= 0.999 { self.trip = nil }
    }

    private func growth(_ id: String) -> CGFloat { lines[id] ?? 0 }
}

private struct ReceiveFollowKey: EnvironmentKey {
    static let defaultValue: ReceiveFollow? = nil
}

extension EnvironmentValues {
    var receiveFollow: ReceiveFollow? {
        get { self[ReceiveFollowKey.self] }
        set { self[ReceiveFollowKey.self] = newValue }
    }
}

enum ReceiveDeck {
    /// **HOW A CARD MOVES (owner, 2026-12-11: "on the receive cards the
    /// movement could be better").** `glide` (0.28 s, no give) snapped a card
    /// open like a list row; a card in a wallet has weight, so it opens and
    /// deals on a slower spring. **NO BOUNCE ALL THE SAME
    /// (owner, 2026-12-14: "the way the cards move isn't quite great"):** a
    /// reveal stops at its lines' full height, so a spring that overshoots
    /// hit that stop at speed and the deck halted dead. This one arrives.
    static let open = Animation.smooth(duration: 0.42)
}

/// A card's press, reported so the card can dip as a whole (its colour is
/// drawn outside the button's label).
struct ReceiveCardPress: ButtonStyle {
    @Binding var pressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, now in pressed = now }
    }
}

/// **A CARD'S LINES ARE REVEALED, NOT SWAPPED.** Lays its content out at its
/// own height and reports `shown` of it, clipped at the top, so the height
/// is animatable: a card grows as it opens and the cards under it travel in
/// the same transaction. Hidden content takes no touch and is not read.
struct ReceiveReveal<Content: View>: View {
    var shown: Double
    @ViewBuilder var content: () -> Content

    var body: some View {
        ReceiveRevealLayout(shown: shown) { content() }
            .clipped()
            .allowsHitTesting(shown > 0.5)
            .accessibilityHidden(shown < 0.5)
    }
}

private struct ReceiveRevealLayout: Layout {
    var shown: Double
    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? size.width, height: size.height * max(0, min(1, shown)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let size = child.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        child.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: size.height))
    }
}

/// A line a card says for itself, in its state's ink.
struct ReceiveCardNews: Equatable {
    let words: String
    let ink: Color
}

/// The colour a place is known by, from its own mark. No card is filled with
/// it (`HomePlaceBand`): it is what the place's logo and its key's glyph wear.
enum ReceiveCardTint {
    /// Aztec's lime is its brand page's (aztec.network/brand). Tacit's orange
    /// and Safe's green are their marks' own.
    static let aztec = Color(hex: "#c8fa00")
    static let pools = Color(hex: "#f2f1ec")
    /// One grey on Home and in Move (owner, 2026-12-23), light enough to be
    /// a card on Home's grey; its words are white.
    static let railgun = Color(hex: "#62626c")
    static let tacit = Color(hex: "#f7931a")
    /// Tacit's second chain (Starfish) wears Tacit's logo and has no colour of
    /// its own, so the card's is what tells the two apart: Tacit's orange
    /// burnt nearly black, with white words. One step deeper read as the same
    /// card twice; black itself is lost on the page.
    static let starfish = Color(hex: "#5e3206")
    static let account = Color(hex: "#12ff80")
    /// Where money earns in the open: Aave's and Olla's marks' own.
    static let aave = Color(hex: "#9c9afc")
    static let olla = Color(hex: "#ffa8ef")
}

/// **THE DECK'S ONE MEMORY (spec 2026-12-10 item 11).** The card you last
/// opened is no longer remembered (owner, 2026-12-10): Public stands open
/// and every private card opens shut, so the page never lands as a wall.
@MainActor
enum ReceiveFront {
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
        var privateSince = Date()
    }

    /// Payments Aztec and Tacit noticed themselves: each knows one only as
    /// its balance rising at a reading, and says so here as it tells Activity.
    /// Railgun notices none, so its card says none.
    private static var noticed: [(place: String, figure: String, at: Date)] = []

    static func note(place: String, figure: String) {
        noticed.append((place, figure, Date()))
        if noticed.count > 8 { noticed.removeFirst() }
    }

    /// The card a read landed money at, what it came to, and whether its
    /// line has settled to grey (8 s).
    struct Landed: Equatable {
        let place: String
        /// "$120", or the token as its place says it: "5.21 USDC".
        let figure: String
        var settled = false

        init(place: String, usd: Double) {
            self.place = place
            figure = String(MoneyArrival.plus(usd).dropFirst())  // "$120", not "+$120"
        }

        init(place: String, figure: String) {
            self.place = place
            self.figure = figure
        }

        var news: ReceiveCardNews {
            settled ? ReceiveCardNews(words: figure, ink: DS.textSecondary)
                : ReceiveCardNews(words: figure + " · " + String(localized: "just now"), ink: DS.confirmInk)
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
        if let paid = noticed.last(where: { $0.at > mark.privateSince }) {
            mark.privateSince = paid.at
            found = Landed(place: paid.place, figure: paid.figure)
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
