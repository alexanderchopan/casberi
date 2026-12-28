import SwiftUI

/// **MAKING IT PRIVATE HAS A MOMENT.** A page opened by Make private ended as
/// any send does, so the one thing people come to this wallet for felt like
/// paperwork. Now the act shows what it does. Held, the place's own colour
/// spreads over the receipt from the edge by your thumb and the amount goes
/// under dots; let go early and both come back. The page round it never
/// changes: only the receipt is what is being hidden. While the money moves
/// it stays that colour. Then it becomes the place's card and the receipt stands half in its
/// pocket, and drops in once the money really is private. Hold the card and
/// the receipt comes back up as everyone else sees it.
///
/// It never says a deposit is hidden: the amount, who sent it and where it
/// went are public at every one of these places, and that last receipt is
/// where Casberi says so.
struct MakePrivateMoment {
    enum Phase: Equatable {
        /// Not going: ready, or it failed or stopped.
        case rest
        /// Held, and under way.
        case working
        /// The network has it; the place does not count it as private yet.
        case sent
        /// The place counts it as private.
        case inside

        var over: Bool { self == .sent || self == .inside }
    }

    let place: PrivatePlaces.Place
    let symbol: String
    /// The two marks and the figure, as the page's receipt draws them.
    let from: MoveSlipMark
    let words: MoveSlipWords?
    let phase: Phase
    /// The account the public chain shows it came from.
    var sender: String?
    /// What the public chain shows left, where that is not the amount typed.
    var shown: MoveSlipWords?
    /// It went and the place turned it down: what the card says in place of
    /// how long is left.
    var stopped: String?
    /// What the place holds in dollars; nil is not known.
    var held: @MainActor () -> Double?

    var tint: HomePlaceBand.Tint {
        let own: HomePlaceBand.Tint? = switch place {
        case .aztec: HomePlaceBand.tint(FeedScreen.homeAztecPlace)
        case .pools: HomePlaceBand.tint(FeedScreen.homePoolsPlace)
        case .railgun: HomePlaceBand.tint(FeedScreen.homeRailgunPlace)
        case .tacit: HomePlaceBand.tint(FeedScreen.homeTacitPlace)
        case .starfish: HomePlaceBand.starfish
        }
        return own ?? HomePlaceBand.group
    }

    /// A page's moment, read off the steps its receipt is drawn from.
    @MainActor init(place: PrivatePlaces.Place, symbol: String, steps: [MoveDeckStep], phase: Phase,
                    sender: String?, shown: MoveSlipWords? = nil, stopped: String? = nil, held: (@MainActor () -> Double?)? = nil) {
        self.place = place
        self.symbol = symbol
        self.phase = phase
        self.sender = sender
        self.shown = shown
        self.stopped = stopped
        from = .init(mark: steps.first { $0.id == "token" }?.mark)
        words = steps.first { $0.id == "amount" }?.slip
        self.held = held ?? { Self.held(place) }
    }

    /// The hold's words on every one of its pages.
    static var holdWord: String { String(localized: "Hold to make private") }

    /// The theme whose words read on the place's colour.
    var scheme: ColorScheme { tint.ink == .white ? .dark : .light }

    /// What a place holds in dollars, as Make private's cards say it.
    @MainActor static func held(_ place: PrivatePlaces.Place) -> Double? {
        let starfish = TacitStarfish.shared.held.compactMap { TacitStarfish.shared.usd($0) }.reduce(0, +)
        func total(_ id: String) -> Double? { FeedScreen.privatePlaces.first { $0.id == id }.flatMap(\.usd) }
        return switch place {
        case .aztec: total(FeedScreen.homeAztecPlace)
        case .pools: total(FeedScreen.homePoolsPlace)
        case .railgun: total(FeedScreen.homeRailgunPlace)
        case .tacit: total(FeedScreen.homeTacitPlace).map { max(0, $0 - starfish) }
        case .starfish: starfish
        }
    }
}

extension EnvironmentValues {
    /// The figure goes under dots while the act is held (`MovePrivateDots`).
    @Entry var moveHoldHides = false
    /// A second drawing of the page, on the place's colour: it is only seen,
    /// so it neither ticks in the hand nor speaks.
    @Entry var moveEcho = false
}

