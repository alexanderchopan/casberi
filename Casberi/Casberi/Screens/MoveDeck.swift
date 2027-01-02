import SwiftUI

/// **THE DECK.** Move's page is three bands at fixed
/// places: the sentence on the page, the facts under it, and the deck on
/// Home's panel, where the move is changed. The deck leads with the steps as
/// words; under them stands what the step on is asking (its rows, the keys);
/// the foot is the way back and one word, held to act.
enum MoveDeck {
    /// **A MOVE LIST'S ROW IS 48PT (user, 2026-12-09, of Fable's review:
    /// "taller rows in token list, ok"):** a pick of money gets more than
    /// the 44pt floor; Home and Holdings keep the Wallet's 40.
    static let listPitch: CGFloat = 48
    /// A step word's row, and the group words' row under it.
    static let stepsHeight: CGFloat = 52
    /// **THE CARDS HOLD STILL.** Home and Move stand their cards at one
    /// height, and Send's and Swap's lists are those same cards: a step in
    /// from Move, or from From to To, changes the page around the cards,
    /// never the cards. So a page has no big name of its own (the key you
    /// pressed named it, and the hold says it), and its two sides stand
    /// where Move's balance did.
    static let topAir: CGFloat = 29
    /// From and To over a list of cards, never shorter: a side that says less
    /// (nothing picked, no "You get") let the cards rise.
    static let cardsHead: CGFloat = 148
    /// Between them and the cards' word, whose own line has air enough.
    static let cardsGap: CGFloat = 0
    /// The air a private page's list gives up over cards (`MoveReceiptDeck`).
    static let cardsLift: CGFloat = MoveReceipt.gap - cardsGap + DS.Space.s2
    /// On the slip, which carries its name small.
    static let slipAir: CGFloat = DS.Space.s2
    /// A kind's word at the page's top (`MoveDeckKinds`): one touch's height.
    static let kindsHeight: CGFloat = DS.Hit.min
    /// Under the steps' track, before what the step asks (16).
    static let stepsGap: CGFloat = DS.Space.s4
    /// The deck's height under its steps: room for the keys and a top row.
    /// **IT SCALES WITH THE PHONE (user, 2026-11-19: "the bottom tray could
    /// probably be taller … receive for example it should all be visible so
    /// no need to scroll"):** 37% of the screen, never under the 288pt a
    /// small phone keeps for its sentence and facts. One height for every
    /// verb and step, so the panel's edge never moves.
    /// **TALLER WITH THE RECEIPT IN IT (user, 2026-11-19: "should
    /// we make the deck be this high on all the move screens?"):** 45%, the
    /// sentence standing alone above it.
    static var bodyHeight: CGFloat { max(288, (UIScreen.main.bounds.height * 0.45).rounded()) }
    /// One key of the keypad: the keys share what the sums and the fade leave,
    /// so the taller deck's keys are taller too (user, 2026-11-19: "keyboard
    /// looks tiny here").
    /// **64 AT MOST, AT THE BOTTOM (user, 2026-11-19: "number pad
    /// too high"):** the keys stand over the foot, the room above them air.
    static var keyHeight: CGFloat { min(64, max(56, ((bodyHeight - presetHeight - DS.Space.s1 - fade) / 4).rounded(.down))) }
    /// How far a list fades into the foot (user, 2026-11-19: "the rows should
    /// fade into the bottom not have a hard clip").
    static let fade: CGFloat = 32
    /// The foot's row: the back disc and the act's word.
    static var footHeight: CGFloat { stepsHeight + DS.Space.s2 }
    /// **THE LAST ROW CLEARS THE FOOT (user, of 1050's Send: "the private
    /// account token is clipped", "it can't clear the screen below it", "in
    /// for and from the bottom row doesn't clear the screen").** A deck list
    /// scrolls on by the foot and its fade, so at its end the last row
    /// stands above both, whole.
    static var listClearance: CGFloat { footHeight + fade }
    /// The keypad's top row of sums.
    static let presetHeight: CGFloat = 44
    /// A row of a step's list: the Wallet's 40pt pitch (user,
    /// 2026-11-26: "the denser rows are actually more easy to scan").
    static let rowHeight: CGFloat = DSFeed.headHeight + 2 * FeedScreen.rowAir
    /// A field's bar (`moveFieldBar`).
    static let fieldRadius: CGFloat = 12
    /// A row's lead: a mark, a face or a glyph.
    static let lead: CGFloat = 30
    /// Over every section's name in a Move list, the first included:
    /// one step, so sections part evenly.
    static let sectionAir: CGFloat = 24
    /// Under a section's name, before its first row.
    static let headGap: CGFloat = 2
    /// Between a row's lead and its words.
    static let leadGap: CGFloat = 14
    /// How long the act's word is held before it acts.
    static let hold: Double = 0.5
    /// Making money private is held longer: long enough to watch the place's
    /// colour reach you and the amount go under its dots.
    static let privateHold: Double = 1.3
    /// The hold's well (round 3): a finger's height and some.
    static let holdHeight: CGFloat = 52
    /// How far the hold's key goes down under the thumb: a disc's dip.
    static let holdDown: CGFloat = 0.96
    /// The foot's one word: the act, Done, a stage. Not
    /// the sentence's size, which only the flow names.
    /// **20 SINCE THE THREE SIZES:** 30 for the sentence and the
    /// keys, 20 for the steps' act, 17 for everything else.
    static let footRung: DSTextStyle = .heading20
}

/// A step of the deck: its word, whether it is the one open, and its tap.
/// **BACK IS THE QUESTION BEFORE.** The questions a page has asked, in the
/// order it asked them. Back left the page whichever one was open: right while
/// it left for a menu, but the pages rise off Home's own keys now, so one tap
/// too many on Amount threw away who and what. Only what was asked counts: a
/// page opened with its token chosen leaves from its first question.
struct MoveStepTrail<Step: Equatable> {
    private(set) var asked: [Step] = []

    /// A question opened. One asked before is stood on again, not added.
    mutating func opened(_ step: Step?) {
        guard let step else { return }
        if let at = asked.firstIndex(of: step) { asked.removeSubrange((at + 1)...) } else { asked.append(step) }
    }

    /// What Back opens from `step`, or from an answered page (nil).
    func before(_ step: Step?) -> Step? {
        guard let step else { return asked.last }
        guard let at = asked.firstIndex(of: step), at > 0 else { return nil }
        return asked[at - 1]
    }

    mutating func forget() { asked = [] }
}

struct MoveDeckStep: Identifiable {
    let id: String
    let word: String
    var on = false
    /// Its question has an answer: white, where one still
    /// to answer stays grey.
    var answered = false
    /// What answers it, on the receipt's chip; nil asks "Choose".
    var value: String? = nil
    var mark: MoveRowMark? = nil
    /// Aztec's own ink.
    var aztec = false
    /// A glyph in the chip where there is no mark (Aztec's diamond).
    var glyph: String? = nil
    /// A line of its own under this one, with no word: Aztec's rule.
    var note: String? = nil
    /// An × at the line's end that takes it out: a payment Add another
    /// kept.
    var remove: (() -> Void)? = nil
    /// The open amount's unit, at the field's end.
    var accessory: AnyView? = nil
    /// The line under the open amount: what the figure means.
    var fieldNote: (text: String, ink: Color)? = nil
    /// Its answer is fixed (Tacit's one token): drawn as a chip that does
    /// not press, never one whose tap does nothing.
    var fixed = false
    /// What it holds stops the move: amber until changed.
    var warn = false
    /// The amount of a private move under way turns to dots (`MovePrivateDots`).
    var cover: MovePrivateCover? = nil
    /// Who it goes to, as an address: their face leads the side, yours when
    /// it is you (user, 2026-12-08: "this isn't showing the icon for who
    /// i'm sending it to - me"). Drawn only for a 0x address.
    var face: String? = nil
    /// The amount as the slip says it: the token, then its dollars.
    var slip: MoveSlipWords? = nil
    let act: () -> Void
}

/// **THE STEPS AS THE RECEIPT'S LINES, DRAWN AS THE PAD.**
/// A private move's steps: its two sides as the pad's pills, what
/// else it asks as lines under them, and the amount large, the keys under it,
/// as Send, Swap, Buy and Earn draw theirs.
struct MoveReceiptSteps: View {
    let steps: [MoveDeckStep]
    var disabled = false
    @Environment(\.movePaper) private var paper

    var body: some View {
        if paper { slip } else { pad }
    }

    /// A place money is in, not a network it is on.
    static func isPlace(_ name: String) -> Bool { placeMarks[name] != nil || name == "Starfish" }

