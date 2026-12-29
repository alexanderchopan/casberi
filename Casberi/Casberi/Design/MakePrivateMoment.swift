import SwiftUI

/// **MAKING IT PRIVATE HAS A MOMENT.** A page opened by Make private ended as
/// any send does, so the one thing people come to this wallet for felt like
/// paperwork. Now the act shows what it does. Held, the place's own colour
/// spreads over the receipt from the edge by your thumb and the amount goes
/// under dots; let go early and both come back. The page round it never
/// changes: only the receipt is what is being hidden. Once the work starts the
/// place's card comes up from the foot and the colour pours down into it, and
/// the receipt stands in its pocket. Each step done draws it a notch further
/// in, so the wait is seen to pass: the proof made, then the network having
/// it, where it is stamped. It is tucked away once the money really is
/// private. Hold the card and the receipt comes back up as everyone else sees
/// it. If the work stops, the card goes back down and the page is as it was.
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
    /// Where the proof stands, as the amount's line draws it.
    var cover: MovePrivateCover?

    /// The work has begun: past Face ID and the co-signer.
    var under: Bool { phase == .working && (cover?.drawn ?? true) }

    /// How far the receipt has been drawn into the pocket: once for the proof
    /// made, once for the network having it.
    var notch: Int {
        switch phase {
        case .rest: 0
        case .working: cover?.proven == true ? 1 : 0
        case .sent, .inside: 2
        }
    }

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
        cover = steps.first { $0.id == "amount" }?.cover
        self.held = held ?? { Self.held(place) }
    }

    /// The hold's words on every one of its pages.
    static var holdWord: String { String(localized: "Hold to make private") }

    /// The theme whose words read on the place's colour.
    var scheme: ColorScheme { tint.hueInk == .white ? .dark : .light }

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
    /// The card stands where the page did: the page under it is put away.
    @Binding var poured: Bool
    /// The receipt again, in the inks that read on the place's colour.
    @ViewBuilder let echo: () -> Echo

    @Environment(\.accessibilityReduceMotion) private var still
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
    /// The card is up from the foot.
    @State private var risen = false
    @State private var card: CGRect = .zero
    /// What the place held as the hold began: read later, it may already
    /// count what is on its way.
    @State private var before: Double?

    private static var space: String { "makePrivateStage" }
    /// The receipt's air over its title (`MoveReadyPaper`).
    private static var top: CGFloat { DS.Space.s3 }

    /// The place's own colour: what spreads over the receipt and pours into
    /// its card, which is dark as it is on Home.
    private var fill: Color { moment.tint.hue ?? moment.tint.fill }

    var body: some View {
        ZStack(alignment: .top) {
            if stands {
                MakePrivatePocket(moment: moment, title: title, at: at, fill: moment.tint.fill, settled: settled, risen: risen, before: before) { card = $0 }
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
        // Face ID and the co-signer come first: the card waits for the work.
        .onChange(of: moment.under) { _, now in if now { stand() } }
        // Home is under this page: it shows where the money went when you are back.
        .onChange(of: moment.phase.over) { _, over in if over { HoldingsFold.shared.show(.privately) } }
        .onChange(of: moment.phase.over, initial: true) { _, over in hold.madePrivate = over }
        // Held to the end and nothing started: Face ID was put away, or it
        // failed at once. Tacit rests a moment between two of its steps.
        .task(id: Waits(held: hold.held, hides: hold.hides, phase: moment.phase)) {
            guard hold.hides, !hold.held, moment.phase == .rest else { return }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            hold.hides = false
        }
        .onDisappear { hold.hides = false; hold.madePrivate = false }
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
                        .environment(\.cardInk, moment.tint.hueInk)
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
            // The card under it is dark, so the colour sinks into it as the
            // card's words come up; gone in one frame, it was a cut.
            .animation(DS.Motion.swap, value: settled)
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
            if was.over { stands = false; drawn = false; settled = false; risen = false; poured = false; landed = 0; grown = 0; echoes = false }
            // It stopped part way: the card goes back down and the page is as it was.
            else if stands { retreat() }
            // Else it goes back once the hold is done with (`Waits`).
            else if !hold.hides { drain() }
        case .working:
            hold.hides = true
            echoes = true
            if grown < 1 { withAnimation(still ? DS.Motion.swap : DS.Motion.slip) { grown = 1 } }
            if moment.under { stand() }
        case .sent, .inside:
            stand()
        }
    }

    /// The card comes up from the foot and the colour pours down into it.
    private func stand() {
        let over = moment.phase.over
        guard !stands else {
            // Already in its pocket: the amount is seen whole again.
            if over { hold.hides = false }
            return
        }
        stands = true
        // Opened on a move already gone: the card, and nothing to watch.
        guard echoes else { hold.hides = false; settled = true; risen = true; poured = true; return }
        Task { @MainActor in
            // Gone already, the digits come back first, so the amount is seen whole.
            let count = Double(moment.words?.lead.count ?? 0)
            try? await Task.sleep(for: .seconds(still ? 0.3 : over ? count * MovePrivateDots.settle + 0.25 : 0.12))
            drawn = true
            poured = true
            withAnimation(still ? DS.Motion.swap : DS.Motion.slip) {
                landed = 1
                risen = true
                // Nothing travels, so the card fades in as the colour goes.
                if still { settled = true }
            }
            // Timed, not on the animation's end: while the money moves the
            // amount's dots never rest, and the end waited for them, so the
            // card stood with no words on it until the network had it.
            try? await Task.sleep(for: .seconds(Self.pour))
            // Stopped while the colour poured: the card is on its way back down.
            guard stands, risen else { return }
            settled = true
            if moment.phase.over { hold.hides = false }
            // The colour keeps its shape until it has sunk in.
            try? await Task.sleep(for: .seconds(Self.sink))
            // Held again, or put back, meanwhile: that set these itself.
            guard settled, stands else { return }
            echoes = false
            grown = 0
            landed = 0
        }
    }

    /// How long the colour takes to pour into the card: `DS.Motion.slip`'s time.
    private static var pour: Double { 0.42 }
    /// How long it takes to sink in once there: `DS.Motion.swap`'s time and a frame.
    private static var sink: Double { 0.22 }

    private func retreat() {
        withAnimation(still ? DS.Motion.swap : DS.Motion.slip) {
            risen = false
            drawn = false
            settled = false
            poured = false
        } completion: {
            stands = false
            landed = 0
            grown = 0
            echoes = false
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
    /// The colour has drawn in: the card's words come up on it.
    let settled: Bool
    /// The card is up from the foot.
    let risen: Bool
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
    /// How far the receipt goes in at each step done.
    private static let notch: CGFloat = 16
    /// Where the card waits, under the foot.
    private static let below: CGFloat = 360
    /// A card's row and the line under it.
    private static let cardHeight: CGFloat = 112

    private var drop: CGFloat {
        if peeks { return 0 }
        if inside { return openHeight + HomePlaceBand.corner }
        return max(0, openHeight - restHeight) + CGFloat(moment.notch) * Self.notch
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
        // A step done is felt as the receipt goes in.
        .onChange(of: moment.notch) { was, now in if now > was, settled, !inside { DSHaptic.selection() } }
        // How long is left is counted from when the network had it.
        .onChange(of: moment.phase) { _, now in if now == .sent { since = Date() } }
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
        .animation(still ? DS.Motion.swap : DS.Motion.glide, value: moment.notch)
        // Behind the lip, and gone below it.
        .frame(height: openHeight + HomePlaceBand.corner, alignment: .top)
        .clipped()
        .padding(.horizontal, MovePlaceCards.out)
        .accessibilityHidden(!peeks)
    }

    /// As it went: the page's own receipt, down to its dollars.
    private var rest: some View {
        face(title: title, at: at, words: moment.words, cover: moment.cover)
            // The page's own figure is the one felt.
            .environment(\.moveEcho, true)
            .overlay(alignment: .topTrailing) {
                if settled, moment.phase.over { MoveSlipStamp(word: String(localized: "Sent")).padding(.top, DS.Space.s6 + DS.Space.s3) }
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

    private func face(title: String, at: Date?, words: MoveSlipWords?, cover: MovePrivateCover? = nil) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            MoveSlipTitle(title: title, at: at)
            MoveSlipFigure(from: moment.from, to: .init(mark: MoveRowMark(network: moment.place.mark)), words: words, cover: cover)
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
                            : proving ? String(localized: "Making the proof")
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
        // Home knows it for the place's own card, and takes it to its seat.
        .background { TravelMark(kind: .card, name: moment.place == .starfish ? FeedScreen.homeTacitPlace : moment.place.rawValue) }
        // Where it stands once it is up, wherever it is now.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(MakePrivatePocketSpace.name)) } action: {
            if !gives { placed($0.offsetBy(dx: 0, dy: risen ? 0 : -Self.below)) }
        }
        .offset(y: (gives ? Self.dip : 0) + (risen ? 0 : Self.below))
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Shows what everyone else sees"))
    }

    /// The proof is being made, as the amount's line says it.
    private var proving: Bool { moment.phase == .working && moment.cover?.working == true && moment.cover?.proven != true }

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
        withAnimation(DS.Motion.tuck) { inside = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(340))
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