/// The colour's own edge: a circle grown over the receipt from the edge by
/// the thumb, then the receipt drawn in to the place's card.
struct MakePrivateFloodShape: Shape {
    /// 0 nothing, 1 the whole receipt.
    var grown: CGFloat
    /// 0 the receipt, 1 the card.
    var landed: CGFloat
    /// How tall the receipt is.
    var tall: CGFloat
    let from: CGPoint
    let card: CGRect

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { .init(.init(grown, landed), tall) }
        set { grown = newValue.first.first; landed = newValue.first.second; tall = newValue.second }
    }

    func path(in whole: CGRect) -> Path {
        // The frame leaves the card's wider sides their room.
        let rect = CGRect(x: whole.minX + MovePlaceCards.out, y: whole.minY, width: whole.width - MovePlaceCards.out * 2, height: tall)
        guard landed <= 0 || card.isEmpty else {
            func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * landed }
            let now = CGRect(x: lerp(rect.minX, card.minX), y: lerp(rect.minY, card.minY),
                             width: max(0, lerp(rect.width, card.width)), height: max(0, lerp(rect.height, card.height)))
            return Path(roundedRect: now, cornerRadius: HomePlaceBand.corner * min(1, landed), style: .continuous)
        }
        guard grown > 0 else { return Path() }
        let paper = MoveSlipEdge(torn: true).path(in: rect)
        guard grown < 1 else { return paper }
        let far = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                   CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
            .map { hypot($0.x - from.x, $0.y - from.y) }.max() ?? 0
        // Slow under the thumb, then quick: the first of it is seen to start
        // where you press.
        let r = grown * grown * far
        return paper.intersection(Path(ellipseIn: CGRect(x: from.x - r, y: from.y - r, width: r * 2, height: r * 2)))
    }
}