    /// **READY, THE STEPS ARE THE SLIP'S HEAD:** the two marks, the amount,
    /// then a line an answer, each still a tap from changing.
    private var slip: some View {
        let steps = merged
        let pair = sides(steps)
        let amount = steps.first { $0.id == "amount" }
        let rest = steps.filter { s in !["amount", "token"].contains(s.id) && !pair.contains { $0.id == s.id } }
        let notes = (pair + rest + [amount].compactMap { $0 }).compactMap(\.note)
        return VStack(alignment: .leading, spacing: DS.Space.s3) {
            MoveSlipFigure(from: pair.first.map(slipMark), to: pair.count > 1 ? pair.last.map(slipMark) : nil,
                           words: amount.flatMap { a in a.slip ?? a.value.map { MoveSlipWords(lead: $0) } },
                           warn: amount?.warn == true, cover: amount?.cover,
                           act: amount.flatMap { a in disabled || a.fixed ? nil : a.act })
            VStack(alignment: .leading, spacing: 0) {
                ForEach(pair + rest) { s in
                    MoveSlipLine(name: s.word, value: slipValue(s, amount: amount, several: pair.count > 2),
                                 ink: s.warn ? DS.attentionInk : s.answered ? DS.textPrimary : DS.moveInk,
                                 disabled: disabled || s.fixed, remove: s.remove, act: s.remove == nil ? s.act : nil)
                }
            }
            ForEach(notes, id: \.self) { note in
                Text(verbatim: note).dsText(.label15).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, DSBubble.outset)
    }

    /// Where a side's money is, in words: From names the token and its place.
    private func slipValue(_ s: MoveDeckStep, amount: MoveDeckStep?, several: Bool) -> String {
        guard let value = s.value else { return String(localized: "Choose") }
        if s.id == "from", let token = steps.first(where: { $0.id == "token" })?.value {
            guard let from = self.steps.first(where: { $0.id == "from" })?.value else { return MoveSlipWords.at(token) }
            let symbol = token.components(separatedBy: " · ").first ?? token
            return Self.isPlace(from) ? MoveSlipWords.at(symbol, from) : from
        }
        if s.id == "token" || s.id == "buy" {
            // A swap inside a private place: its badge says where, so do the words.
            let inside = Self.placeMarks.first { $0.value == s.mark?.network }?.key
            return inside.map { MoveSlipWords.at(value, $0) } ?? MoveSlipWords.at(value)
        }
        // One of several payments: each line says its own part of the total.
        if s.id == "to", several, let a = amount?.value { return "\(value) · \(a)" }
        return value
    }

    private func slipMark(_ s: MoveDeckStep) -> MoveSlipMark {
        if let m = s.mark { return .init(mark: m) }
        if let place = s.value.flatMap(Self.placeMark) { return .init(mark: MoveRowMark(network: place)) }
        if let face = Self.face(s.face, slip: true) { return .init(face: face) }
        return .init(glyph: s.glyph)
    }

    @ViewBuilder private var pad: some View {
        let steps = merged
        let pair = sides(steps)
        // A place's own coin with no other answer (Tacit's TAC) is no
        // choice: the amount's unit and the place's mark already say it (user, 2026-12-05: "more
        // options for tac than there should have been").
        let rest = steps.filter { s in s.id != "amount" && !(s.id == "token" && s.fixed && Self.ownCoins.values.contains(s.mark?.token ?? "")) && !pair.contains { $0.id == s.id } }
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            if pair.count >= 2 {
                MovePadWell {
                    ForEach(Array(pair.enumerated()), id: \.element.id) { i, s in
                        let place = s.mark == nil ? s.value.flatMap(Self.placeMark) : nil
                        MovePadSide(word: s.word, text: s.value ?? String(localized: "Choose"),
                                    mark: s.mark ?? place.map { MoveRowMark(network: $0) },
                                    face: s.mark == nil ? Self.face(s.face) : nil,
                                    glyph: s.mark == nil && place == nil ? s.glyph : nil, tone: tone(s),
                                    disabled: disabled || s.fixed,
                                    seat: i == 0 ? .top : i == pair.count - 1 ? .bottom : .middle,
                                    remove: s.remove, action: s.act)
                    }
                }
                ForEach(pair.filter { $0.note != nil }) { s in
                    // In the words' column, under the answer it explains
                    // (Fable's review: at the label's edge it broke the rows).
                    // The pill's words start its plate outset further in (walked
                    // 2026-12-10: "To Aztec, or out to Ethereum" stood 12pt short).
                    MoveFieldNote(text: s.note ?? "", ink: DS.textSecondary, inset: MoveReceipt.listColumn + MovePad.plateOutset)
                }
            }
            ForEach(rest) { s in line(s) }
            // While another step's list is open the list comes straight
            // under the steps, the amount after it is chosen.
            if !steps.contains(where: { $0.on && $0.id != "amount" }),
               let a = steps.first(where: { $0.id == "amount" }) {
                MovePadAmount(text: a.value ?? "0", placeholder: a.value == nil || (a.on && !a.answered),
                              warn: a.warn, typing: a.on, disabled: disabled || a.fixed,
                              unit: a.on ? a.accessory : nil,
                              note: a.on ? a.fieldNote : a.note.map { (text: $0, ink: DS.textSecondary) },
                              cover: a.cover,
                              // One column of leads down the pad ("A2"): the
                              // amount's unit, small in its disc, under From's mark.
                              lead: pair.count >= 2 ? pair.first?.mark ?? steps.first { $0.id == "token" }?.mark : nil,
                              restInset: MovePad.inset, action: a.act)
            }
        }
        .animation(DS.Motion.standard, value: steps.map(\.on))
    }

    /// The move's two sides, From then To: a swap's are what leaves and what
    /// comes back; a send's, where it leaves and who gets it. **A send to
    /// several people keeps the well (2026-12-11, owner, of Railgun's: "this
    /// design isn't the same"):** From, then each payment kept (`pay-…`,
    /// with its ×), then the one being written.
    private func sides(_ steps: [MoveDeckStep]) -> [MoveDeckStep] {
        if steps.contains(where: { $0.id == "buy" }) {
            let pair = ["token", "buy"].compactMap { id in steps.first { $0.id == id && $0.remove == nil } }
            return pair.count == 2 ? pair : []
        }
        guard let from = steps.first(where: { $0.id == "from" && $0.remove == nil }),
              let to = steps.first(where: { $0.id == "to" && $0.remove == nil }) else { return [] }
        let kept = steps.filter { $0.id.hasPrefix("pay-") }
        // Anything else with a × is not a payment: lines, as before.
        guard !steps.contains(where: { $0.remove != nil && !$0.id.hasPrefix("pay-") }) else { return [] }
        return [from] + kept + [to]
    }

    /// The face of the address a side goes to, at the side's mark size, as
    /// Send's pad draws a face on its side (`chipFace(side:)`): what you
    /// chose stands as large as the marks around it (design pass D16).
    static func face(_ address: String?, slip: Bool = false) -> AnyView? {
        // An Aztec account is twice as long, a Railgun one starts 0zk, and each is a person all the same
        // (walked 2026-12-15: it drew the "+" of a side still to choose).
        guard let address, ENS.isHexAddress(address) || AztecAddressText.isAztec(address)
                || address.hasPrefix("0zk") || TacitOut.isTacitAddress(address) else { return nil }
        if slip { return AnyView(WalletFace(address: address, size: DS.Face.shelf, circular: true).accessibilityHidden(true)) }
        return AnyView(WalletFace(address: address, size: sideFace, circular: true).accessibilityHidden(true))
    }

    /// A side's face: the token mark's size on the side, never under the
    /// row tier (`face-ramp-audit.py` reads the tier here).
    static let sideFace: CGFloat = max(DS.Face.row, MovePad.sideMark)

    /// A place's mark by its name. Starfish wears Tacit's, so it stands apart
    /// from the table, which is also read from a mark back to its one name.
    static func placeMark(_ name: String) -> String? {
        placeMarks[name] ?? (name == PrivatePlaces.Place.starfish.name ? PrivatePlaces.Place.starfish.mark : nil)
    }

    /// A private place's own mark, for a pill that names it (user, 2026-12-05:
    /// "it doesn't have the exact aztec logo").
    static let ownCoins = ["Tacit": "TAC", "Aztec": "AZTEC"]
    static let placeMarks = ["Aztec": "brand-aztec", "Privacy Pools": "brand-privacy-pools",
                             "Railgun": "brand-railgun", "Tacit": "brand-tacit"]

    /// **FROM IS THE TOKEN (user, 2026-12-05: "this from and
    /// token also seems like could be cobined?").** Where From names a private
    /// place and a Token step follows, they are one pill: the token, the
    /// place's mark its badge, and a tap goes back to Send's one list, which
    /// holds every place's tokens. A From that is a choice of its own (Tacit's
    /// public account or co-signer) stays its own pill.
    private var merged: [MoveDeckStep] {
        // **INTO A PRIVATE PLACE IS THE PAD'S TWO SIDES (user, 2026-12-07, of
        // Make private drawn as lines: "this isn't how you mocked it").** With
        // no From, the token leaving your account is From and the place To,
        // as every pad says it (Privacy Pools, Railgun, Aztec).
        if !steps.contains(where: { $0.id == "from" || $0.id == "buy" }),
           steps.contains(where: { $0.id == "to" }),
           let t = steps.firstIndex(where: { $0.id == "token" }) {
            let token = steps[t]
            var side = MoveDeckStep(id: "from", word: String(localized: "From"), on: token.on, answered: token.answered,
                                    value: token.value, mark: token.mark, aztec: token.aztec, glyph: token.glyph,
                                    note: token.note, act: token.act)
            side.fixed = token.fixed
            var out = steps
            out.remove(at: t)
            out.insert(side, at: 0)
            return out
        }
        guard !steps.contains(where: { $0.id == "buy" }),
              let from = steps.first(where: { $0.id == "from" }), !from.on,
              let place = from.value.flatMap({ Self.placeMarks[$0] }),
              let token = steps.first(where: { $0.id == "token" }), let value = token.value
        else { return steps }
        let symbol = value.components(separatedBy: " · ").first ?? value
        // The place's own coin (TAC on Tacit, AZTEC on Aztec) is already its
        // mark: one logo, never the same one twice.
        let own = Self.ownCoins[from.value ?? ""] == symbol.uppercased()
        let pill = MoveDeckStep(id: "from", word: from.word, answered: true, value: symbol,
                                mark: MoveRowMark(token: token.mark?.token ?? symbol, network: own ? nil : place),
                                aztec: from.aztec, note: from.note, fixed: from.fixed, act: from.act)
        return steps.compactMap { s in s.id == "from" ? pill : s.id == "token" ? nil : s }
    }

    /// **A LINE UNDER THE WELL IS A BUBBLE (2026-12-11, owner, of Railgun's
    /// Note and Name: "this design isn't same as our chat bubble style"):**
    /// as Send's own lines under its well are (`padLine`), never a label and
    /// a small chip.
    @ViewBuilder private func line(_ s: MoveDeckStep) -> some View {
        let place = s.mark == nil ? s.value.flatMap(Self.placeMark) : nil
        MovePadSide(word: s.word, text: s.value ?? String(localized: "Choose"),
                    mark: s.mark ?? place.map { MoveRowMark(network: $0) },
                    face: s.mark == nil ? Self.face(s.face) : nil,
                    glyph: s.mark == nil && place == nil ? s.glyph : nil, tone: tone(s),
                    disabled: disabled || s.fixed, remove: s.remove, action: s.act)
        if let note = s.note {
            MoveFieldNote(text: note, ink: DS.textSecondary, inset: MoveReceipt.listColumn + MovePad.plateOutset)
        }
    }

    private func tone(_ s: MoveDeckStep) -> MoveChipTone {
        if s.on { return s.aztec ? .aztecOpen : .open }
        if s.warn { return .warn }
        if s.aztec { return .aztec }
        return s.value == nil ? .empty : .answered
    }
}

