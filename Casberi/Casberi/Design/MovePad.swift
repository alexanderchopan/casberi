import SwiftUI

/// **SEND AND SWAP ARE A PAD (user, 2026-12-05: "i want to go with
/// A. i like it").** Two sides on top, stacked in one well (`MovePadWell`); the
/// amount large in the middle with the keys under it; and, once answered, the
/// two sides said large on the receipt itself ("in the receipt it doesn't
/// really say what you are swapping or sending to"), the rest of it a step
/// down, as Holdings sizes what matters most.
enum MovePad {
    /// A side's pill: taller than a line's chip, half the page wide.
    static let pillHeight: CGFloat = 52
    /// The mark at a pill's end.
    static let pillMark: CGFloat = 40
    /// A side's row in the well. **ONE EDGE, ONE PITCH (Move review,
    /// 2026-12-09, "the from to bars look ill fitted or bolted on"):** every
    /// row the same height, its mark at the title's edge, no seam.
    /// What a shut row's two lines come to with their air, so an open row, a
    /// field, is no shorter and the cards under it never move.
    static let rowHeight: CGFloat = 65
    /// A choice alone in its well (When, Category): the same pitch.
    static let aloneHeight: CGFloat = 65
    /// The gap between the well's rows: none, the rows are bare.
    static let seam: CGFloat = 0
    /// Where a row's mark starts: the title's edge, so nothing reads as
    /// indented for a plate only the open row has.
    static let inset: CGFloat = 0
    /// The open row's plate reaches past its content this far on each side,
    /// a highlight behind the row, never a field it sits in.
    static let plateOutset: CGFloat = DS.Space.s3  // the paper's own outset: one edge for both (Fable, 2026-12-09)
    static let plateRadius: CGFloat = 14
    static let seamRadius: CGFloat = 6
    static let wellRadius: CGFloat = DS.Radius.card
    /// The arrow's hole on the seam.
    static let arrowDisc: CGFloat = 30
    /// The word's column, so From's answer and To's start together, at the
    /// receipt's words column (`MoveReceipt.wordsColumn`): "Now" stands
    /// over "Uniswap", never between it and the sides' figures.
    static var wordWidth: CGFloat { MoveReceipt.wordsColumn - MoveReceipt.chipInset - DS.Space.s2 }
    /// The leads' column: a mark and the room its network badge takes, so
    /// every row's words start together, badge or none.
    static var leadColumn: CGFloat { pillMark }
    /// A side said on the receipt: its mark, the pad's size, so the
    /// paper's marks stand under the rows' (review item 8).
    static let sideMark: CGFloat = pillMark
    /// The open row's plate stands this far inside its row, so the arrow
    /// between two rows is in clear air (review item 2).
    static let plateInset: CGFloat = 5
}

/// **EVERY SIDE IS A BUBBLE (owner, 2026-12-10, B1; retiring 2026-12-06's
/// "lets do bare").** Shut, it is the page's darkest grey; open, a step up
/// (2026-12-15), its word in the pick's ink.
struct MovePadPlate: View {
    let on: Bool
    @Environment(\.movePaper) private var paper

    var body: some View {
        DSBubble.list()
            // On Ready's slip a shut field is the slip's own grey: bare, never
            // a dark box on lighter paper (2026-12-15).
            .fill(on ? DSBubble.step : paper ? Color.clear : DSBubble.field)
            .padding(.vertical, MovePad.plateInset)
    }
}

/// Where a side sits in the well: the seam's corners are tight, the well's
/// own are round.
enum MovePadSeat {
    case top, middle, bottom, alone

    /// Its turn in the page's landing: From, then To, then the amount.
    var order: Int {
        switch self { case .top, .alone: 0; case .middle: 1; case .bottom: 2 }
    }

    func shape() -> UnevenRoundedRectangle {
        let o = MovePad.wellRadius, i = MovePad.seamRadius
        return switch self {
        case .top: UnevenRoundedRectangle(topLeadingRadius: o, bottomLeadingRadius: i, bottomTrailingRadius: i, topTrailingRadius: o, style: .continuous)
        case .middle: UnevenRoundedRectangle(topLeadingRadius: i, bottomLeadingRadius: i, bottomTrailingRadius: i, topTrailingRadius: i, style: .continuous)
        case .bottom: UnevenRoundedRectangle(topLeadingRadius: i, bottomLeadingRadius: o, bottomTrailingRadius: o, topTrailingRadius: i, style: .continuous)
        case .alone: UnevenRoundedRectangle(topLeadingRadius: o, bottomLeadingRadius: o, bottomTrailingRadius: o, topTrailingRadius: o, style: .continuous)
        }
    }
}

