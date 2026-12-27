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
/// Private and Public are slim cards in the same deck (`ReceiveTitleCard`),
/// so the page is one stack from top to foot. A card is ONE view open or
/// shut: its head (mark, name, tail, Copy) never changes, and its rule and
/// its lines are revealed in place (`ReceiveReveal`), so opening one grows
/// that card and every card under it slides down with it on `glide`, in
/// one layout. Nothing crossfades from one face to another.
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
    /// The head's Copy, open or shut (owner, 2026-12-10, "A · Titles are
    /// cards"). Nil draws none: an address the account cannot follow.
    var copy: (() -> Void)? = nil
    /// Copy says Copied, and the tail lights, for as long as it holds.
    var copied = false
    /// The first open of a launch deals the stack: this card rises into its
    /// overlap `deal` × 40 ms after the page shows (spec item 11).
    var deal: Int? = nil
    /// **A CARD'S SHAPE (owner, 2026-12-11: "the public Safe one should be
    /// taller").** At least a credit card's height for the deck's width, its
    /// lines at the top and the rest the card's own colour; Public's.
    var cardShaped = false
    /// **HOME'S OWN CARD (owner, 2026-12-23: Move "almost miraculously
    /// replaces what is on screen").** On Move's screen a place is drawn as
    /// Home's Private draws it (`HomePlaceBand`): its row, its mark, its
    /// corners and its lap, so the four cards stand where Home's stood and
    /// only the amount becomes Copy.
    var home = false
    @ViewBuilder var content: () -> Content

    /// **LIKE CARDS IN A WALLET (owner, 2026-12-10: "the receive cards
    /// should be like actual credit cards so you shouldn't see these curves
    /// at their bottoms"):** the next card lies over twice the corner's
    /// radius and 4pt, so only each card's top corners show; it grows with
    /// the type (spec item 7). `ReceiveDeck.overlap`, one rule for the deck.
    @ScaledMetric(relativeTo: .body) private var scaledOverlap: CGFloat = ReceiveDeck.minOverlap
    private var overlap: CGFloat { home ? HomePlaceBand.corner : max(scaledOverlap, ReceiveDeck.minOverlap) }
    /// Home's row, as `HomeHoldingLine` stands it.
    @ScaledMetric(relativeTo: .title3) private var homePitch: CGFloat = HomeHoldingPitch.line
    /// The page's theme, read before the card sets its own.
    @Environment(\.colorScheme) private var pageScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The page that keeps an opening card in view, when one holds the deck.
    @Environment(\.receiveFollow) private var follow
    /// Dealt: the card lies at its overlap. False for the deal's first frame.
    @State private var dealt: Bool
    /// A finger is on the card: the WHOLE card dips, its colour with its words.
    @State private var pressed = false

    init(id: String, name: String, mark: String, line: String, tail: String? = nil, tint: Color,
         lightPageTint: Color? = nil, light: Bool = false, front: Binding<String>? = nil, first: Bool = true, covered: Bool = true,
         position: (index: Int, count: Int)? = nil, news: ReceiveCardNews? = nil, arrival: ReceiveCardNews? = nil,
         address: String? = nil, copy: (() -> Void)? = nil, copied: Bool = false, deal: Int? = nil,
         cardShaped: Bool = false, home: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.id = id; self.name = name; self.mark = mark; self.line = line; self.tail = tail
        self.tint = tint; self.lightPageTint = lightPageTint; self.light = light; self.front = front
        self.first = first; self.covered = covered; self.position = position; self.news = news; self.arrival = arrival
        self.address = address; self.copy = copy; self.copied = copied; self.deal = deal; self.cardShaped = cardShaped; self.home = home; self.content = content
        _dealt = State(initialValue: deal == nil)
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
        withAnimation(reduceMotion ? nil : ReceiveDeck.open) { front?.wrappedValue = open ? "" : id }
        DSHaptic.card()
    }

    private var fill: Color { pageScheme == .light ? (lightPageTint ?? tint) : tint }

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
                                : spoken(open ? nil : news?.words ?? line))
            .accessibilityHint(shuts ? Text("Hides its lines") : open ? Text(verbatim: "") : Text("Shows its lines"))
            // Copy stands over the head, outside the card's own press, so
            // opening a card never copies. Copy opens it too.
            .overlay(alignment: .topTrailing) {
                if copy != nil {
                    copyButton
                        .frame(height: home ? homePitch : headHeight)
                        // Public's head already copies, and says so.
                        .accessibilityHidden(front == nil)
                }
            }
            ReceiveReveal(shown: open ? 1 : 0) {
                VStack(alignment: .leading, spacing: 0) {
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
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { follow?.lines[id] = $0 }
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, home ? 0 : DS.Space.s2)
        // Room for the next card to lie over this one's foot, only where
        // one does (design pass D27). Home's last runs on to its foot.
        .padding(.bottom, covered ? overlap : home ? HomePlaceBand.run : 0)
        .frame(maxWidth: .infinity, minHeight: cardShaped ? ReceiveDeck.cardHeight : nil, alignment: .topLeading)
        // Home's cards are cut from a filled rectangle; drawn the same
        // way here, their corners match Home's to the pixel.
        .background { if home { Rectangle().fill(fill) } else { shape.fill(fill) } }
        .clipShape(home ? AnyShape(HomePlaceBand.shape(last: !covered)) : AnyShape(Rectangle().inset(by: -1000)))
        .cardEdge(HomePlaceBand.shape(last: !covered), brand: true, on: home)
        .cardEdge(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous), brand: true, on: !home)
        .scaleEffect(pressed && acts ? 0.97 : 1)
        .animation(DS.Motion.press, value: pressed)
        .contentShape(shape)
        // An open card's lines shut it too, and Public's copy; a Copy or a
        // field on them keeps its own tap.
        .gesture(TapGesture().onEnded { dip(); act() }, including: open && acts ? .all : .subviews)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(front != nil && open ? .isSelected : [])
        .contextMenu { if address != nil || copy != nil { menu } }
        .environment(\.colorScheme, light ? .light : .dark)
        .environment(\.receiveOnCard, true)
        // Outside the card's own scheme: a bright card reads as light for its
        // ink, and took the light page's paler shade with it, so these stood
        // flatter than the same cards on Home.
        .cardShade()
        // As drawn, before its overlap; its foot is where the next card lies
        // over it.
        .onGeometryChange(for: CGRect.self) { geo in
            var frame = geo.frame(in: .named(ReceiveFollow.space))
            if covered { frame.size.height -= overlap }
            return frame
        } action: { follow?.moved(id, to: $0) }
        .padding(.top, first ? 0 : -overlap)
        // Dealt, a card rises the last of the way into place as it lands.
        .offset(y: dealt ? 0 : ReceiveDeck.dealRise)
        .onAppear {
            guard let deal, !dealt else { return }
            withAnimation(ReceiveDeck.open.delay(Double(deal) * ReceiveDeck.dealStep)) { dealt = true }
        }
    }

    private var shape: AnyShape {
        home ? AnyShape(HomePlaceBand.shape(last: !covered))
            : AnyShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
    }

    /// The head is the whole shut card: a name beside its mark, with air, so five places stand over the balance on one screen.
    @ScaledMetric(relativeTo: .body) private var headHeight: CGFloat = 40

    /// Mark, name, what it takes, and room for Copy: the same row open or
    /// shut, so nothing in it moves when the card opens. Where Copy has just
    /// copied, the line leads with the address's end, to check it by.
    @ViewBuilder private var head: some View {
        if home {
            // **HOME'S OWN ROW (owner, 2026-12-23: "they need to be exactly
            // perfect").** The very view Home draws a place with, so the
            // mark and the name cannot stand a pixel apart from Home's.
            HStack(spacing: 0) {
                HomeHoldingLine(name: name, nameInk: DS.textPrimary, fact: said.isEmpty ? nil : said,
                                factInk: DS.textPrimary.opacity(0.6), act: nil) {
                    AssetMark(name: name, size: DS.Mark.row)
                }
                if copy != nil { copyWord.hidden() }
            }
        } else {
            deckHead
        }
    }

    private var deckHead: some View {
        HStack(spacing: DS.Space.s3) {
            ReceiveMark(image: mark, side: ReceiveMark.cardSide)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name)
                    .dsText(ReceivePlace<EmptyView>.nameRung)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                    .minimumScaleFactor(0.75)
                if !said.isEmpty {
                    // Wraps, never cut short (owner, 2026-12-24: "no truncation please").
                    Text(verbatim: said)
                        .dsText(.label15).monospacedDigit()
                        .foregroundStyle(!open && copy != nil ? news?.ink ?? DS.textSecondary : DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            Spacer(minLength: 0)
            if copy != nil { copyWord.hidden() }
        }
        .frame(minHeight: headHeight)
        .padding(.bottom, DS.Space.s2)
    }

    /// **A CARD AT REST IS ITS NAME (owner, 2026-12-15: "that's what opening
    /// the card is for").** Its rule is said on the open card, and leads with
    /// the address's end while Copied stands. News (money being checked)
    /// shows on a shut one. VoiceOver always hears the rule (`spoken`).
    private var said: String {
        // Nothing to copy: the line is why.
        guard open || copy == nil else { return news?.words ?? "" }
        return [copied ? tail : nil, line].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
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
            .padding(.vertical, home ? 0 : DS.Space.s1)
            .frame(minHeight: home ? HomePlaceBand.chip : 36)
            .keyInside(corner: home ? DS.Radius.inner : 16)
    }

    private var copyButton: some View {
        // **COPY OPENS THE CARD (owner, 2026-12-15: "copy could open the
        // cards").** What you need to know about an address is on the card as
        // you copy it: who can pay it, where, and its end to check by.
        Button {
            copy?()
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
            Button { copy() } label: { Label("Copy", systemImage: "doc.on.doc") }
                .buttonStyle(RowPress())
        }
        if let address {
            ShareLink(item: address) { Label("Share", systemImage: "square.and.arrow.up") }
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

/// A black card's head: its name, and what you have there in grey at the end.
struct ReceiveTitleLine: View {
    let title: String
    var figure: Double? = nil
    /// Said in the figure's place while a token is carried here: under it,
    /// it grew the card and moved both pockets beneath the finger.
    var cue: ReceiveCardNews? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
            Text(verbatim: title)
                .dsText(.heading24)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1)
                // Never shrunk: measured mid-deal, Private drew a size
                // under Public.
                .fixedSize()
            Spacer(minLength: 0)
            if let cue {
                Text(verbatim: cue.words)
                    .dsText(.heading20)
                    .foregroundStyle(cue.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            } else if let figure {
                Text(verbatim: WalletValue.exactMoney(figure))
                    .dsText(.heading20).monospacedDigit()
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    // A move between the pockets rolls it (`PocketMove`).
                    .contentTransition(.numericText(value: figure))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// **A SECTION'S NAME IS ITS POCKET'S FRONT (owner, 2026-12-17: "pocket
/// holds the whole group … very clear").** Over 2026-12-10's title cards,
/// which headed each group: as words the last place lay uncovered and read
/// as a capsule, and as a card in front Private read as Tacit's alone. The
/// places stand up out of one grey pocket (`ReceivePocket`), and its front,
/// the group's name and total, lies over the last place's foot, so every
/// place keeps its card's shape. The word in the section rung (`heading24`).
struct ReceiveTitleCard: View {
    let title: String
    /// What you have there, as Home heads it (owner, 2026-12-15). Nil where
    /// nothing is read, or balances are hidden.
    var figure: Double? = nil
    var deal: Int? = nil
    /// A verb on the pocket's front, under its name, pink as Move's own.
    var act: (word: String, run: () -> Void)? = nil
    /// What stands at the verb's end: Public's tokens (`PocketTokens`).
    var beside: AnyView? = nil
    /// What just came in from the other pocket (`PocketMove`).
    var news: ReceiveCardNews? = nil
    /// Said in the figure's place (`ReceiveTitleLine.cue`).
    var cue: ReceiveCardNews? = nil
    /// The pocket shut, with no place in it: the front stands alone, over no
    /// card's foot, its top corners the pocket's.
    var alone = false
    @ScaledMetric(relativeTo: .body) private var scaledOverlap: CGFloat = ReceiveDeck.minOverlap
    private var overlap: CGFloat { max(scaledOverlap, ReceiveDeck.minOverlap) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var dealt: Bool

    init(_ title: String, figure: Double? = nil, deal: Int? = nil, act: (word: String, run: () -> Void)? = nil,
         beside: AnyView? = nil, news: ReceiveCardNews? = nil, cue: ReceiveCardNews? = nil, alone: Bool = false) {
        self.title = title; self.figure = figure; self.deal = deal; self.act = act; self.beside = beside; self.news = news; self.cue = cue; self.alone = alone
        _dealt = State(initialValue: deal == nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReceiveTitleLine(title: title, figure: figure, cue: cue)
                // The card's own tap made its title a button. On the whole card
                // this took the trait off its real buttons too.
                .accessibilityRemoveTraits(.isButton)
            if let news {
                Text(verbatim: news.words)
                    .dsText(.label15).monospacedDigit()
                    .foregroundStyle(news.ink)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .contentTransition(.opacity)
                    .transition(.opacity)
                    .accessibilityRemoveTraits(.isButton)
            }
            if let act {
                // Side by side, or the tokens under the verb at a large type.
                let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: DS.Space.s2))
                row {
                    Button(action: act.run) {
                        Text(verbatim: act.word)
                            .dsText(.body20).fontWeight(.semibold)
                            .foregroundStyle(DS.moveInk)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    beside
                }
            }
        }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, DS.Space.s3)
            .padding(.bottom, DS.Space.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The pocket's own front: its width, its grey, its foot's corners.
            .padding(.horizontal, ReceivePocketShape.lip)
            .background {
                UnevenRoundedRectangle(cornerRadii: .init(topLeading: alone ? ReceivePocketShape.radius : 0,
                                                          bottomLeading: ReceivePocketShape.radius, bottomTrailing: ReceivePocketShape.radius,
                                                          topTrailing: alone ? ReceivePocketShape.radius : 0),
                                       style: .continuous).fill(ReceiveCardTint.title)
            }
            .padding(.horizontal, -ReceivePocketShape.lip)
            .environment(\.colorScheme, .dark)
            // Its own taps stop here: the card it lies over runs on beneath
            // it, and would have shut.
            .contentShape(Rectangle())
            .gesture(TapGesture())
            // In front of its last place, over that card's foot.
            .padding(.top, alone ? -ReceivePocketShape.lip : -overlap)
            .offset(y: dealt ? 0 : ReceiveDeck.dealRise)
            .onAppear {
                guard let deal, !dealt else { return }
                // Never dealt under Reduce Motion (spec item 11): it lies at its overlap.
                if reduceMotion { dealt = true; return }
                withAnimation(ReceiveDeck.open.delay(Double(deal) * ReceiveDeck.dealStep)) { dealt = true }
            }
    }
}

enum ReceivePocketShape {
    /// The grey showing either side of the cards and above the first.
    static var lip: CGFloat { DS.Space.s2 }
    static var radius: CGFloat { DS.Radius.card + lip }
}

/// The grey pocket a group's places stand in, its front the group's
/// `ReceiveTitleCard` (owner, 2026-12-17).
struct ReceivePocket<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.horizontal, ReceivePocketShape.lip)
            .padding(.top, ReceivePocketShape.lip)
            .background {
                RoundedRectangle(cornerRadius: ReceivePocketShape.radius, style: .continuous).fill(ReceiveCardTint.title)
            }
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
    /// The page's height: a deck shorter than it sits at the foot, on the
    /// card in front of it, and grows upward (Move's screen). Nil: the page
    /// starts at its top.
    let seat: CGFloat?
    /// A tap or a pull on the empty page above a seated deck.
    let ground: (() -> Void)?
    /// The deck stands at the page's top, where Home's card stood, and the
    /// empty page is under it.
    var top = false
    private let content: Content
    @State private var position = ScrollPosition()
    @State private var follow = ReceiveFollow()

    init(front: String?, seat: CGFloat? = nil, ground: (() -> Void)? = nil, top: Bool = false, @ViewBuilder content: () -> Content) {
        self.front = front
        self.seat = seat
        self.ground = ground
        self.top = top
        self.content = content()
    }

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { follow.height = $0 }
                .frame(minHeight: seat, alignment: top ? .top : .bottom)
                .background {
                    if let ground {
                        Color.clear.contentShape(Rectangle())
                            .gesture(TapGesture().onEnded { ground() })
                            .accessibilityHidden(true)
                    }
                }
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
        .onChange(of: seat, initial: true) { _, now in follow.seated = now != nil && !top }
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
    /// The deck's own height, and whether it sits at the page's foot.
    var height: CGFloat = 0
    var seated = false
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
        // A seated deck grows into the empty page above it first.
        let lift = seated ? max(0, visible - height) - max(0, visible - height - grows + growth(old)) : 0
        let top = card.minY - (above ? growth(old) : 0) - lift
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
    /// Twice the corner's radius and 4pt: at one radius the card above still
    /// curved inside the next one's top corner (measured on the iPhone 17,
    /// 2026-12-10).
    static let minOverlap: CGFloat = DS.Radius.card * 2 + DS.Space.s1
    /// **HOW A CARD MOVES (owner, 2026-12-11: "on the receive cards the
    /// movement could be better").** `glide` (0.28 s, no give) snapped a card
    /// open like a list row; a card in a wallet has weight, so it opens and
    /// deals on a slower spring. **NO BOUNCE ALL THE SAME
    /// (owner, 2026-12-14: "the way the cards move isn't quite great"):** a
    /// reveal stops at its lines' full height, so a spring that overshoots
    /// hit that stop at speed and the deck halted dead. This one arrives.
    static let open = Animation.smooth(duration: 0.42)
    /// How far below its place a dealt card starts: it rises the last of the
    /// way, `dealStep` after the card before it. **NEVER FROM OUT OF SIGHT
    /// (owner, 2026-12-22: "things land jittery or rolling"; "keep, but
    /// tidier"):** Move's cards rose 640pt from behind its verbs and left the
    /// pockets standing as empty grey blocks. A card is drawn in its pocket
    /// from the first frame and only settles.
    static let dealRise: CGFloat = 24
    static let dealStep: Double = 0.03
    /// A credit card's proportion (85.6 × 54 mm) at the phone's deck width.
    static let cardHeight: CGFloat = 216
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

/// A card's colour, from its place's own mark. Fixed in both themes: the
/// card sets its words' theme itself (`light`).
enum ReceiveCardTint {
    /// **EVERY PLACE IN ITS OWN BRAND'S COLOUR (owner, 2026-12-15: "those are
    /// the actual colors").** Aztec's lime is its brand page's
    /// (aztec.network/brand); it was a purple of nobody's. Tacit's orange and
    /// Safe's green are their marks' own.
    static let aztec = Color(hex: "#c8fa00")
    static let pools = Color(hex: "#f2f1ec")
    /// Privacy Pools on the light theme's page: `pools` stood within a step
    /// of the page's `#f2f2f7` and lost its edge (spec item 6). Grey words
    /// (`#3c3c43d6`) still read at about 5.6:1 on it.
    static let poolsOnLight = Color(hex: "#e6e3d8")
    /// One grey on Home and in Move (owner, 2026-12-23), light enough to be
    /// a card on Home's grey; its words are white.
    static let railgun = Color(hex: "#62626c")
    static let tacit = Color(hex: "#f7931a")
    /// Tacit's second chain (Starfish) has no colour of its own: a step
    /// deeper than Tacit's, so the two cards never read as one where they meet.
    static let starfish = Color(hex: "#d97a0c")
    static let account = Color(hex: "#12ff80")
    /// Where money earns in the open: Aave's and Olla's marks' own.
    static let aave = Color(hex: "#9c9afc")
    static let olla = Color(hex: "#ffa8ef")
    /// Private's, Public's and Move's cards: the quiet bubble's grey
    /// (`DSBubble.quiet`, `#1c1c1e`), a card on the black page and apart from
    /// Railgun's `#62626c`. `SectionPanel.fill`'s `#111113` read as the page.
    static let title = Color(hex: DSGrey.card)
}

/// **THE DECK'S ONE MEMORY (spec 2026-12-10 item 11).** The card you last
/// opened is no longer remembered (owner, 2026-12-10): Public stands open
/// and every private card opens shut, so the page never lands as a wall.
@MainActor
enum ReceiveFront {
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