/// **THE RECEIPT'S PAGE.** The verb's name, its lines, what the
/// open line asks down to the foot, and the foot. No panel.
struct MoveReceiptDeck<Lines: View, Content: View, Word: View>: View {
    let title: String
    var inTray = false
    var backDisabled = false
    /// **READY IS THE PAPER ON EVERY DECK (user, 2026-12-07, of Privacy
    /// Pools' Send: "this isn't how you mocked it").** Public Send's Ready
    /// paper (the canvas's A) under the lines and the receipt, ending torn
    /// where the receipt ends.
    var paper = false
    /// How it ended, pressed on the paper once it has ("Sent"); nil stamps
    /// nothing: a move not seen yet is never called done.
    var stamp: String? = nil
    let back: () -> Void
    /// A second word beside back: Add another (as Send's).
    var lead: AnyView? = nil
    /// A title that is a choice, Earn's Deposit · Withdraw, in
    /// the title's place; Earn drew the whole deck by hand for it.
    var header: AnyView? = nil
    /// Done folds the page down into Activity (`MoveDone.fold`), as public
    /// Send's does.
    var folding = false
    /// How far what it lists stands out past the page's edges, to where
    /// Home's cards are (`MovePlaceCards.out`), and the air it gives
    /// up over them. What is listed steps back in by itself.
    var bleed: CGFloat = 0
    var lift: CGFloat = 0
    /// How tall what stands over a list of cards is, at least.
    var head: CGFloat? = nil
    /// The page makes money private (`MakePrivateMoment`): its hold, its wait
    /// and its end are drawn over it.
    var moment: MakePrivateMoment? = nil
    @ViewBuilder let lines: () -> Lines
    @ViewBuilder let content: () -> Content
    @ViewBuilder let word: () -> Word

    /// Each scroll's words' end, by the scroll: two stand at once while
    /// one fades out, and the paper reaches the lower.
    @State private var paperEnds: [UUID: CGFloat] = [:]
    private var paperEnd: CGFloat { paperEnds.values.max() ?? 0 }
    /// How much taller than one line the foot stands (a word wrapped at a
    /// large text size): the body clears it too (review item 4).
    @State private var footExtra: CGFloat = 0

    /// A chip line stands in `lines` (`MoveChipLinesKey`): the receipt's words
    /// line up under its chips; with only the pad's sides, by their marks.
    @State private var chipsAbove = false
    /// `-moveStampSample <word>` presses it on any demo slip: a private move
    /// needs real money to end.
    private var stampShown: String? {
        #if DEBUG
        if stamp == nil, DemoMode.isActive, let word = UserDefaults.standard.string(forKey: "moveStampSample") { return word }
        #endif
        return stamp
    }
    /// When the stamp landed, watched here; a page opened on a finished move
    /// never saw it, and says no time.
    @State private var stampedAt: Date?

    var body: some View { deck.modifier(DSBubbleClock()) }

    /// The money has gone.
    private var over: Bool { moment?.phase.over == true }
    /// The card and its pocket stand where the page did: gone, or on its way.
    private var gone: Bool { over || (moment != nil && poured) }
    @State private var poured = false

    @ViewBuilder private var deck: some View {
        page
        .opacity(gone ? 0 : 1)
        .accessibilityHidden(gone)
        // The whole move is on the paper, its title the first line: a title
        // left over it read as a second heading.
        .background(alignment: .top) {
            if paper, !gone { MoveReadyPaper(end: paperEnd) }
        }
        .overlay(alignment: .topTrailing) {
            if paper, !gone, let stamp = stampShown {
                MoveSlipStamp(word: stamp)
                    .padding(.top, DS.Space.s6)
                    .padding(.trailing, DSBubble.outset)
            }
        }
        // The colour goes over the receipt alone.
        .overlay(alignment: .bottom) {
            if let moment {
                ZStack(alignment: .bottom) {
                    MakePrivateStage(moment: moment, title: title, at: stampedAt, end: paperEnd, poured: $poured) { echo }
                    foot
                }
            }
        }
        .environment(\.moveHoldHides, moment != nil)
        .onChange(of: stamp) { _, now in stampedAt = now == nil ? nil : .now }
        // Tacit's page wears no stamp of its own.
        .onChange(of: over) { _, now in if now, stampedAt == nil { stampedAt = .now } }
        .coordinateSpace(.named(MovePaperEndKey.space))
        // The paper's coming and going, and its ticks (`MovePaperFeed`).
        .movePaperFeed(paper)
        .scaleEffect(folding ? 0.3 : 1, anchor: .bottom)
        .opacity(folding ? 0 : 1)
        .padding(.horizontal, MoveSentence.sideInset(inTray))
        .padding(.top, !inTray ? DS.Space.s6 : paper ? MoveDeck.slipAir : MoveDeck.topAir)
        .modifier(MoveFootClearance(inTray: inTray, intoBody: true))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(alignment: .top) {
            Group { if inTray { DS.surfaceSheet } else { DSPageBackground() } }
                .padding(.horizontal, inTray ? -DS.Space.s4 : 0)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var foot: some View {
        MoveDeckFoot(backDisabled: backDisabled, back: back, lead: lead) { word() }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                footExtra = max(0, ($0 - MoveDeck.footHeight).rounded())
            }
    }

    /// The paper's words once more, laid on the place's colour: the same
    /// views in the same places, telling nobody where they end.
    private var echo: some View {
        VStack(alignment: .leading, spacing: 0) {
            MoveSlipTitle(title: title, at: stampedAt)
                .padding(.horizontal, DSBubble.outset)
            lines()
                .frame(minHeight: head, alignment: .topLeading)
                .padding(.top, DS.Space.s3)
            content()
                .environment(\.moveWordsColumn, 0)
                .environment(\.moveMarkCentred, !chipsAbove)
                .safeAreaPadding(.bottom, MoveDeck.footHeight + footExtra)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, MoveReceipt.gap - lift)
        }
        .environment(\.movePaper, true)
        .environment(\.movePaperEnd, nil)
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            if paper {
                MoveSlipTitle(title: title, at: stampedAt)
                    .padding(.horizontal, DSBubble.outset)
                    .transition(.opacity)
            } else if let header {
                header
            } else {
                MoveDeckName(title: title)
            }
            VStack(alignment: .leading, spacing: 0) {
                lines()
                    .frame(minHeight: head, alignment: .topLeading)
                    // Stamped, it is a record: nothing on it changes the move.
                    .disabled(stamp != nil)
                    .padding(.top, paper ? DS.Space.s3 : 0)
                    .onPreferenceChange(MoveChipLinesKey.self) { chipsAbove = $0 }
                ZStack(alignment: .bottom) {
                    content()
                        .environment(\.moveWordsColumn, paper ? 0 : MoveReceipt.column(chipsAbove: chipsAbove))
                        .environment(\.moveMarkCentred, !chipsAbove)
                        .safeAreaPadding(.bottom, MoveDeck.footHeight + footExtra)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.top, MoveReceipt.gap - lift)
                        .deckUnderFoot(extra: footExtra)
                        .padding(.horizontal, -bleed)
                    if moment == nil { foot }
                }
                .frame(maxHeight: .infinity)
            }
            .environment(\.movePaper, paper)
            // The scroll reports its words' end straight here: a preference
            // from inside its ScrollView stopped arriving after the first, so
            // a line added later (a farm's quoted Fee) hung under the torn
            // edge (walked 2026-12-17).
            .environment(\.movePaperEnd, { id, end in if paperEnds[id] != end { paperEnds[id] = end } })
        }
    }
}

// MARK: - The deck's bodies, one set for every move

/// **ONE BODY PER KIND, NEVER DRAWN BY HAND (user, 2026-11-26:
/// "how do we make sure ALL of our move confirmations, receipts, etc follow
/// same template. it seems like they drift").** What stands under a deck's
/// lines is keys, a scroll (a list or the receipt) or where the move stands,
/// each drawn here; `move-deck-audit.py` fails a deck page that draws its
/// own scroll, sentence or fact row.
struct MoveDeckKeys<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: MoveReceipt.gap) {
            Spacer(minLength: 0)
            content()
        }
        // Out ahead of the Ready paper, in after it (`MoveKeysTransition`).
        .moveKeysTransition()
    }
}

/// A list or the receipt: one scroll, the same gap from the lines and the
/// same fade over the foot on every page.
/// **EVERY FIELD ON MOVE IS ONE BAR (user, 2026-12-07: "make sure nothing
/// is handrolled").** Public Swap's search, Railgun's, and the private
/// pages' address fields drew three shapes: one well, the entry well Apps'
/// field stands on.
extension View {
    func moveFieldBar() -> some View {
        padding(.horizontal, DS.Space.s3)
            .frame(minHeight: DS.Hit.min)
            .background(DS.fillFaint, in: RoundedRectangle(cornerRadius: MoveDeck.fieldRadius, style: .continuous))
    }
}

extension View {
    /// **PASTE STANDS IN THE FIELD IT FILLS,** at its end while it is empty.
    /// As a row of its own under the field it pushed what you pick from down
    /// the page: Send's cards stood lower in To than they do in From.
    func movePaste(_ shown: Bool, ink: Color = DS.moveInk, _ action: @escaping () -> Void) -> some View {
        HStack(spacing: DS.Space.s2) {
            self
            if shown {
                Button(action: action) {
                    Text("Paste").dsText(.body20).foregroundStyle(ink).fixedSize()
                        .padding(.horizontal, DS.Space.s1)
                        // A full target, the field no taller for it.
                        .padding(.vertical, DS.Space.s3)
                        .contentShape(Rectangle())
                        .padding(.vertical, -DS.Space.s3)
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text("Paste an address"))
            }
        }
    }
}

/// Paste as a row, where a name found nothing and an address is the way on.
/// **PASTE AN ADDRESS IS ONE ROW ON EVERY MOVE PAGE (user,
/// 2026-12-07: "make sure nothing is handrolled").** Its glyph in the mark
/// column, its words where every row's words start, in the pick's ink (an
/// Aztec page's own).
struct MovePasteRow: View {
    var ink: Color = DS.moveInk
    let action: () -> Void
    @Environment(\.dsInBubble) private var bubbled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                // A list row's lead, at a mark's size (review 2026-12-09):
                // the bare glyph stood larger than the rows' marks.
                Circle().fill(DS.fillFaint)
                    .frame(width: MoveSentence.listMark, height: MoveSentence.listMark)
                    .overlay {
                        Image(systemName: "doc.on.clipboard")
                            .dsGlyph(.caption, weight: .semibold)
                            .foregroundStyle(DS.textSecondary)
                    }
                    .moveListLead()
                    .accessibilityHidden(true)
                Text("Paste an address")
                    .dsText(.heading20)
                    .foregroundStyle(ink)
                Spacer(minLength: 0)
            }
            .walletRowPitch()
            .frame(minHeight: MoveDeck.listPitch)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        // Between bubbles it keeps their inner edge: its mark over theirs.
        .padding(.horizontal, bubbled ? DSBubble.outset : 0)
        .containerValue(\.bubbleLoose, true)
    }
}

/// **READY'S PAPER, ONE SHAPE (canvas "Ready page as a receipt", A).** The
/// slip's paper from just over the title, as tall as its lines (`end`, in the
/// page's space), then torn; public Send and Swap and every deck page lay it.
struct MoveReadyPaper: View {
    let end: CGFloat
    /// The hold is done and the move is on its way: the paper is picked up
    /// off the page until it ends, and casts a shade while it is up. What
    /// lies on it is lifted with it (`MovePaperHeld`).
    var held = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The paper's air over the title, which keeps its place as it comes up.
    static let top: CGFloat = -DS.Space.s3