/// **ONE WELL (user, 2026-12-05: "i like B", "build B for all of move").**
/// The sides stack, From over To, an arrow between their marks saying which
/// way the money goes. **The rows stand on nothing (user, 2026-12-06, of the
/// canvas's "A2, four looks": "lets do bare")**: only the open one takes a
/// fill, so the well is the column of marks and words, never a slab.
struct MovePadWell<Rows: View>: View {
    /// Two rows stand in it: the arrow rides their seam.
    var joined = true
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        // No arrow (review 2026-12-09): From over To says the direction,
        // as the paper's sides do; the glyph had no air of its own.
        VStack(spacing: MovePad.seam) { rows() }
    }
}

/// One side of the move, a row of the well: its word, what it holds, its
/// mark at the end.
struct MovePadSide: View {
    let word: String
    let text: String
    var mark: MoveRowMark?
    var face: AnyView?
    /// A glyph before the words where there is no mark (a private place's lock).
    var glyph: String?
    var tone: MoveChipTone = .answered
    var disabled = false
    var seat: MovePadSeat = .alone
    /// What the row's answer means at its end: "You have 0.0842", "You get
    /// ≈ 191.92" (canvas "A2": the facts stand in their rows).
    var fact: MovePadFact? = nil
    /// A kept payment's ×, at the row's end outside its plate (2026-12-11,
    /// owner: several people stay bubbles in the well, as one does).
    var remove: (() -> Void)? = nil
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.movePaper) private var paper

    /// **THE NETWORK ON THE LABEL (user, 2026-12-09, of Fable's review:
    /// "i like the label"):** a token's network is a word beside From or
    /// To ("From · Base"), never the small square on its mark, which did
    /// not read as a name. A network with no name to give keeps its square.
    private var placeName: String? {
        guard let mark, mark.token != nil, let n = mark.network else { return nil }
        return MoveSentence.networkName(mark: n)
    }

    /// The label names the network, so the answer does not say it again
    /// ("From · Ethereum" over "USDC · Ethereum", walked 2026-12-15).
    private var answer: String {
        guard let placeName, text.hasSuffix(" · \(placeName)") else { return text }
        return String(text.dropLast(placeName.count + 3))
    }

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            pill.background { TravelMark(kind: .chip, open: tone == .open || tone == .aztecOpen, name: word) }
                .opacity(ChipTrade.shared.on ? 0 : 1)
            if let remove {
                Button {
                    remove()
                    DSHaptic.selection()
                } label: {
                    Image(systemName: "xmark").dsGlyph(.caption, weight: .semibold)
                        .foregroundStyle(DS.textSecondary)
                        .frame(width: DS.Hit.min, height: DS.Hit.min, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .disabled(disabled)
                // On the paper it keeps the lines' inset, off its edge.
                .padding(.trailing, paper ? DS.Space.s3 : 0)
                .accessibilityLabel(Text("Remove"))
            }
        }
    }

    private var pill: some View {
        Button {
            action()
            DSHaptic.selection()
        } label: {
            // **THE WORD OVER ITS ANSWER, THE MARK LEADING (user,
            // 2026-12-06, of the canvas's pad D: "D for sure"):** a taller
            // row, read as the lists under it are, mark then words.
            // **NOTHING IS CUT (owner, 2026-12-16):** where the label and
            // the fact do not fit one line ("To · Ethere…" beside "You get
            // ≈ 0.01554 ETH", walked 2026-12-17), the fact stands under the
            // answer, as at the accessibility sizes.
            ViewThatFits(in: .horizontal) {
                content(under: typeSize.isAccessibilitySize)
                content(under: true)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, MovePad.inset + MovePad.plateOutset)
            .padding(.trailing, wide ? 0 : DS.Space.s2)
            .padding(.vertical, MovePad.plateInset + DS.Space.s1)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: seat == .alone ? MovePad.aloneHeight : MovePad.rowHeight)
            .background { MovePadPlate(on: tone == .open) }
            .contentShape(MovePadSeat.alone.shape())
            .bubbleAnswers(text)
        }
        .buttonStyle(PressSpring())
        .bubbleArrives(seat.order)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(disabled)
        .accessibilityLabel(Text(verbatim: ([placeName.map { "\(word), \($0)" } ?? word, text] + (fact.map { [$0.word, $0.value] } ?? [])).joined(separator: ", ")))
        .accessibilityAddTraits(tone == .open ? [.isSelected] : [])
    }

    /// The mark, the word over its answer, and the fact beside it or, with
    /// `under`, under the answer.
    private func content(under: Bool) -> some View {
        HStack(spacing: DS.Space.s3) {
            Group {
                if let face {
                    face.frame(width: MovePad.pillMark, height: MovePad.pillMark)
                } else if let mark {
                    MoveRowMark(token: mark.token, network: placeName == nil ? mark.network : nil,
                                brand: mark.brand, size: MovePad.pillMark)
                } else {
                    MovePadLead(glyph: glyph)
                }
            }
            .frame(width: MovePad.leadColumn, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: placeName.map { "\(word) · \($0)" } ?? word)
                    .dsText(.label15)
                    .foregroundStyle(tone == .open ? DS.moveInk : DS.textSecondary)
                    .lineLimit(1)
                // **ONE RUNG, OPEN OR SHUT (Fable's Move review,
                // 2026-12-09, item 13):** a side still to choose is
                // quiet by its ink, never by its size, so opening the
                // row never makes its word jump.
                Text(verbatim: answer)
                    .dsText(.heading24)
                    .foregroundStyle(tone == .empty ? DS.textTertiary : ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                // At the accessibility sizes the fact stands under the
                // answer (item 12): beside it, "248.4 USDC" outgrew
                // the answer it explains.
                if let fact, under {
                    Text(verbatim: "\(fact.word) \(fact.value)")
                        .dsText(.label15).monospacedDigit()
                        .foregroundStyle(fact.warn ? DS.attentionInk : DS.textSecondary)
                }
            }
            .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
            if let fact, !under { fact.fixedSize() }
        }
    }

    /// A side with a fact at its end keeps the page's width, so the fact
    /// stands at the edge; any other is as wide as what it says.
    private var wide: Bool { fact != nil && !typeSize.isAccessibilitySize }

    private var ink: Color {
        switch tone {
        case .empty: DS.textSecondary
        case .warn: DS.attentionInk
        // Lime is Aztec's mark's, never its words (review item 13).
        case .aztec, .aztecOpen: DS.textPrimary
        case .open, .answered, .done: DS.textPrimary
        }
    }
}