/// What a Make private page draws over itself, under its foot: the colour, and
/// once the money has gone, the card with the receipt in its pocket.
struct MakePrivateStage<Echo: View>: View {
    let moment: MakePrivateMoment
    let title: String
    let at: Date?
    /// Where the receipt's words end; 0 is a receipt as tall as the page.
    let end: CGFloat
    /// The receipt again, in the inks that read on the place's colour.
    @ViewBuilder let echo: () -> Echo

    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.colorScheme) private var scheme
    private var hold: MoveHoldState { .shared }

    @State private var grown: CGFloat = 0
    @State private var landed: CGFloat = 0
    /// The page's second drawing is up.
    @State private var echoes = false
    /// The card stands.
    @State private var stands = false
    /// The colour is on its way in to the card.
    @State private var drawn = false
    /// The colour has drawn in and the card is all that is left of it.
    @State private var settled = false
    @State private var card: CGRect = .zero
    /// What the place held as the hold began: read later, it may already
    /// count what is on its way.
    @State private var before: Double?

    private static var space: String { "makePrivateStage" }
    /// The receipt's air over its title (`MoveReadyPaper`).
    private static var top: CGFloat { DS.Space.s3 }

    private var fill: Color { scheme == .light ? moment.tint.onLight ?? moment.tint.fill : moment.tint.fill }

    var body: some View {
        ZStack(alignment: .top) {
            if stands {
                MakePrivatePocket(moment: moment, title: title, at: at, fill: fill, settled: settled, before: before) { card = $0 }
                    // Behind the colour until it moves, so none of its paper
                    // shows round the receipt.
                    .opacity(drawn || settled ? 1 : 0)
            }
            flood
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .coordinateSpace(.named(MakePrivatePocketSpace.name))
        .onChange(of: hold.hides) { _, on in
            if on { spread() } else if moment.phase == .rest { drain() }
        }
        .onChange(of: moment.phase, initial: true) { was, now in follow(was, now) }
        // Held to the end and nothing started: Face ID was put away, or it
        // failed at once. Tacit rests a moment between two of its steps.
        .task(id: Waits(held: hold.held, hides: hold.hides, phase: moment.phase)) {
            guard hold.hides, !hold.held, moment.phase == .rest else { return }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            hold.hides = false
        }
        .onDisappear { hold.hides = false }
    }

    private struct Waits: Equatable { let held: Bool; let hides: Bool; let phase: MakePrivateMoment.Phase }

    private var flood: some View {
        let top = Self.top
        return GeometryReader { geo in
            let ground = geo.frame(in: .global)
            let tall = end > 0 ? end + top + DS.Space.s1 + MoveReceiptTornEdge.depth : geo.size.height + top
            // The thumb is under the receipt: the colour starts at the edge
            // nearest it.
            let x = hold.at.map { $0.x - ground.minX } ?? geo.size.width * 0.6
            let y = hold.at.map { $0.y - ground.minY + top } ?? tall
            let from = CGPoint(x: min(max(0, x), geo.size.width) + MovePlaceCards.out, y: min(max(0, y), tall))
            ZStack(alignment: .top) {
                Rectangle().fill(fill)
                if echoes {
                    echo()
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .environment(\.colorScheme, moment.scheme)
                        .environment(\.cardInk, moment.tint.ink)
                        .environment(\.moveEcho, true)
                        .opacity(landed > 0 ? 0 : 1)
                        .padding(.top, top)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height + top, alignment: .top)
            // The card may stand wider and lower than the receipt.
            .padding(.horizontal, MovePlaceCards.out)
            .background(fill)
            .clipShape(MakePrivateFloodShape(grown: still ? 1 : grown, landed: still ? 0 : landed, tall: tall, from: from,
                                             card: card.offsetBy(dx: MovePlaceCards.out, dy: top)))
            // Reduce Motion: the colour comes and goes, and nothing travels.
            .opacity(settled ? 0 : still ? (landed > 0 ? 0 : grown) : 1)
            .offset(x: -MovePlaceCards.out, y: -top)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The hold: at its own pace, from under the thumb.
    private func spread() {
        before = moment.held()
        echoes = true
        settled = false
        landed = 0
        // Reduce Motion waits for the hold to have acted.
        guard !still, hold.held else { return }
        withAnimation(DS.Motion.progress(MoveDeck.privateHold)) { grown = 1 }
    }

    /// Let go, or it did not go: the colour goes back to where it came from.
    private func drain() {
        withAnimation(still ? DS.Motion.swap : DS.Motion.slip) { grown = 0 } completion: {
            if !hold.hides { echoes = false }
        }
    }

    private func follow(_ was: MakePrivateMoment.Phase, _ now: MakePrivateMoment.Phase) {
        switch now {
        case .rest:
            if was.over { stands = false; drawn = false; settled = false; landed = 0; grown = 0; echoes = false }
            // Else it goes back once the hold is done with (`Waits`).
            else if !hold.hides { drain() }
        case .working:
            hold.hides = true
            echoes = true
            guard grown < 1 else { return }
            withAnimation(still ? DS.Motion.swap : DS.Motion.slip) { grown = 1 }
        case .sent, .inside:
            guard !stands else { return }
            stands = true
            // Opened on a move already gone: the card, and nothing to watch.
            guard echoes else { hold.hides = false; settled = true; return }
            Task { @MainActor in
                // The digits come back first, so the amount is seen whole.
                let count = Double(moment.words?.lead.count ?? 0)
                try? await Task.sleep(for: .seconds(still ? 0.3 : count * MovePrivateDots.settle + 0.25))
                drawn = true
                withAnimation(still ? DS.Motion.swap : DS.Motion.slip) {
                    landed = 1
                    // Nothing travels, so the card fades in as the colour goes.
                    if still { settled = true }
                } completion: {
                    settled = true
                    echoes = false
                    grown = 0
                    landed = 0
                    hold.hides = false
                }
            }
        }
    }
}

enum MakePrivatePocketSpace { static let name = "makePrivateStage" }

/// The place's card with the receipt in its pocket.
private struct MakePrivatePocket: View {
    let moment: MakePrivateMoment
    let title: String
    let at: Date?
    let fill: Color
    /// The colour has drawn in: the stamp can come down.
    let settled: Bool
    /// What the place held before this; nil is not known.
    let before: Double?
    let placed: (CGRect) -> Void

    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var scenePhase
    /// The receipt has gone all the way in.
    @State private var inside = false
    /// The pocket's mouth has shut over it.
    @State private var shut = false
    /// The card gives under what drops into it.
    @State private var gives = false
    /// Held: the receipt is up, as everyone else sees it.
    @State private var peeks = false
    @State private var restHeight: CGFloat = 0
    @State private var openHeight: CGFloat = 0
    /// When the network had it, for how long is left.
    @State private var since = Date()

    /// How much of the pocket's back shows over its lip while it is open.
    private static let mouth: CGFloat = 12
    private static let dip: CGFloat = 7
    /// A card's row and the line under it.
    private static let cardHeight: CGFloat = 112

    private var drop: CGFloat {
        peeks ? 0 : inside ? openHeight + HomePlaceBand.corner : max(0, openHeight - restHeight)
    }

    var body: some View {
        VStack(spacing: 0) {
            lip
                .padding(.top, openHeight)
                .background(alignment: .top) { paper }
                .background(alignment: .top) { back }
            Spacer(minLength: MoveDeck.footHeight)
        }
        .padding(.horizontal, -MovePlaceCards.out)
        // Seen, not missed: while you are out of Casberi it waits, and plays
        // when you are back.
        .onChange(of: moment.phase == .inside && scenePhase == .active && settled, initial: true) { _, now in
            if now, !inside { goIn() }
        }
        .sensoryRise(peeks)
    }

    // MARK: The receipt

    private var paper: some View {
        ZStack(alignment: .top) {
            rest.opacity(peeks ? 0 : 1)
            open.opacity(peeks ? 1 : 0)
        }
        .frame(maxWidth: .infinity, minHeight: openHeight + HomePlaceBand.corner, alignment: .top)
        .background {
            MoveSlipEdge(torn: false).fill(DS.receiptPaper)
                .cardEdge(outline: MoveSlipEdge(torn: false))
        }
        .geometryGroup()
        .offset(y: drop)
        // Behind the lip, and gone below it.
        .frame(height: openHeight + HomePlaceBand.corner, alignment: .top)
        .clipped()
        .padding(.horizontal, MovePlaceCards.out)
        .accessibilityHidden(!peeks)
    }

    /// As it went: the page's own receipt, down to its dollars.
    private var rest: some View {
        face(title: title, at: at, words: moment.words)
            .overlay(alignment: .topTrailing) {
                if settled { MoveSlipStamp(word: String(localized: "Sent")).padding(.top, DS.Space.s6 + DS.Space.s3) }
            }
            .padding(.bottom, DS.Space.s3)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { restHeight = $0 }
            .padding(.horizontal, DSBubble.outset)
    }

    /// As everyone else sees it: what went, from whom and to where, and what
    /// they cannot see under dots.
    private var open: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            face(title: String(localized: "What everyone else sees"), at: nil, words: moment.shown ?? moment.words)
            VStack(alignment: .leading, spacing: 0) {
                if let sender = moment.sender { MoveSlipLine(name: String(localized: "From"), value: AddressTail.short(sender)) }
                MoveSlipLine(name: String(localized: "To"), value: moment.place.name)
                hidden(String(localized: "Your balance"))
                hidden(String(localized: "What you do next"))
            }
        }
        .padding(.bottom, DS.Space.s3)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { openHeight = $0 }
        .padding(.horizontal, DSBubble.outset)
    }

    private func hidden(_ name: String) -> some View {
        MoveSlipLine(name: name, value: "•••••")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityValue(Text("Hidden"))
    }

    private func face(title: String, at: Date?, words: MoveSlipWords?) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            MoveSlipTitle(title: title, at: at)
            MoveSlipFigure(from: moment.from, to: .init(mark: MoveRowMark(network: moment.place.mark)), words: words)
        }
        .padding(.top, DS.Space.s3)
    }

    // MARK: The card

    private var shape: UnevenRoundedRectangle { HomePlaceBand.shape(last: true) }

    /// The pocket's inside, a shade darker, over the lip while it is open.
    private var back: some View {
        shape.fill(fill)
            .overlay { shape.fill(.black.opacity(0.32)) }
            .frame(height: Self.cardHeight / 2)
            .offset(y: openHeight - (shut && !peeks ? 0 : Self.mouth))
            .opacity(settled ? 1 : 0)
            .animation(DS.Motion.swap, value: settled)
            .accessibilityHidden(true)
    }

    private var lip: some View {
        Button {
            // A finger holds it; a tap is VoiceOver's and Switch Control's.
            if DSHold.twoTaps { peek(!peeks) }
        } label: {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                HStack(spacing: DS.Space.s4) {
                    DSPlaceMark(mark: moment.place.mark)
                    Text(verbatim: moment.place.name).dsText(.heading20).fontWeight(.medium)
                        .foregroundStyle(moment.tint.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: DS.Space.s2)
                    if let figure {
                        Text(verbatim: figure).dsText(.heading20).fontWeight(.medium).monospacedDigit()
                            .foregroundStyle(moment.tint.ink)
                            .contentTransition(.numericText())
                    }
                }
                HStack(spacing: DS.Space.s2) {
                    TimelineView(.everyMinute) { now in
                        Text(verbatim: moment.stopped ?? (inside ? String(localized: "Private")
                            : PrivatePlaces.wait(moment.place, symbol: moment.symbol, waited: now.date.timeIntervalSince(since))))
                            .dsText(.label15)
                            .foregroundStyle(moment.tint.ink.opacity(0.8))
                            .contentTransition(.opacity)
                    }
                    Spacer(minLength: DS.Space.s2)
                    // What a hold shows is something to see.
                    Image(systemName: peeks ? "eye.fill" : "eye").dsGlyph(.caption, weight: .semibold)
                        .foregroundStyle(moment.tint.ink.opacity(0.8))
                        .accessibilityHidden(true)
                }
                .padding(.leading, DS.Mark.row + DS.Space.s4)
            }
            // The card is what the colour became, so it is there at once and
            // its words come up on it.
            .opacity(settled ? 1 : 0)
            .animation(DS.Motion.swap, value: settled)
            .padding(.horizontal, DS.Space.s4)
            .frame(maxWidth: .infinity, minHeight: Self.cardHeight)
            // The lip's shade falls on the paper behind it, never on its words.
            .background {
                shape.fill(fill)
                    .shadow(color: DS.cardShadow, radius: CardThickness.lipShade, x: 0, y: CardThickness.lipRise)
            }
            .cardEdge(shape, brand: true)
            .contentShape(shape)
        }
        .buttonStyle(MakePrivatePeek { peek($0) })
        .geometryGroup()
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(MakePrivatePocketSpace.name)) } action: { if !gives { placed($0) } }
        .offset(y: gives ? Self.dip : 0)
        .opacity(settled ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Shows what everyone else sees"))
    }

    private var figure: String? {
        guard !BalancePrivacy.shared.hidden else { return nil }
        let now = moment.held()
        // Until it is private the card says what was there before: some
        // places count money on its way, and that is not in the pocket yet.
        let usd = inside ? max(now ?? 0, before ?? 0) : before ?? now ?? 0
        return usd >= 0.01 ? WalletValue.exactMoney(usd) : nil
    }

    private func peek(_ up: Bool) {
        guard settled, up != peeks else { return }
        withAnimation(still ? DS.Motion.swap : up ? DS.Motion.folder : DS.Motion.slip) { peeks = up }
        if up { UIAccessibility.post(notification: .layoutChanged, argument: nil) }
    }

    /// It is private: the receipt drops in, the card gives and the pocket
    /// shuts over it.
    private func goIn() {
        // Up in your hand, it goes in when you let it down.
        guard !still else { withAnimation(DS.Motion.swap) { inside = true; shut = true }; return }
        withAnimation(DS.Motion.slip) { inside = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            DSHaptic.card()
            withAnimation(DS.Motion.press) { gives = true; shut = true }
            try? await Task.sleep(for: .milliseconds(130))
            withAnimation(DS.Motion.stamp) { gives = false }
        }
    }
}

/// Pressed and held, the receipt is up; let go, it is down.
private struct MakePrivatePeek: ButtonStyle {
    let up: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, down in if !DSHold.twoTaps { up(down) } }
    }
}

private extension View {
    /// Paper coming up out of the pocket is felt once, going back is not.
    func sensoryRise(_ up: Bool) -> some View {
        onChange(of: up) { _, now in if now { DSHaptic.card() } }
    }
}