    var body: some View {
        let up = held && !reduceMotion
        MoveSlipEdge(torn: true)
            .fill(DS.receiptPaper)
            .overlay(MoveReceiptFoot(edge: MoveSlipEdge(torn: true)))
            // Its top edge catches the light, as the printed receipt's does.
            .cardEdge(outline: MoveSlipEdge(torn: true))
            .frame(height: end > 0 ? end - Self.top + DS.Space.s1 + MoveReceiptTornEdge.depth : nil)
            .animation(DS.Motion.lift) { sheet in
                sheet
                    .cardShade(on: up)
                    .rotationEffect(.degrees(up ? MovePaperHand.turn : 0), anchor: UnitPoint(x: MovePaperHand.grip, y: 0))
                    .offset(y: up ? -MovePaperHand.rise : 0)
            }
            // **THE PAPER STANDS IN THE BUBBLES' COLUMN (2026-12-10):** it
            // reached 12pt past them each side; its lines inset instead.
            .padding(.top, Self.top)
            .transition(feed)
    }

    /// **IT COMES UP FROM THE FOOT, BEHIND THE ANSWERS.** Solid all the way:
    /// fading in as it crossed over with the keys, their digits were read
    /// through it. It waits for the keys to have left, then rises as paper
    /// feeds. Going back it goes down the way it came. Picked up, it is
    /// taken, so it never falls back to the foot: it lets go to the receipt
    /// that prints in its place. Reduce Motion keeps the fade.
    private var feed: AnyTransition {
        if reduceMotion { return AnyTransition.opacity }
        let below = AnyTransition.offset(y: MoveReceiptPaperMetrics.travel)
        return .asymmetric(insertion: below.animation(DS.Motion.slip.delay(DS.Motion.handOverTime)),
                           removal: .modifier(active: MovePaperLeaves(gone: true), identity: MovePaperLeaves(gone: false)))
    }
}

/// Where a deck's paper ends: the bottom of its scroll's words, in the
/// deck's own space (`MoveReceiptDeck.paper`).
enum MovePaperEndKey {
    static let space = "moveDeckPaper"
}

struct MoveDeckScroll<Content: View>: View {
    var spacing: CGFloat = 0
    @ViewBuilder let content: () -> Content
    @Environment(\.movePaper) private var paper
    @Environment(\.movePaperEnd) private var reportEnd
    @State private var end: CGFloat = 0
    @State private var id = UUID()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content() }
                .padding(.horizontal, paper ? DSBubble.outset : 0)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(MovePaperEndKey.space)).maxY } action: { end = $0; reportEnd?(id, $0) }
                .padding(.vertical, DS.Space.s2)
        }
        // The paper can turn on after the words settled: say where they end.
        .onChange(of: paper) { _, on in if on { reportEnd?(id, end) } }
        .onDisappear { reportEnd?(id, nil) }
        .scrollIndicators(.hidden)
        // **A DECK THAT FITS STANDS STILL (user, 2026-12-09: "it still
        // scrolls up when there is nothing at the bottom of the screen"):**
        // it moves only when its rows run past the foot.
        .scrollBounceBehavior(.basedOnSize)
        .contentMargins(.bottom, MoveDeck.fade, for: .scrollContent)
        .transition(.opacity)
    }
}

/// **WHERE THE MOVE STANDS.** The sentence is drawn only when no lines
/// stand over it: with them, the lines say it, and a failure is one amber
/// line under them, as public Send's (2026-11-26, user: "is that send
/// sentence the same style our other sends are? … too close to the
/// selection rows").
struct MoveDeckStatus<Sentence: View, Content: View>: View {
    let linesStand: Bool
    @ViewBuilder let sentence: () -> Sentence
    @ViewBuilder let content: () -> Content
    @Environment(\.moveWordsColumn) private var column
    @Environment(\.movePaper) private var paper

    var body: some View {
        MoveDeckScroll(spacing: DS.Space.s3) {
            if !linesStand {
                MoveFlow { sentence() }
                    .moveHoldFill()
                    .allowsHitTesting(false)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // With no side above to line up under, a fact's words stand by
            // its mark (walked 2026-12-15: a wide empty column).
            content().environment(\.moveWordsColumn, linesStand || paper ? column : MoveReceipt.listColumn)
        }
    }
}

/// The receipt's facts: rows in the lists' own shape, the value
/// over its grey word. A finished move's sheet keeps its lines (`lines`).
struct MoveDeckFacts: View {
    struct Fact {
        let name: String
        var value: String?
        var ink: Color = DS.textPrimary
        var lead: MoveFactLead = .none
    }
    /// The section's name: "This send".
    var title: String?
    let facts: [Fact]
    var lines = false
    /// A line's height; a receipt's, with no door among them, sits closer.
    var lineHeight: CGFloat = MoveSentence.factHeight

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { MoveListHeader(text: title, first: true) }
            ForEach(facts.indices, id: \.self) { i in
                let f = facts[i]
                if lines {
                    MoveFactRow(name: f.name, value: f.value, valueInk: f.ink, indented: false, height: lineHeight)
                } else {
                    MoveReceiptRow(title: Self.opening(f.value ?? f.name), sub: f.value == nil ? nil : f.name, ink: f.ink) {
                        // No empty column: a fact with no mark takes its glyph.
                        MoveFactMark(lead: f.lead == .none ? .symbol(MoveFactLead.glyph(forFact: f.name)) : f.lead)
                    }
                }
            }
        }
    }

    /// A value that followed its word ("in about a day") opens a row now.
    static func opening(_ value: String) -> String {
        value.prefix(1).localizedUppercase + value.dropFirst()
    }
}

extension ExitMatch {
    /// The warning in its own words, then the amount to try as a line.
    static func facts(_ found: Finding, symbol: String) -> [MoveDeckFacts.Fact] {
        let lead = MoveFactLead.status("exclamationmark.circle.fill", DS.attention)
        return [.init(name: words(found), ink: DS.attentionInk, lead: lead)]
            + (suggestionText(found).map { [.init(name: String(localized: "Try instead"), value: "\($0) \(symbol)", ink: DS.attentionInk, lead: lead)] } ?? [])
    }
}

/// **THE STEPS ARE SEGMENTS ON A TRACK (user, 2026-11-19, of
/// five mocked step titles: "i like C", then of C against a pill per step:
/// segments, since the verb's kinds are pills right above).** One dark track
/// the deck's width, a segment per step at equal widths, the open one on a
/// lighter fill that glides; an answered step white, one still to answer
/// grey. Every step is a wide target, and the row reads as one control,
/// apart from the kind chips over it.
struct MoveDeckSteps: View {
    let steps: [MoveDeckStep]
    var disabled = false
    @Namespace private var fill

    var body: some View {
        HStack(spacing: Self.inset) {
            ForEach(steps) { s in
                Button {
                    s.act()
                    DSHaptic.selection()
                } label: {
                    Text(verbatim: s.word)
                        .dsText(.heading20)
                        .foregroundStyle(ink(s))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if s.on && !disabled {
                                RoundedRectangle(cornerRadius: Self.segmentRadius, style: .continuous)
                                    .fill(DS.fillStrong)
                                    .matchedGeometryEffect(id: "on", in: fill)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .disabled(disabled)
                .accessibilityAddTraits(s.on ? [.isSelected] : [])
            }
        }
        .padding(Self.inset)
        .frame(height: MoveDeck.stepsHeight)
        .background(DS.fillQuiet, in: RoundedRectangle(cornerRadius: Self.segmentRadius + Self.inset, style: .continuous))
        .animation(DS.Motion.glide, value: steps.map(\.on))
        .animation(DS.Motion.standard, value: steps.map(\.answered))
    }

    /// Between the track's edge and a segment, and between two segments.
    static let inset: CGFloat = 4
    static let segmentRadius: CGFloat = 10

    private func ink(_ s: MoveDeckStep) -> Color {
        if disabled { return DS.textSecondary }
        return s.on || s.answered ? DS.textPrimary : DS.textSecondary
    }
}

/// **AFTER THE HOLD THE TRACK IS WHERE IT IS.** The steps' own
/// track, its segments now the move's stages: one reached wears a tick and
/// the lighter fill, the one under way the pick's ink, the rest grey. Never
/// a control: nothing in it takes a touch.
struct MoveStageTrack: View {
    enum Phase: Equatable { case done, now, next }
    struct Segment: Identifiable {
        let id: Int
        let word: String
        let state: Phase
    }
    let segments: [Segment]

    var body: some View {
        HStack(spacing: MoveDeckSteps.inset) {
            ForEach(segments) { s in
                HStack(spacing: DS.Space.s1) {
                    if s.state == .done {
                        Image(systemName: "checkmark").dsGlyph(.caption, weight: .bold).accessibilityHidden(true)
                    }
                    Text(verbatim: s.word).dsText(.heading20).lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(s.state == .next ? DS.textSecondary : DS.textPrimary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    switch s.state {
                    case .done: RoundedRectangle(cornerRadius: MoveDeckSteps.segmentRadius, style: .continuous).fill(DS.fillStrong)
                    case .now: RoundedRectangle(cornerRadius: MoveDeckSteps.segmentRadius, style: .continuous).fill(DS.moveInk)
                    case .next: Color.clear
                    }
                }
            }
        }
        .padding(MoveDeckSteps.inset)
        .frame(height: MoveDeck.stepsHeight)
        .background(DS.fillQuiet, in: RoundedRectangle(cornerRadius: MoveDeckSteps.segmentRadius + MoveDeckSteps.inset, style: .continuous))
        .animation(DS.Motion.standard, value: segments.map(\.state))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: segments.first { $0.state == .now }?.word ?? segments.last?.word ?? ""))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// A Move page's name, for VoiceOver alone: the key you pressed said it, and
/// drawn large it pushed the cards down from where Move has them.
struct MoveDeckName: View {
    let title: String

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 1)
            .padding(.bottom, -1)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityAddTraits(.isHeader)
    }
}

/// **A PAGE'S TWO KINDS** lead it: a `heading20` switch at the left edge,
/// the one you are on white, the other grey, a tap away.
struct MoveDeckKinds: View {
    let title: String
    let kinds: [MoveKindTitle.Kind]
    var disabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MoveDeckName(title: title)
            // The bar of keys every pick of two wears: bare words read as a
            // title, not as something to press.
            MoveKindBar(kinds: kinds, disabled: disabled)
                .frame(minHeight: MoveDeck.kindsHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(DS.Motion.standard, value: kinds.map(\.on))
    }
}

/// **ONE ROW FOR EVERY LIST.** A lead in its column, the
/// name over a grey line, the figure trailing. A row that cannot be picked is
/// dimmed and takes no tap.
struct MoveDeckRowLabel<Lead: View>: View {
    let name: String
    var sub: String?
    var subInk: Color = DS.textSecondary
    var trailing: String?
    var nameInk: Color = DS.textPrimary
    var picked = false
    /// A list's row keeps the deck's pitch; Receive's places and doors keep
    /// one even gap instead.
    var minHeight: CGFloat = MoveDeck.rowHeight
    @ViewBuilder let lead: () -> Lead