/// **THE OPEN ROW IS THE SEARCH (in the well).** The row you
/// tapped keeps its place and its word, now the pick's ink, and the field
/// types where its answer stood; a tap on the word shuts it.
struct MovePadFieldRow<Field: View>: View {
    let word: String
    var seat: MovePadSeat = .alone
    /// A list's search wears the magnifier; a typed figure (When's price)
    /// does not.
    var searches = true
    /// A typed figure's own lead (When's clock), where there is no search.
    var glyph: String? = nil
    /// What the row already holds keeps its mark while it is searched
    /// (review 2026-12-09): opening a row never takes its identity away.
    var mark: MoveRowMark? = nil
    private var placeName: String? {
        guard let mark, mark.token != nil, let n = mark.network else { return nil }
        return MoveSentence.networkName(mark: n)
    }
    let close: () -> Void
    @ViewBuilder let field: () -> Field

    var body: some View {
        HStack(spacing: DS.Space.s3) {
            Group {
                if let mark {
                    // The network is a word on the label, as on a shut row.
                    MoveRowMark(token: mark.token, network: placeName == nil ? mark.network : nil,
                                brand: mark.brand, size: MovePad.pillMark)
                } else {
                    MovePadLead(glyph: searches ? "magnifyingglass" : glyph)
                }
            }
            .frame(width: MovePad.leadColumn, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    close()
                    DSHaptic.selection()
                } label: {
                    Text(verbatim: placeName.map { "\(word) · \($0)" } ?? word)
                        .dsText(.label15)
                        .foregroundStyle(DS.moveInk)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text(verbatim: word))
                .accessibilityHint(searches ? Text("Closes the list") : Text("Closes the keys"))
                field()
            }
        }
        .padding(.horizontal, MovePad.inset + MovePad.plateOutset)
        .padding(.vertical, MovePad.plateInset)
        .frame(maxWidth: .infinity, minHeight: seat == .alone ? MovePad.aloneHeight : MovePad.rowHeight, alignment: .leading)
        .background { MovePadPlate(on: true) }
    }
}