    var body: some View {
        HStack(alignment: .center, spacing: MoveDeck.leadGap) {
            lead()
                .frame(width: MoveDeck.lead, height: MoveDeck.lead)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name).dsText(.heading20).foregroundStyle(picked ? DS.moveInk : nameInk)
                    .lineLimit(1)
                if let sub {
                    Text(verbatim: sub).dsText(.body20).foregroundStyle(subInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DS.Space.s2)
            if let trailing {
                Text(verbatim: trailing).dsText(.heading20).foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked ? [.isSelected] : [])
    }
}

/// **MOVE'S OWN KEYPAD.** Digits, the point and delete in
/// three centred columns, the sums as the first row; the figure is typed into
/// the sentence. Every key goes through one grammar, so a figure that cannot
/// be expressed is refused and the previous one stands.
struct MoveKeypad: View {
    @Binding var text: String
    /// The most places after the point: a dollar's two, a token's decimals.
    var places: Int = 2
    var disabled = false
    /// A key's height: the deck's, or less where the hero figure and its
    /// token row stand over the keys.
    var keyHeight: CGFloat = MoveDeck.keyHeight
    /// **BIG DIGITS (user: "definitely 1. big digits").**
    var big = false

    private static let digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]
    /// **A REFUSED KEY KNOCKS:** a digit the figure cannot take
    /// (past the unit's places, a second point) shakes the key once.
    @State private var refused: String?
    @State private var knocks = 0

    var body: some View {
        // **THE KEYS FIT THE SHEET (user, 2026-11-26: "the keyboard doesn't
        // fit. we need to fix this"):** a sheet with one more line (Privacy
        // Pools' Network) pushed the bottom row under the foot. The keys take
        // their height where there is room and give it up, step by step, to
        // a finger's floor where there is not, on every sheet at once.
        // Each size a child of its own: a `ForEach` here is ONE subview and
        // the fit silently stops working (`lead-body-audit.py`).
        ViewThatFits(in: .vertical) {
            grid(keyHeight)
            grid(Self.fit(keyHeight, 0.88))
            grid(Self.fit(keyHeight, 0.76))
            grid(Self.fit(keyHeight, 0.66))
            grid(DS.Hit.min)
        }
    }

    /// A smaller key, never under a finger's 44pt.
    static func fit(_ h: CGFloat, _ f: CGFloat) -> CGFloat { max(DS.Hit.min, (h * f).rounded()) }

    private func grid(_ keyHeight: CGFloat) -> some View {
        // **ONE GRID WITH THE SUMS (the polish pass):** the
        // columns part by the sums' own gap, so each key stands under its
        // sum (they sat 4pt inside them).
        let columns = Array(repeating: GridItem(.flexible(), spacing: MoveReceipt.gap), count: 3)
        return LazyVGrid(columns: columns, spacing: 0) {
            ForEach(Self.digits, id: \.self) { key($0, height: keyHeight) }
            key(".", height: keyHeight)
            key("0", height: keyHeight)
            key("\u{232B}", height: keyHeight)
        }
        .disabled(disabled)
    }

    private func key(_ label: String, height keyHeight: CGFloat) -> some View {
        let delete = label == "\u{232B}"
        return Button {
            tap(label)
        } label: {
            Group {
                if delete {
                    // At the digits' stroke, not heavier.
                    Image(systemName: "delete.backward").dsGlyph(.feature, weight: .light)
                        .scaleEffect(big ? 1.15 : 1)
                } else if label == "." {
                    // **THE POINT STANDS IN THE MIDDLE:** drawn
                    // as a dot, centred like a digit, never on the baseline.
                    Circle().frame(width: big ? 7 : 6, height: big ? 7 : 6)
                } else if big {
                    Text(verbatim: label).dsText(.heading40).fontWeight(.semibold)
                } else {
                    // A key's figure is the sentence's.
                    Text(verbatim: label).dsText(MoveSentence.rung).fontWeight(.regular)
                }
            }
            .foregroundStyle(DS.textPrimary)
            .frame(maxWidth: .infinity, minHeight: keyHeight)
            .contentShape(Rectangle())
            .shake(on: refused == label ? knocks : 0)
        }
        .buttonStyle(PressSpring())
        // **HOLD DELETE TO CLEAR:** the hold wins over the key's
        // tap; a short press still deletes one.
        .highPriorityGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            guard !text.isEmpty, !disabled else { return }
            withAnimation(DS.Motion.standard) { text = "" }
            DSHaptic.snap()
        }, isEnabled: delete)
        .accessibilityLabel(Text(delete ? String(localized: "Delete") : label == "." ? String(localized: "Point") : label))
        .accessibilityHint(delete ? Text("Hold to clear") : Text(verbatim: ""))
    }

    private func tap(_ label: String) {
        if label == "\u{232B}" {
            guard !text.isEmpty else { return }
            DSHaptic.selection()
            text.removeLast()
            return
        }
        let next = Self.sanitize(text + label, previous: text, places: places)
        if next == text {
            // Refused: the figure stands, the key knocks, a soft buzz.
            refused = label
            knocks += 1
            DSHaptic.failure()
            return
        }
        DSHaptic.selection()
        text = next
    }

    /// The whole edit grammar (as the devnet send sheet's was): one point at
    /// most, a bare point becomes "0.", a digit typed on a lone "0" replaces
    /// it, and no more places than the unit holds.
    static func sanitize(_ text: String, previous: String, places: Int) -> String {
        guard !text.isEmpty else { return "" }
        guard text.allSatisfy({ $0.isNumber || $0 == "." }), text.filter({ $0 == "." }).count <= 1 else { return previous }
        var out = text
        if out.hasPrefix(".") { out = "0" + out }
        while out.count > 1, out.hasPrefix("0"), let second = out.dropFirst().first, second.isNumber { out.removeFirst() }
        let parts = out.split(separator: ".", omittingEmptySubsequences: false)
        let whole = parts[0]
        let frac = parts.count > 1 ? parts[1] : ""
        guard whole.count <= 15, frac.count <= places else { return previous }
        return out
    }
}

/// **HOLD TO ACT.** The foot's one word at the right of the
/// back chevron. Held, it fills from the left in the act's ink; let go early
/// and it empties; full, it acts. VoiceOver acts at once.
struct MoveHoldWord: View {
    let word: String
    var ink: Color = DS.moveInk
    var enabled = true
    var hint: Text = Text("Hold to confirm")
    /// It makes money private (`MakePrivateMoment`): held longer, and the
    /// place's colour spreads from the thumb while it is.
    var hides = false
    let action: () -> Void

    @State private var fill: CGFloat = 0
    @State private var fired = false
    @State private var pressing = false
    /// This press has acted: a thumb that lifts later lets go of nothing.
    @State private var acted = false
    /// Two taps: the first armed it, and when.
    @State private var armedAt: Date?
    #if DEBUG || TESTS
    @State private var holdID = UUID()
    #endif

    /// Round 3 (2026-12-08): the hold is a well across the foot
    /// (`DSHoldWell`), filling as it is held; two taps where a hold is hard.
    private var twoTaps: Bool { DSHold.twoTaps }

    /// Down under the thumb, and until the act it filled for has begun.
    private var down: Bool { enabled && (pressing || fired) }

    private var shown: String {
        if armedAt != nil { return DSHold.tapAgain(word) }
        if pressing && !fired { return String(localized: "Keep holding") }
        return word
    }

    var body: some View {
        let label = Text(verbatim: shown)
            .dsText(MoveDeck.footRung)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(enabled ? DS.textPrimary : DS.textTertiary)
            .padding(.horizontal, DS.Space.s4)
            .frame(maxWidth: .infinity, minHeight: MoveDeck.holdHeight)
            // The place's colour is the fill that is watched: a pink one
            // beside it fought it.
            .background { DSHoldWell(fill: fill, ink: hides ? KeyFace.holdFill : ink, enabled: enabled) }
            .contentShape(Rectangle())
            .animation(DS.Motion.standard, value: shown)
        Group {
            if twoTaps {
                // The trait is the Group's below; said here too so a check
                // reading the gesture's own chain sees it.
                label.onTapGesture { tapped() }.accessibilityAddTraits(.isButton)
            } else {
                label.onLongPressGesture(minimumDuration: seconds, maximumDistance: 40) {
                    guard enabled else { return }
                    fire()
                } onPressingChanged: { down in
                    guard enabled else { return }
                    pressing = down
                    if down {
                        acted = false
                        DSHaptic.selection()
                        withAnimation(DS.Motion.progress(seconds)) { fill = 1 }
                        MoveHoldState.shared.held = true
                        if hides { MoveHoldState.shared.hides = true }
                    } else if !fired, !acted {
                        withAnimation(DS.Motion.standard) { fill = 0 }
                        letGo()
                    }
                }
                // Where the thumb came down, for the colour to start there.
                .simultaneousGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { if MoveHoldState.shared.at != $0.startLocation { MoveHoldState.shared.at = $0.startLocation } },
                                     isEnabled: hides && enabled)
            }
        }
        // A key with travel: it goes down under the thumb and stays down
        // while it is held, then comes back up once it has acted or been let
        // go. It filled before, and never moved.
        .scaleEffect(down ? MoveDeck.holdDown : 1)
        .animation(DS.Motion.press, value: down)
        // A word replaced mid-hold never hears the finger lift.
        .onDisappear { if !fired, fill > 0 { letGo() } }
        .onChange(of: word) { _, _ in disarm() }
        #if DEBUG || TESTS
        // What a walk of the tests reads off this page (`PhoneTests.walk`).
        .onChange(of: enabled ? word : "-" + word, initial: true) { _, _ in PhoneTests.holdNow = (holdID, word, enabled) }
        .onDisappear { if PhoneTests.holdNow?.id == holdID { PhoneTests.holdNow = nil } }
        #endif
        #if DEBUG && targetEnvironment(simulator)
        // The pretend-money run holds for itself, once a test (`forkRun`).
        .task(id: enabled ? word : "") {
            guard enabled, PhoneTests.runs else { return }
            try? await Task.sleep(for: followWait(6))
            let holds = !Task.isCancelled && enabled && PhoneTests.takeHold()
            // Says which hold took the test's one turn, or why this did not.
            NSLog("forkRun| hold %@ | %@ | cancelled=%d enabled=%d", String(holdID.uuidString.prefix(4)), holds ? "held" : "passed", Task.isCancelled ? 1 : 0, enabled ? 1 : 0)
            guard holds else { return }
            fire()
        }
        #endif
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: shown))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(twoTaps ? Text("Activate twice to confirm") : hint)
        .accessibilityAction { if enabled { if twoTaps { tapped() } else { action() } } }
    }

    private var seconds: Double { hides ? MoveDeck.privateHold : MoveDeck.hold }

    private func letGo() {
        MoveHoldState.shared.held = false
        if hides { MoveHoldState.shared.hides = false }
    }

    private func fire() {
        fired = true
        acted = true
        armedAt = nil
        // Two taps never pressed it.
        if hides { MoveHoldState.shared.hides = true }
        // A commit, not an outcome (spec 2026-12-10 item 38): the filled
        // hold is a firm impact; success is the landing stamp's, once the
        // move has happened.
        DSHaptic.lift()
        action()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            fill = 0
            fired = false
            pressing = false
            MoveHoldState.shared.held = false
        }
    }

    /// The first tap arms; the second, within `DSHold.armedFor`, acts.
    private func tapped() {
        guard enabled else { return }
        if let at = armedAt, Date().timeIntervalSince(at) < DSHold.armedFor {
            fire()
            return
        }
        let now = Date()
        armedAt = now
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) { fill = 1 }
        UIAccessibility.post(notification: .announcement, argument: DSHold.tapAgain(word))
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(DSHold.armedFor))
            if armedAt == now { disarm() }
        }
    }

    private func disarm() {
        guard armedAt != nil else { return }
        armedAt = nil
        withAnimation(DS.Motion.standard) { fill = 0 }
    }
}