/// A row's lead where it has no mark: a faint disc, its glyph grey in it.
/// **NEVER EMPTY (Move review 2026-12-09, item 1):** an empty disc read as
/// a picture that failed to load; a side still to choose wears "+".
struct MovePadLead: View {
    var glyph: String?

    var body: some View {
        Circle().fill(DS.fillFaint)
            .frame(width: MovePad.pillMark, height: MovePad.pillMark)
            .overlay {
                Image(systemName: glyph ?? "plus")
                    .dsGlyph(.body, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
            }
            .accessibilityHidden(true)
    }
}

/// A row's fact at its end: a grey word over its figure, a step under the
/// answer so it never competes with it; amber when it stops the move.
struct MovePadFact: View {
    let word: String
    let value: String
    var warn = false
    /// The figure is a door (the amount's other unit): the flip glyph leads it.
    var flips = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            // The row's own two rungs, so both ends share their baselines
            // (review item 6); the figure grey, under the answer's weight.
            Text(verbatim: word)
                .dsText(.label15)
                .foregroundStyle(warn ? DS.attentionInk : DS.textSecondary)
                .lineLimit(1)
            HStack(spacing: DS.Space.s1) {
                if flips {
                    Image(systemName: "arrow.up.arrow.down")
                        .dsGlyph(.caption, weight: .semibold)
                        .foregroundStyle(DS.textSecondary)
                        .accessibilityHidden(true)
                }
                Text(verbatim: value)
                    .dsText(.heading24)
                    .foregroundStyle(warn ? DS.attentionInk : DS.textSecondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .animation(DS.Motion.standard, value: value)
    }
}

/// **THE AMOUNT (a row of the pad since 2026-12-06).** The
/// figure as it is typed, its unit beside it, a caret while the keys are up,
/// the unit it is typed in at the row's end, then what the figure means.
/// Tapped, the keys go down.
struct MovePadAmount: View {
    let text: String
    var placeholder = false
    var warn = false
    var typing = true
    var disabled = false
    var unit: AnyView?
    var note: (text: String, ink: Color)?
    /// A private move under way: its figure turns to dots while the proof is
    /// made and back once it is (`MovePrivateDots`).
    var cover: MovePrivateCover? = nil
    /// Its place in the well: under the sides, the well's last row.
    var seat: MovePadSeat = .alone
    /// Its lead: the unit it is typed in, the token's mark small in a disc,
    /// or "$" (canvas "A2"), so the column of marks runs on down the well.
    var lead: MoveRowMark? = nil
    var leadDollars = false
    /// No unit yet (From unanswered): the disc stands empty, as From's
    /// does, so the word keeps the fields' column (user, 2026-12-08: "not
    /// aligned"; it fell back to the marks' edge).
    var leadBlank = false
    /// Where its word starts at rest: under chip lines, at their labels'
    /// edge (user, 2026-12-07: "these rows aren't aligned"); open, the well
    /// keeps its inset.
    var restInset: CGFloat = MovePad.inset
    /// The figure in the other unit at the row's end; a tap flips to it
    /// (retiring the $ | token switch).
    var flip: (word: String, value: String, act: () -> Void)? = nil
    let action: () -> Void