/// A word in the foot that is not held: Done, Copy address, a step still to
/// choose, or the stage the act is in.
struct MoveFootWord: View {
    let word: String
    var ink: Color = DS.moveInk
    var glyph: String?
    /// A step still to choose: drawn as the act's pill, empty (below).
    var asks = false
    /// In its place before it can act ("Next" with no figure typed yet): it
    /// presses nothing and is read as dimmed. The same view either way, so
    /// the word is not taken out and put back as it turns on.
    var waits = false
    var action: (() -> Void)?

    /// **A STEP STILL TO CHOOSE IS THE ACT'S PILL, EMPTY (review item 12,
    /// 2026-12-09):** grey words at the foot's edge read as "can't", and the
    /// foot changed shape between asking and ready. It wears the hold's well
    /// unfilled, its words white; a tap opens the step.

    #if DEBUG || TESTS
    @State private var footID = UUID()
    #endif

    var body: some View {
        #if DEBUG || TESTS
        // What a walk of the tests reads off a page that can't be held yet.
        foot
            .onChange(of: word, initial: true) { _, _ in PhoneTests.footNow = (footID, word) }
            .onDisappear { if PhoneTests.footNow?.id == footID { PhoneTests.footNow = nil } }
            #if targetEnvironment(simulator)
            // A run taps Review for itself, once a test, as it holds.
            .task(id: word) {
                guard PhoneTests.runs else { return }
                if word == "Done" { PhoneTests.rehearsed(nil) }
                if word == "Try again" { PhoneTests.rehearsed("the page says Try again") }
                guard let action, MoneyRehearsal.isOn || PhoneTests.realRun, PhoneTests.taps(word) else { return }
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { action() }
            }
            #endif
        #else
        foot
        #endif
    }

    @ViewBuilder private var foot: some View {
        if asks, action != nil {
            Button {
                action?()
                DSHaptic.selection()
            } label: {
                Text(verbatim: word)
                    .dsText(MoveDeck.footRung)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    // Grey: a step still to choose is never dressed as the
                    // act (Fable's review, 2026-12-09); the hold's word is
                    // white, so ready reads at arm's length.
                    .foregroundStyle(DS.textSecondary)
                    // The step's name leaves before the next one comes, in
                    // the same well: turning one into the other, the two
                    // were read as one word half-way.
                    .id(word)
                    .transition(.moveFootWord)
                    .padding(.horizontal, DS.Space.s4)
                    .frame(maxWidth: .infinity, minHeight: MoveDeck.holdHeight)
                    .background { DSHoldWell(fill: 0, ink: DS.moveInk) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressSpring())
        } else {
            plain
        }
    }

    @ViewBuilder private var plain: some View {
        let label = HStack(spacing: DS.Space.s2) {
            if let glyph {
                Image(systemName: glyph).dsGlyph(.title, weight: .semibold).foregroundStyle(ink)
                    .accessibilityHidden(true)
            }
            // A long word wraps to a second line at the right edge before it
            // shrinks, and never cuts: "11.92 ETH more tha…" beside Add
            // another (user, 2026-12-08).
            Text(verbatim: word)
                .dsText(MoveDeck.footRung)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.interpolate)
                .cardInked(glyph == nil ? ink : DS.textPrimary)
        }
        .frame(minHeight: DS.Hit.min)
        .contentShape(Rectangle())
        if let action {
            Button {
                action()
                DSHaptic.selection()
            } label: { label }
            .buttonStyle(PressSpring())
            .disabled(waits)
        } else {
            label.accessibilityAddTraits(.updatesFrequently)
        }
    }
}

/// **DONE FOLDS INTO ACTIVITY ON EVERY PAGE (2026-12-08).** Public Send
/// folded its page down into Home's Wallet, felt; the private pages only
/// closed the tray. In the tray on the phone's Home, the page folds and Home
/// lands on the Wallet; anywhere else it leaves as it did.
enum MoveDone {
    @MainActor static func fold(inTray: Bool, reduceMotion: Bool, folding: Binding<Bool>,
                                chrome: ShellChrome, otherwise: () -> Void) {
        guard inTray, PhoneHome.isOn else {
            if inTray { chrome.moveTray = false } else { otherwise() }
            return
        }
        // Money just made private: its card goes to its seat on Home
        // (`MakePrivateStage`, `CardTravel`), and nothing folds.
        if MoveHoldState.shared.madePrivate {
            chrome.feedJump = FeedScreen.homeWalletName
            if MoveGrow.shared.close(chrome) { DSHaptic.card(); return }
        }
        DSHaptic.lift()
        withAnimation(reduceMotion ? nil : DS.Motion.standard) { folding.wrappedValue = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 260))
            chrome.moveTray = false
            chrome.feedJump = FeedScreen.homeWalletName
            try? await Task.sleep(for: .milliseconds(600))
            folding.wrappedValue = false
        }
    }
}

/// **THE FOOT.** The back disc at the left edge, one word at the right:
/// nothing else, and no slab.
struct MoveDeckFoot<Word: View>: View {
    var backDisabled = false
    let back: (() -> Void)?
    /// A second word beside back: Add another.
    var lead: AnyView? = nil
    @ViewBuilder let word: () -> Word

    var body: some View {
        // **THE ACT'S WORD KEEPS ITS WIDTH (the page pass, 2026-12-09):** on
        // an iPhone SE "Hold to send" beside "+ Add another" read "Hold to…".
        // Where the two do not fit, the lead draws compact (Add another is
        // its "+", read aloud whole).
        ViewThatFits(in: .horizontal) {
            row
            row.environment(\.moveFootCompact, true)
        }
    }

    private var row: some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            if let back {
                Button {
                    // On Receive's page what is open on it shuts first, as on
                    // Home; what is open on Home's is Home's back to shut.
                    if HomeReceive.shared.on || !withAnimation(DS.Motion.glide, { HomeReceive.shared.shut() }) { back() }
                    DSHaptic.selection()
                } label: {
                    FootDisc(glyph: FootDisc.back, ink: backDisabled ? DS.textTertiary : DS.textPrimary)
                }
                .buttonStyle(PressSpring())
                .disabled(backDisabled)
                .accessibilityLabel(Text("Back"))
            }
            if let lead { lead }
            Spacer(minLength: DS.Space.s2)
            // One word out, then the next: never two drawn over each other.
            word().transition(.moveFootWord)
        }
        .frame(minHeight: MoveDeck.footHeight)
    }
}

/// **ADD ANOTHER, BESIDE BACK.** One line; on a foot too
/// narrow for it beside the act, its "+" alone (`moveFootCompact`).
struct MoveAddAnotherWord: View {
    let hint: Text
    let action: () -> Void
    @Environment(\.moveFootCompact) private var compact

    var body: some View {
        Button(action: action) {
            if compact {
                // The "+" alone is back's own disc, as the thread's two are.
                FootDisc(glyph: "plus")
            } else {
                Text("+ Add another")
                    .dsText(.heading20)
                    .foregroundStyle(DS.textSecondary)
                    // One line: it broke over two beside Hold to send (2026-12-05 walk).
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minHeight: DS.Hit.min)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(RowPress())
        .accessibilityLabel(Text("Add another"))
        .accessibilityHint(hint)
    }
}

private struct MoveFootCompactKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Where a deck's paper ends, told by its scroll (`MoveDeckScroll`).
    @Entry var movePaperEnd: ((UUID, CGFloat?) -> Void)? = nil
}

extension EnvironmentValues {
    /// The foot is too narrow for its lead's words (`MoveDeckFoot`).
    var moveFootCompact: Bool {
        get { self[MoveFootCompactKey.self] }
        set { self[MoveFootCompactKey.self] = newValue }
    }
}

extension View {
    /// **LISTS GO UNDER THE FOOT (user: "i don't want the
    /// scrolling lists to feel like they hit a hard black wall at the
    /// bottom").** The body runs on under the foot, its scroll inset by the
    /// foot so the last row can rise above it, and fades out as it passes
    /// under the act's word: one surface to the panel's bottom, never a cut.
    /// `above`: what the list draws over its own top, kept whole.
    func deckUnderFoot(extra: CGFloat = 0, above: CGFloat = 0) -> some View {
        mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(0.2), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: MoveDeck.fade + MoveDeck.footHeight * 0.3)
                    Color.clear.frame(height: MoveDeck.footHeight * 0.7 + extra)
                }
                .padding(.top, -above)
            }
    }
}


/// **A CHOICE AT HOME'S APP-ICON SIZE (user: "i really
/// liked seeing the tokens as icons in horizontal rows … why not make them
/// the size of the app icons on home screen?").** Home's circle and column
/// (`DSHomeCircleMetrics`): the face, its name under it, a grey line under
/// that; five across, so a deck shows what a list of rows took a scroll for.
/// The pick wears a ring in the pick's ink; one left out is dimmed.
struct MoveDeckTile<Face: View>: View {
    let title: String
    var sub: String?
    var subInk: Color = DS.textSecondary
    var titleInk: Color = DS.textPrimary
    var picked = false
    var dim = false
    let act: () -> Void
    @ViewBuilder let face: () -> Face

    var body: some View {
        Button {
            act()
            DSHaptic.selection()
        } label: {
            VStack(spacing: DS.Space.s1) {
                face()
                    // Never clipped here: a token's network badge stands out
                    // past its circle (user, 2026-11-19: "badges don't show").
                    .frame(width: DSHomeCircleMetrics.face, height: DSHomeCircleMetrics.face)
                    .padding(DS.Space.hair)
                    // Behind the face, so a network badge stands over the
                    // ring (user, 2026-11-19: "redline should go under badge").
                    .background(Circle().strokeBorder(DS.moveInk, lineWidth: 2).opacity(picked ? 1 : 0))
                    .accessibilityHidden(true)
                // **ONE CAPTION SIZE UNDER EVERY FACE:** 15, the
                // size at which "Coinbase" fits its column, so no name is
                // shrunk to fit while its neighbour is not.
                // One word never breaks inside itself ("DoorDas / h", walked
                // 2026-11-21): it takes one line and shrinks a step to fit.
                let oneWord = !title.contains(" ")
                Text(verbatim: title)
                    .dsText(.label15)
                    .foregroundStyle(picked ? DS.moveInk : titleInk)
                    .lineLimit(oneWord ? 1 : 2)
                    .minimumScaleFactor(oneWord ? 0.75 : 1)
                    .multilineTextAlignment(.center)
                    // Wraps inside its own column, never into a neighbour's.
                    .frame(width: DSHomeCircleMetrics.column)
                    .fixedSize(horizontal: false, vertical: true)
                if let sub {
                    Text(verbatim: sub)
                        .dsText(.label15)
                        .foregroundStyle(subInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                }
            }
            .frame(width: DSHomeCircleMetrics.column + DS.Space.s3)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .opacity(dim ? 0.4 : 1)
        }
        .buttonStyle(PressSpring())
        .disabled(dim)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked ? [.isSelected] : [])
    }
}

/// One token a Move list offers: its symbol, the network it is on, what you
/// hold of it, and the pick.
struct MoveTokenChoice: Identifiable {
    let id: String
    let symbol: String
    /// The network's name, the title it stands under.
    let network: String
    /// The network's bundled mark (`MoveSentence.networkMark`), the badge on
    /// its face; nil draws none.
    var badge: String?
    /// The grey line under the symbol: dollars, else the amount.
    var sub: String?
    /// The figure's or the line's own ink; none is the row's (white dollars,
    /// a grey line). It defaulted to `DS.textSecondary` and was compared
    /// with it, and an adaptive `Color` never equals another, so every
    /// figure in every Move list drew grey until 2026-12-08.
    var subInk: Color? = nil
    /// What it earns today ("4.8%"), after the network on its line:
    /// Earn's rows differ by rate, so the rate is on the choice.
    var rate: String?
    /// **WHERE IT GOES, NOT WHICH NETWORK:** Earn names the
    /// place ("Aave", "Olla") after the rate, and the network moves to the
    /// badge on the mark, so token, rate, place and balance fit one line.
    var place: String?
    /// The grey line in place of the network, when a side head already
    /// names it: the amount, as Holdings' rows.
    var line: String?
    var picked = false
    var dim = false
    /// **A DOOR, NOT A DEAD ROW:** where there is nothing to
    /// move, the trailing word says the way in ("Swap for it") and the row
    /// is that door. A verb, so it wears `DS.moveInk`, never the money
    /// column's grey (design pass D26, owner, 2026-12-10).
    var door: String? = nil
    /// False for a row whose token already stands in a chip above (what you
    /// sell, listed again so the swap can turn round): it shares the chip's
    /// flight key, and the chip flew down onto the row and stayed.
    var flies = true
    let act: () -> Void
}

/// A place the money is in (Your public account, Your private balance, Your
/// private account), its tokens under it.
struct MoveTokenPlace: Identifiable {
    let id: String
    /// Drawn only when the list holds more than one place or network.
    var title: String?
    /// **PUBLIC OR PRIVATE, as Home and Holdings group money:**
    /// the group's word stands once above its places, each place's name
    /// under it in grey, as Holdings' Tacit or Privacy Pools.
    var group: String?
    var ink: Color = DS.textPrimary
    /// A line the place keeps under its title, whatever else is shown
    /// ("Aztec to Aztec only").
    var rule: String?
    let choices: [MoveTokenChoice]
    /// "3 more pools": the rest of a long place, shown on a tap.
    var more: (words: String, act: () -> Void)? = nil
    /// **A PLACE THAT FOLDS:** its mark (an asset's name), the
    /// grey word beside its name and what it holds, as From's row draws a
    /// place. Read only by a grid that `folds`.
    var mark: String? = nil
    var word: String? = nil
    /// The word is a count ("4 tokens"): said only while the place is
    /// folded, since open its tokens are counted by eye (Fable's review).
    var wordCounts = false
    var total: String? = nil
    /// Said beside a place card's name (`MovePlaceCards`): what you have for
    /// it, or the way to get some.
    var fact: String? = nil
    /// A place with one thing to pick goes there itself and never opens.
    var act: (() -> Void)? = nil
}

/// **EVERY TOKEN LIST IN MOVE IS THIS ONE (user, 2026-11-19: "make
/// it consistent", "it shouldn't be hand rolled on any screen in move").** A
/// token and its network are one pick: each place under its title, each
/// token Home's own row (`TokenRowLabel`). No Move screen lays a
/// token list out by hand (`move-token-grid-audit.py`).
struct MoveTokenGrid: View {
    let places: [MoveTokenPlace]
    /// **PLACES FOLD (user, 2026-11-28: "for choosing token its
    /// that i have a long list", "like it is on our home page. public title
    /// then base ethereum robinhood then private title and those places which
    /// are tap to open").** Each place is a row: its mark, name, word and
    /// total, its tokens under its name.
    /// **EVERY PLACE STARTS OPEN (user, 2026-12-08: "network first makes it
    /// easier to scan… they could start expanded… long lists of tokens blur
    /// together").** The place is the list's grouping, not a door: a tap
    /// folds one away, and nothing dims.
    var folds = false
    /// Every place open: a search's results are never behind a fold.
    var allOpen = false
    /// The places you folded away.
    @State private var shut: Set<String> = []