    /// **THE AMOUNT IS A ROW OF THE PAD, AS WHEN IS (user, 2026-12-06:
    /// "like how 'when' is?", "yes").** Its word over its figure in a well
    /// of its own; open, the word turns the pick's ink and the caret stands
    /// in the figure, the $ | token switch at the row's end, what it means
    /// under it. No hero figure: the page reads one row shape, top to foot.
    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(spacing: DS.Space.s3) {
                if let flip {
                    // **THE LEAD IS THE SWITCH (user, 2026-12-09, of Fable's
                    // review: "amount: yes change it"):** where the figure
                    // has another unit, its disc flips to it. The token's
                    // mark here repeated From's, one row up.
                    Button {
                        flip.act()
                    } label: {
                        Circle().fill(DS.fillFaint)
                            .frame(width: MovePad.pillMark, height: MovePad.pillMark)
                            .overlay {
                                Image(systemName: "arrow.up.arrow.down")
                                    .dsGlyph(.body, weight: .semibold)
                                    .foregroundStyle(DS.moveInk)
                            }
                            .frame(width: MovePad.leadColumn, height: DS.Hit.min, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressSpring())
                    .disabled(disabled)
                    .accessibilityLabel(Text(verbatim: flip.word + ", " + flip.value))
                    .accessibilityHint(Text("Types the amount in the other unit"))
                } else if lead != nil || leadDollars || leadBlank {
                    Circle().fill(DS.fillFaint)
                        .frame(width: MovePad.pillMark, height: MovePad.pillMark)
                        .overlay {
                            // One rule (review item 1): the token's mark when
                            // the figure is in a token, else "$".
                            if let lead, !leadDollars {
                                MoveRowMark(token: lead.token, brand: lead.brand, size: MovePad.pillMark * 0.55)
                            } else {
                                Text(verbatim: "$").dsText(.heading20).foregroundStyle(DS.textSecondary)
                            }
                        }
                        .frame(width: MovePad.leadColumn, alignment: .leading)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Amount")
                        .dsText(.label15)
                        .foregroundStyle(typing ? DS.moveInk : DS.textSecondary)
                        .lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Group {
                            if let cover, !placeholder, cover.drawn {
                                MovePrivateDots(figure: parts.figure, cover: cover, ink: figureInk)
                            } else {
                                Text(verbatim: parts.figure)
                                    .dsText(.heading24)
                                    .monospacedDigit()
                                    .foregroundStyle(figureInk)
                                    .contentTransition(.numericText())
                            }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .layoutPriority(1)
                        if typing {
                            MoveCaret(ink: warn ? DS.attentionInk : DS.moveInk, width: 2, height: 24)
                                .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 3 }
                                .padding(.leading, 2)
                        }
                        if let u = parts.unit {
                            Text(verbatim: u)
                                .dsText(.heading24)
                                .foregroundStyle(DS.textSecondary)
                                .lineLimit(1)
                                .padding(.leading, DS.Space.s2)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !disabled else { return }
                    action()
                    DSHaptic.selection()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(verbatim: String(localized: "Amount") + ", " + (placeholder ? "0" : text)))
                .accessibilityValue(cover?.said ?? Text(verbatim: ""))
                .accessibilityHint(typing ? Text("Closes the keys") : Text("Opens the keys"))
                .accessibilityAction { if !disabled { action() } }
                // The other unit stands at the end as a fact; the lead flips.
                if let flip {
                    MovePadFact(word: flip.word, value: flip.value)
                        .fixedSize()
                        .accessibilityHidden(true)
                } else if let unit { unit }
            }
            // The figure never moves when its row opens.
            .padding(.horizontal, MovePad.inset + MovePad.plateOutset)
            .padding(.vertical, MovePad.plateInset)
            .frame(maxWidth: .infinity, minHeight: MovePad.rowHeight, alignment: .leading)
            // Bare at rest, as every row is; open, the one fill on the pad.
            .background { MovePadPlate(on: typing) }
            .bubbleArrives(seat.order)
            if let note {
                Text(verbatim: note.text)
                    .dsText(.label15)
                    .foregroundStyle(note.ink)
                    .monospacedDigit()
                    .lineLimit(1...3)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
                    .animation(DS.Motion.standard, value: note.text)
                    // In the figure's own column, never at the card's edge
                    // (walked 2026-12-15: Privacy Pools' "in your account").
                    .padding(.leading, MovePad.inset + MovePad.plateOutset
                             + (flip != nil || lead != nil || leadDollars || leadBlank ? MovePad.leadColumn + DS.Space.s3 : 0))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "0.05 ETH" is a figure and its unit; "$50" and "12.5" are a figure.
    private var parts: (figure: String, unit: String?) {
        if placeholder {
            if let space = text.lastIndex(of: " ") { return ("0", String(text[text.index(after: space)...])) }
            return (text.hasPrefix("$") ? "$0" : "0", nil)
        }
        guard let space = text.lastIndex(of: " ") else { return (text, nil) }
        let unit = String(text[text.index(after: space)...])
        guard unit.contains(where: \.isLetter) else { return (text, nil) }
        return (String(text[..<space]), unit)
    }

    private var figureInk: Color {
        if placeholder { return DS.textTertiary }
        return warn ? DS.attentionInk : DS.textPrimary
    }
}

/// **THE AMOUNT GOES TO DOTS WHILE IT GOES PRIVATE, AND COMES BACK (user,
/// 2026-12-20: the spinning digits "looks like an error"; "turning them into
/// the hidden dots and back to the numbers").** While a private move's proof
/// is made on the phone, its digits turn to dots one at a time from the left;
/// a pair of digits then surfaces and sweeps along the dots and back, slowly,
/// for as long as the proof takes; once it is made the dots turn back into
/// the figure, left to right. Every way it goes (into a private place, out,
/// private to private) reads the same. Retires 2026-12-08's spinning digits.
///
/// **WHAT IT CLAIMS.** On Privacy Pools, Railgun and Tacit the deposit
/// itself can be read on the network; what goes dark is what the money does
/// next. So the dots stand for the work, the words around it say "Private",
/// and nothing says this deposit is hidden.
struct MovePrivateCover: Equatable {
    /// The money leaves a private place.
    let from: Bool
    /// The money arrives in one.
    let to: Bool
    /// The proof is being made (or the move is otherwise under way).
    let working: Bool
    /// The proof is made: sending, or done.
    let proven: Bool

    /// A move that says its stage in words (Railgun's, Aztec's): under way
    /// once past Face ID and the co-signer, proven once done, since its
    /// proof and its send are one step.
    static func working(from: Bool, to: Bool, stage: String?, done: Bool) -> MovePrivateCover {
        let waiting = [String(localized: "Confirm with Face ID"), String(localized: "Waiting for your co-signer")]
        let busy = stage.map { !waiting.contains($0) } ?? false
        return MovePrivateCover(from: from, to: to, working: busy, proven: done)
    }

    /// Nothing to draw: not under way, or public to public.
    var drawn: Bool { (working || proven) && (from || to) }

    var said: Text? {
        guard drawn else { return nil }
        if from && to { return Text("Private") }
        return proven ? (to ? Text("Private") : Text("Public")) : Text("Preparing")
    }
}

/// The figure, its digits turned to dots while the proof is made and back
/// once it is (`MovePrivateCover`). Points, separators and the unit stay put.
/// Each digit is drawn in its own cell, the dot over the digit's own width,
/// so the figure never changes width.
struct MovePrivateDots: View {
    let figure: String
    let cover: MovePrivateCover
    let ink: Color
    var rung: DSTextStyle = .heading24
    /// Its place in what one hold covers: how many characters go before its
    /// own, and how many there are in all (the amount, then its dollars). Nil
    /// is a page whose hold covers nothing.
    var after = 0
    var of: Int? = nil
    /// Each digit is felt. The dollars go with the amount, so they are not.
    var ticks = true
    @Environment(\.moveEcho) private var echo
    /// How many characters from the left have turned to dots.
    @State private var dotted: Int
    /// How many of those, from the left, are back as digits.
    @State private var restored = 0
    /// The first of the two digits the sweep shows, while dotted.
    @State private var glint = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(figure: String, cover: MovePrivateCover, ink: Color, rung: DSTextStyle = .heading24,
         after: Int = 0, of: Int? = nil, ticks: Bool = true) {
        self.figure = figure
        self.cover = cover
        self.ink = ink
        self.rung = rung
        self.after = after
        self.of = of
        self.ticks = ticks
        // The hold covered it, and a page drawn anew as the work starts, or
        // as it stops, goes on from there: the amount never flashes back.
        let hold = MoveHoldState.shared
        let covered = of != nil && hold.hides && !cover.proven && (cover.drawn || !hold.held) && !UIAccessibility.isReduceMotionEnabled
        _dotted = State(initialValue: covered ? figure.count : 0)
    }

    /// Seconds between one more digit turning to a dot.
    static let dim: Double = 0.1
    /// Seconds between the sweep's steps.
    static let sweep: Double = 0.16
    /// Seconds between dots turning back once the proof is made.
    static let settle: Double = 0.09

    /// The room the figure has, and what its characters take.
    @State private var room: CGFloat = 0
    @State private var wide: CGFloat = 0

    var body: some View {
        // One line of text takes the room, so a long amount shrinks whole;
        // its characters stand over it at the same scale.
        Text(verbatim: figure).dsText(rung).monospacedDigit().lineLimit(1).hidden()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
            .overlay(alignment: .leading) {
                HStack(spacing: 0) {
                    ForEach(Array(figure.enumerated()), id: \.offset) { i, c in
                        cell(i, c)
                    }
                }
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { wide = $0 }
                .scaleEffect(room > 0 && room < wide * 0.97 ? room / wide : 1, anchor: .leading)
            }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: figure))
        // Its digits travel as one with the page they are on.
        .geometryGroup()
        .onChange(of: dotted) { was, now in if now == was + 1, ticks, !echo { DSHaptic.selection() } }
        .onChange(of: restored) { was, now in if now > was, ticks, !echo { DSHaptic.selection() } }
        .task(id: Turn(cover: cover, held: held)) { await run() }
    }

    private struct Turn: Equatable { let cover: MovePrivateCover; let held: Bool }
    /// The act is held, or has just been: its dots wait for the work.
    private var held: Bool { of != nil && MoveHoldState.shared.hides }

    private func isDot(_ i: Int, _ c: Character) -> Bool {
        guard c.isASCII, c.isNumber, i >= restored, i < dotted else { return false }
        // No sweep yet: every one of them is a dot, the first included.
        return glint < 0 || !(i == glint || i == glint + 1)
    }

    private func cell(_ i: Int, _ c: Character) -> some View {
        let dot = isDot(i, c)
        return ZStack {
            Text(String(c)).opacity(dot ? 0 : 1)
            if c.isASCII, c.isNumber { Text(verbatim: "•").opacity(dot ? 1 : 0) }
        }
        .dsText(rung)
        .monospacedDigit()
        .cardInked(ink)
        .animation(.easeInOut(duration: 0.18), value: dot)
    }

    /// Digits go one at a time as the hold fills, and come back, last first,
    /// if it is let go.
    private func followHold(_ count: Int) async {
        let beat = MoveDeck.privateHold / Double(max(1, of ?? count))
        if held {
            restored = 0
            glint = -1
            if dotted == 0, after > 0 { try? await Task.sleep(for: .seconds(beat * Double(after))) }
            while !Task.isCancelled, dotted < count {
                dotted += 1
                try? await Task.sleep(for: .seconds(beat))
            }
        } else {
            restored = 0
            glint = -1
            while !Task.isCancelled, dotted > 0 {
                dotted -= 1
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    private func run() async {
        let count = figure.count
        if of != nil, !cover.drawn, !reduceMotion { await followHold(count); return }
        guard cover.drawn, !reduceMotion, count > 0 else { dotted = 0; restored = 0; glint = -1; return }
        if cover.proven {
            // Never dotted here (reopened on a finished move): the figure.
            guard dotted > 0 else { restored = 0; return }
            glint = -1
            dotted = count
            while !Task.isCancelled, restored < count {
                try? await Task.sleep(for: .seconds(Self.settle))
                if Task.isCancelled { return }
                restored += 1
            }
            dotted = 0
            restored = 0
            return
        }
        restored = 0
        glint = -1
        while !Task.isCancelled, dotted < count {
            dotted += 1
            try? await Task.sleep(for: .seconds(Self.dim))
        }
        // After a hold the dots stand a moment before the sweep opens them.
        if of != nil { try? await Task.sleep(for: .seconds(0.6)) }
        // The sweep: two digits surface and travel to the right end and back.
        var at = 0
        var step = 1
        while !Task.isCancelled {
            glint = at
            try? await Task.sleep(for: .seconds(Self.sweep))
            if at + step < 0 || at + step > count - 2 { step = -step }
            at += step
            if count < 3 { at = 0 }
        }
    }
}