    var body: some View {
        let shown = places.filter { !$0.choices.isEmpty }
        // **NO NETWORK TITLES:** a face's badge says its network,
        // so a place is one grid in the order its caller gives (by worth).
        // A place's title only where there are two places.
        // A folding list names its one place too: Swap's second
        // list on one network is still "Public" over that network's line.
        let titled = shown.count > 1 || (folds && shown.contains { $0.group != nil })
        // **ONE FLIGHT KEY, ONE ROW (2026-11-25, user: "some of the tokens
        // are also not showing").** ETH on Ethereum stands under your public
        // account AND under Privacy Pools; two marks under one matched key
        // hid one of them. The first row with a key keeps the flight.
        // **AND NEVER THE PICK'S (2026-12-12, user's screenshot):** USDC on
        // Ethereum is held in Privacy Pools too, and that row's mark under
        // the chip's key threw From up over the title.
        var seen = Set(shown.flatMap(\.choices).filter(\.picked)
            .map { MoveFlight.key(symbol: $0.symbol, network: $0.network) })
        let flies: Set<String> = Set(shown.flatMap(\.choices).compactMap { c in
            seen.insert(MoveFlight.key(symbol: c.symbol, network: c.network)).inserted ? c.id : nil
        })
        let pickedID = shown.flatMap(\.choices).first(where: \.picked)?.id
        ScrollViewReader { proxy in
        DSBubbleStack {
            ForEach(Array(shown.enumerated()), id: \.element.id) { n, place in
                let grouped = shown.contains { $0.group != nil }
                let folding = folds && titled && grouped && !allOpen
                let isOpen = !folding || !shut.contains(place.id)
                // Home's side head: bold, a label; the group's
                // word when places are grouped, else the place's.
                let head: (String, Color)? = !titled ? nil
                    : grouped ? place.group.flatMap { g in n == 0 || shown[n - 1].group != g ? (g, DS.textPrimary) : nil }
                    : place.title.map { ($0, place.ink) }
                if let head {
                    // The list's head, as `listHeader` draws it.
                    // A group's word is the pad's word, grey (user,
                    // 2026-12-06: "the pad and the list below it don't
                    // seem to go together"); a place's own title keeps its ink.
                    Text(verbatim: head.0)
                        .dsText(grouped ? .label15 : .heading20)
                        .fontWeight(grouped ? .medium : .bold)
                        .foregroundStyle(grouped ? DS.textSecondary : head.1)
                        .padding(.bottom, grouped ? 0 : MoveDeck.headGap)
                        // A group's word stands on the page over its
                        // places' bubbles, so it steps in as they do.
                        .padding(.leading, grouped ? DSBubble.markEdge + DSBubble.outset : DSBubble.markEdge)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                        .containerValue(\.bubbleHead, true)
                        .containerValue(\.bubbleLoose, grouped)
                }
                if folding, let title = place.title, place.choices.count == 1, place.rule == nil, place.more == nil,
                   let c = place.choices.first {
                    // **ONE TOKEN, ONE ROW (Fable's Move review, 2026-12-09):**
                    // a place holding one token is one row, never a head
                    // over one child. **THE PLACE LEADS IT (user, 2026-12-10:
                    // "my aztec account is showing as Weth"):** network
                    // first, as every other place in the list; the token and
                    // its amount are its grey word, and a tap picks it.
                    placeRow(place, title: title, open: false, lone: c)
                        .containerValue(\.bubbleHead, grouped)
                } else if folding, let title = place.title {
                    // **A BUBBLE A PLACE (2026-12-12, user: "ya do it"):**
                    // Private and Public are the words over them.
                    placeRow(place, title: title, open: isOpen)
                        .containerValue(\.bubbleHead, grouped)
                } else if titled, grouped, let title = place.title {
                    // A place under its group: Holdings' grey side head.
                    // The group head's rung: one kind of head in a list
                    // (the "One Move row" canvas, 2026-12-08).
                    Text(verbatim: title)
                        .dsText(.label15)
                        // The place's own ink, as it always drew: the old
                        // test against `DS.textPrimary` never matched (an
                        // adaptive `Color` equals no other).
                        .foregroundStyle(place.ink)
                        // Room over and under it, so it never touches the
                        // rows (2026-11-27, user, of Earn's "Tacit farms" line:
                        // "the text is touching need some space").
                        .padding(.top, DS.Space.s3)
                        .padding(.bottom, DS.Space.s2)
                        .accessibilityAddTraits(.isHeader)
                        .containerValue(\.bubbleHead, true)
                }
                if isOpen, let rule = place.rule {
                    Text(verbatim: rule).dsText(.body20).foregroundStyle(place.ink.opacity(0.75))
                }
                let lone = folding && place.title != nil && place.choices.count == 1 && place.rule == nil && place.more == nil
                ForEach(isOpen && !lone ? place.choices : []) { c in
                    choiceButton(c, flies: flies, nested: folding)
                        .containerValue(\.bubbleHead, grouped && place.title == nil && c.id == place.choices.first?.id)
                }
                if isOpen, let more = place.more {
                    Button {
                        withAnimation(DS.Motion.standard) { more.act() }
                        DSHaptic.selection()
                    } label: {
                        Text(verbatim: more.words).dsText(.body20).foregroundStyle(DS.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, MoveReceipt.listColumn)
                            .walletRowPitch()
                            .frame(minHeight: MoveDeck.listPitch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                }
            }
        }
        // **THE LIST OPENS ON YOUR PICK (Fable's Move review, 2026-12-09):**
        // USDC on Base was picked and the list opened on Tacit, the pick
        // under the fold. A search starts at its top.
        .task(id: allOpen) {
            guard !allOpen, let pickedID else { return }
            try? await Task.sleep(for: .milliseconds(80))
            // To the bottom edge: a pick already in view moves nothing.
            proxy.scrollTo(pickedID, anchor: .bottom)
        }
        }
    }

    private func choiceButton(_ c: MoveTokenChoice, flies: Set<String>, nested: Bool) -> some View {
        Button {
            c.act()
            DSHaptic.selection()
        } label: {
            Self.row(c, flies: c.flies && flies.contains(c.id))
                .frame(minHeight: MoveDeck.listPitch)
                // An open place's tokens stand under its name, not
                // its mark (2026-12-05 walk: Base's tokens read as
                // more places).
                .environment(\.moveListNested, nested)
                .padding(.leading, nested ? MoveReceipt.listColumn : 0)
        }
        .buttonStyle(RowPress())
        .disabled(c.dim)
        .opacity(c.dim ? 0.4 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [String(localized: "\(c.symbol) on \(c.network)"), c.sub, c.rate.map { String(localized: "Earns \($0) today") }, c.place].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityAddTraits(c.picked ? [.isButton, .isSelected] : .isButton)
        .id(c.id)
    }

    /// **A PLACE'S LINE IS THE TOKEN'S ROW (user, 2026-12-08, of the "One
    /// Move row" canvas: "build b").** One line on the receipt's grid, as
    /// `TokenRowLabel` draws a token: a 30pt mark in the list's column, the
    /// name, its grey word beside it, the total trailing at the token's own
    /// rung. It was a 40pt mark over two lines at a larger rung, so one list
    /// held two rows and a child's figure was bolder than its parent's.
    private func placeRow(_ place: MoveTokenPlace, title: String, open: Bool, lone: MoveTokenChoice? = nil) -> some View {
        // A lone token's place picks it: its word is the token and amount,
        // its figure the token's dollars.
        let word = lone.map { c in [c.symbol, c.line].compactMap { $0 }.joined(separator: " · ") } ?? place.word
        let total = lone.flatMap { c in c.sub.flatMap { $0.first == "$" ? $0 : nil } } ?? place.total
        return Button {
            DSHaptic.selection()
            if let lone { lone.act(); return }
            withAnimation(DS.Motion.standard) {
                if open { shut.insert(place.id) } else { shut.remove(place.id) }
            }
        } label: {
            HStack(alignment: .center, spacing: 0) {
                Group {
                    if let mark = place.mark {
                        Image(mark).resizable().scaledToFill()
                            .frame(width: DS.Mark.row, height: DS.Mark.row)
                            .clipShape(Circle())
                    }
                }
                .moveListLead()
                .accessibilityHidden(true)
                // **NOTHING IS CUT (owner, 2026-12-16: "we CANNOT have
                // truncation").** The name and its grey word on one line
                // when they fit; else the word under the name, at the line
                // size, as every row's second line stands.
                let shown = (place.wordCounts && open) ? nil : word
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        Text(verbatim: title).dsText(.heading20).foregroundStyle(DS.textPrimary)
                        if let shown { Text(verbatim: shown).dsText(.body20).foregroundStyle(DS.textSecondary) }
                    }
                    .fixedSize()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: title).dsText(.heading20).foregroundStyle(DS.textPrimary)
                        if let shown { Text(verbatim: shown).dsText(.subhead15).foregroundStyle(DS.textSecondary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if let total {
                    // Open, its tokens carry the figures: the place's sum
                    // goes grey, so the column never reads as sums counted
                    // twice (Fable's review); folded, it is the figure.
                    Text(verbatim: total).dsText(.price20).monospacedDigit().foregroundStyle(open ? DS.textSecondary : DS.textPrimary)
                        .lineLimit(1).fixedSize().layoutPriority(2)
                }
            }
            // No inset of its own: it stands on its group's edge, as the
            // head over it does (2026-12-08).
            .walletRowPitch()
            .frame(minHeight: MoveDeck.listPitch)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .disabled(lone?.dim ?? false)
        .opacity(lone?.dim == true ? 0.4 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [title, word, total].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityValue(Text(lone != nil ? "" : open ? "Open" : "Folded"))
        .accessibilityAddTraits(lone?.picked == true ? [.isButton, .isSelected] : .isButton)
    }

    /// **HOME'S ROW, NOT A TILE (amending the deck's tiles and
    /// the token grid's tiles; user, 2026-11-20, of tiles against rows: "i liked that
    /// we had token horizontal rows but understand its probably better on
    /// vertical rows").** The network is a word under the symbol, never a
    /// badge three ETHs differ by; dollars trail in bold. A line that is not
    /// a figure (a seller, "Unlisted") joins the network's line.
    static func row(_ c: MoveTokenChoice, flies: Bool = true) -> TokenRowLabel {
        let sub = c.sub ?? ""
        let figure = sub.first.map { $0 == "$" || $0.isNumber } ?? false
        let line = c.line ?? (c.place != nil ? [c.rate, c.place].compactMap { $0 }.joined(separator: " · ")
            : [figure || sub.isEmpty ? c.network : "\(c.network) · \(sub)", c.rate].compactMap { $0 }.joined(separator: " · "))
        return TokenRowLabel(symbol: c.symbol, line: line,
                             lineInk: !figure && !sub.isEmpty ? c.subInk ?? DS.textSecondary : DS.textSecondary,
                             figure: figure ? sub : c.door,
                             figureInk: !figure && c.door != nil ? DS.moveInk : c.subInk ?? DS.textPrimary,
                             picked: c.picked, grid: true, badge: c.place != nil ? c.badge : nil,
                             flightKey: flies ? MoveFlight.key(symbol: c.symbol, network: c.network) : nil)
    }
}

/// Five across, Home's app row folded into rows.
struct MoveDeckGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: 5),
                  alignment: .leading, spacing: DS.Space.s4) {
            content()
        }
        .padding(.vertical, DS.Space.s3)
    }
}

/// The keys' caret in the sentence: the pick's ink, the
/// figure's height, blinking unless Reduce Motion is on.
struct MoveCaret: View {
    var ink: Color = DS.moveInk
    /// The sentence's, or the field's smaller one.
    var width: CGFloat = 3
    var height: CGFloat = 34
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var on = true

    var body: some View {
        RoundedRectangle(cornerRadius: width / 2)
            .fill(ink)
            .frame(width: width, height: height)
            .opacity(still || on ? 1 : 0.15)
            .accessibilityHidden(true)
            .task {
                guard !still else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(530))
                    withAnimation(DS.Motion.swap) { on.toggle() }
                }
            }
    }
}


/// Whether the act's word is being held, for the sentence to fill with it.
/// One hold at a time: one Move page is up.
@MainActor @Observable final class MoveHoldState {
    static let shared = MoveHoldState()
    var held = false
    /// Money is being made private: from the hold until its place has it, or
    /// until it is let go or stops. The amount stands under dots throughout.
    var hides = false
    /// Where the thumb came down, on the screen.
    var at: CGPoint?
    /// The page up shows the card of a place money was just made private in:
    /// Done takes it home.
    @ObservationIgnored var madePrivate = false
}

/// **THE HOLD FILLS THE SENTENCE.** While the act is
/// held the sentence turns the pick's ink left to right, at the hold's own
/// pace; let go early and it drains. Reduce Motion fills it at once.
struct MoveHoldFill: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var fill: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                content
                    .colorMultiply(DS.moveInk)
                    .mask(alignment: .leading) {
                        GeometryReader { geo in Rectangle().frame(width: geo.size.width * fill) }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onChange(of: MoveHoldState.shared.held) { _, held in
                if held {
                    withAnimation(still ? nil : DS.Motion.progress(MoveDeck.hold)) { fill = 1 }
                } else {
                    withAnimation(DS.Motion.standard) { fill = 0 }
                }
            }
    }
}

extension View {
    func moveHoldFill() -> some View { modifier(MoveHoldFill()) }
}

/// **THE STEPS TICK UNDER THE RECEIPT.** While a public move
/// runs, the receipt stays where Ready drew it and its three steps stand
/// under it in the receipt's rows: Sign, Send, Arrive, each a circle to
/// come, a spinner while it runs, a tick once done. Done folds them into
/// the receipt's Arrived row.
struct MoveStageRows: View {
    let stage: YourAccountChain.Stage
    var coSigner = false

    private var current: Int {
        switch stage {
        case .preparing, .signing, .cosigning: 0
        case .sending: 1
        case .landing: 2
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<3, id: \.self) { i in
                let done = i < current
                MoveReceiptRow(title: done ? Self.done[i] : Self.running[i],
                               sub: i == 0 && stage == .cosigning ? String(localized: "Waiting for your co-signer") : nil,
                               ink: i > current ? DS.textTertiary : DS.textPrimary, paperLead: true) {
                    (done ? DSStepMark.done : i == current ? .now : .next).mark
                    .frame(width: MoveDeck.lead)
                    .accessibilityHidden(true)
                }
            }
        }
        .animation(DS.Motion.standard, value: current)
    }

    private static let running = [String(localized: "Signing"), String(localized: "Sending"), String(localized: "Arriving")]
    private static let done = [String(localized: "Signed"), String(localized: "Sent"), String(localized: "Arrived")]
}
