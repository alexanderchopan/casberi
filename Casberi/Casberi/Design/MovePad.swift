import SwiftUI

/// **SEND AND SWAP ARE A PAD (prd §2076, user, 2026-12-05: "i want to go with
/// A. i like it").** Two sides on top, stacked in one well (`MovePadWell`); the
/// amount large in the middle with the keys under it; and, once answered, the
/// two sides said large on the receipt itself ("in the receipt it doesn't
/// really say what you are swapping or sending to"), the rest of it a step
/// down, as Holdings sizes what matters most.
enum MovePad {
    /// A side's pill: taller than a line's chip, half the page wide.
    static let pillHeight: CGFloat = 52
    /// The mark at a pill's end.
    static let pillMark: CGFloat = 32
    /// A side's row in the well.
    static let rowHeight: CGFloat = 60
    /// The gap between the well's two rows, and its corners there.
    static let seam: CGFloat = 3
    static let seamRadius: CGFloat = 6
    static let wellRadius: CGFloat = DS.Radius.widget
    /// The arrow's hole on the seam.
    static let arrowDisc: CGFloat = 30
    /// The word's column, so From's answer and To's start together, at the
    /// receipt's words column (`MoveReceipt.wordsColumn`): "Now" stands
    /// over "Uniswap", never between it and the sides' figures.
    static var wordWidth: CGFloat { MoveReceipt.wordsColumn - MoveReceipt.chipInset - DS.Space.s2 }
    /// A side said on the receipt: its mark.
    static let sideMark: CGFloat = 44
}

/// Where a side sits in the well: the seam's corners are tight, the well's
/// own are round.
enum MovePadSeat {
    case top, bottom, alone

    func shape() -> UnevenRoundedRectangle {
        let o = MovePad.wellRadius, i = MovePad.seamRadius
        return switch self {
        case .top: UnevenRoundedRectangle(topLeadingRadius: o, bottomLeadingRadius: i, bottomTrailingRadius: i, topTrailingRadius: o, style: .continuous)
        case .bottom: UnevenRoundedRectangle(topLeadingRadius: i, bottomLeadingRadius: o, bottomTrailingRadius: o, topTrailingRadius: i, style: .continuous)
        case .alone: UnevenRoundedRectangle(topLeadingRadius: o, bottomLeadingRadius: o, bottomTrailingRadius: o, topTrailingRadius: o, style: .continuous)
        }
    }
}

/// **ONE WELL (user, 2026-12-05: "i like B", "build B for all of move").**
/// The sides stack, From over To, as two rows of one well: a thin seam
/// between them, an arrow on it saying which way the money goes. The seam
/// is a gap, never a line.
struct MovePadWell<Rows: View>: View {
    /// Two rows stand in it: the arrow rides their seam.
    var joined = true
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        VStack(spacing: MovePad.seam) { rows() }
            .overlay {
                if joined {
                    Circle()
                        .frame(width: MovePad.arrowDisc, height: MovePad.arrowDisc)
                        .blendMode(.destinationOut)
                        .allowsHitTesting(false)
                }
            }
            .compositingGroup()
            .overlay {
                if joined {
                    Image(systemName: "arrow.down")
                        .dsGlyph(.caption, weight: .bold)
                        .foregroundStyle(DS.textSecondary)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// One side of the move, a row of the well: its word, what it holds, its
/// mark at the end (prd §2073).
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
    let action: () -> Void

    var body: some View {
        Button {
            action()
            DSHaptic.selection()
        } label: {
            HStack(spacing: DS.Space.s2) {
                Text(verbatim: word)
                    .dsText(.fact15)
                    .foregroundStyle(tone == .open ? DS.pickInk : DS.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: MovePad.wordWidth, alignment: .leading)
                if let glyph {
                    Image(systemName: glyph)
                        .dsGlyph(.caption, weight: .semibold)
                        .accessibilityHidden(true)
                }
                Text(verbatim: text)
                    .dsText(.heading20)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let face {
                    face.frame(width: MovePad.pillMark, height: MovePad.pillMark)
                } else if let mark {
                    MoveRowMark(token: mark.token, network: mark.network, brand: mark.brand, size: MovePad.pillMark)
                        .padding(.trailing, mark.network != nil && mark.token != nil ? MovePad.pillMark / 6 : 0)
                }
            }
            .foregroundStyle(ink)
            .padding(.leading, MoveReceipt.chipInset)
            .padding(.trailing, (mark != nil || face != nil) ? 14 : MoveReceipt.chipInset)
            .frame(maxWidth: .infinity, minHeight: MovePad.rowHeight, maxHeight: MovePad.rowHeight)
            .background(tone == .open ? DS.fillStrong : DS.fillFaint, in: seat.shape())
            .contentShape(seat.shape())
        }
        .buttonStyle(PressSpring())
        .disabled(disabled)
        .accessibilityLabel(Text(verbatim: "\(word), \(text)"))
        .accessibilityAddTraits(tone == .open ? [.isSelected] : [])
    }

    private var ink: Color {
        switch tone {
        case .empty: DS.textSecondary
        case .warn: DS.attentionInk
        case .aztec, .aztecOpen: DS.aztecInk
        case .open, .answered, .done: DS.textPrimary
        }
    }
}

/// **THE OPEN ROW IS THE SEARCH (prd §1931, in the well).** The row you
/// tapped keeps its place and its word, now the pick's ink, and the field
/// types where its answer stood; a tap on the word shuts it.
struct MovePadFieldRow<Field: View>: View {
    let word: String
    var seat: MovePadSeat = .alone
    /// A list's search wears the magnifier; a typed figure (When's price)
    /// does not.
    var searches = true
    let close: () -> Void
    @ViewBuilder let field: () -> Field

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Button {
                close()
                DSHaptic.selection()
            } label: {
                Text(verbatim: word)
                    .dsText(.fact15)
                    .foregroundStyle(DS.pickInk)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(minWidth: MovePad.wordWidth, minHeight: MovePad.rowHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressSpring())
            .accessibilityLabel(Text(verbatim: word))
            .accessibilityHint(searches ? Text("Closes the list") : Text("Closes the keys"))
            field()
            if searches {
                Image(systemName: "magnifyingglass")
                    .dsGlyph(.body, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, MoveReceipt.chipInset)
        .frame(maxWidth: .infinity, minHeight: MovePad.rowHeight, maxHeight: MovePad.rowHeight, alignment: .leading)
        .background(DS.fillStrong, in: seat.shape())
    }
}

/// **THE AMOUNT, LARGE (prd §2076).** The figure as it is typed, its unit a
/// step down, a caret while the keys are up; the unit it is typed in under
/// it, then what the figure means. Tapped, the keys go down.
struct MovePadAmount: View {
    let text: String
    var placeholder = false
    var warn = false
    var typing = true
    var disabled = false
    var unit: AnyView?
    var note: (text: String, ink: Color)?
    /// A private move under way: its figure goes under bars as the proof is
    /// made, or comes out from under them (`MovePrivateCover`).
    var cover: MovePrivateCover? = nil
    let action: () -> Void

    var body: some View {
        VStack(spacing: DS.Space.s3) {
            // The figure is words, not a tile: a tap on it raises or closes
            // the keys, with no fill to paint (hero-tint audit, prd §83).
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(verbatim: parts.figure)
                    .dsText(.price64)
                    .monospacedDigit()
                    .foregroundStyle(figureInk)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                    .overlay(alignment: .leading) {
                        if let cover, !placeholder { MovePrivateBars(figure: parts.figure, cover: cover) }
                    }
                    .layoutPriority(1)
                if typing {
                    MoveCaret(ink: warn ? DS.attentionInk : DS.pickInk, width: 3, height: 52)
                        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 6 }
                        .padding(.leading, 3)
                }
                if let u = parts.unit {
                    Text(verbatim: u)
                        .dsText(.heading24)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                        .padding(.leading, DS.Space.s2)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !disabled else { return }
                action()
                DSHaptic.selection()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: placeholder ? "0" : text))
            .accessibilityValue(cover?.said ?? Text(verbatim: ""))
            .accessibilityHint(typing ? Text("Closes the keys") : Text("Opens the keys"))
            .accessibilityAction { if !disabled { action() } }
            if let unit { unit }
            if let note {
                Text(verbatim: note.text)
                    .dsText(.fact15)
                    .foregroundStyle(note.ink)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .lineLimit(1...2)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.numericText())
                    .animation(DS.Motion.standard, value: note.text)
            }
        }
        .frame(maxWidth: .infinity)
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

/// **THE RECEIPT SAYS BOTH SIDES (prd §2076).** What leaves and where it
/// goes, each its mark and a large line over a grey one, an arrow between;
/// a tap on a side goes back to change it. No plate (prd §782).
struct MovePadSides: View {
    struct Side {
        let text: String
        let line: String
        var mark: MoveRowMark?
        var face: AnyView?
        var hint: Text
        let action: () -> Void
    }

    let from: Side
    let to: Side
    var disabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            side(from)
            Image(systemName: "arrow.down")
                .dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.textSecondary)
                .frame(width: MovePad.sideMark, height: DS.Space.s6)
                .accessibilityHidden(true)
            side(to)
        }
    }

    private func side(_ s: Side) -> some View {
        Button {
            s.action()
            DSHaptic.selection()
        } label: {
            HStack(spacing: 0) {
                Group {
                    if let face = s.face {
                        face.frame(width: MovePad.sideMark, height: MovePad.sideMark)
                    } else if let mark = s.mark {
                        MoveRowMark(token: mark.token, network: mark.network, brand: mark.brand, size: MovePad.sideMark)
                    } else {
                        Color.clear.frame(width: MovePad.sideMark, height: MovePad.sideMark)
                    }
                }
                // The words stand where the rows' under them do.
                .frame(width: MoveReceipt.wordsColumn, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: s.text)
                        .dsText(.heading40)
                        .foregroundStyle(DS.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(verbatim: s.line)
                        .dsText(.fact15)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .disabled(disabled)
        .accessibilityElement(children: .combine)
        .accessibilityHint(s.hint)
    }
}

/// **THE AMOUNT GOES UNDER BARS AS IT GOES PRIVATE (2026-12-06, user, of the
/// mock: "build them").** While a private move's proof is made on the phone,
/// a bar covers its figure one character at a time, a tick each, and the
/// last waits for the proof itself, so the bars never finish before the work
/// does. Coming out of a private place is the mirror: the figure goes under
/// at once and the bars lift from the right. Private to private stays under.
///
/// **WHAT IT CLAIMS (§83).** On Privacy Pools, Railgun and Tacit the deposit
/// itself can be read on the network; what goes dark is what the money does
/// next. So the bars stand for the balance from here on, the words around
/// them say "Private", and nothing says this deposit is hidden.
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

    /// The bars over `count` characters at `step` (0 at the start).
    func bars(count: Int, step: Int) -> Int {
        guard drawn, count > 0 else { return 0 }
        if from && to { return count }
        // The last bar (or the last lift) waits for the proof.
        let moved = proven ? count : min(step, count - 1)
        return to ? moved : count - moved
    }

    var said: Text? {
        guard drawn else { return nil }
        if from && to { return Text("Private") }
        return proven ? (to ? Text("Private") : Text("Public")) : Text("Making the proof")
    }
}

/// The bars themselves, laid over the figure character by character.
struct MovePrivateBars: View {
    let figure: String
    let cover: MovePrivateCover
    @State private var step = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seconds between bars, about the proof's pace on a phone (6–9 s).
    static let pace: Double = 0.65

    var body: some View {
        let chars = Array(figure)
        let shown = reduceMotion && !cover.proven ? (cover.to ? 0 : chars.count) : cover.bars(count: chars.count, step: step)
        // Twins of the figure's characters, invisible, each wearing its bar.
        HStack(spacing: 0) {
            ForEach(Array(chars.enumerated()), id: \.offset) { i, c in
                Text(verbatim: String(c))
                    .dsText(.price64)
                    .monospacedDigit()
                    .foregroundStyle(.clear)
                    .overlay {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(DS.textPrimary)
                            // On the digits' own height and a hair over each
                            // one's width: a glyph's ink runs past its advance,
                            // so any gap shows the digit's edge.
                            .padding(.vertical, 14)
                            .padding(.horizontal, -0.5)
                            .scaleEffect(x: i < shown ? 1 : 0, anchor: cover.to ? .leading : .trailing)
                            .animation(.easeOut(duration: 0.16), value: shown)
                    }
            }
        }
        .lineLimit(1)
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: shown) { was, now in if was != now { DSHaptic.selection() } }
        .task(id: cover) {
            guard cover.drawn, !cover.proven, !(cover.from && cover.to), !reduceMotion else { return }
            step = 0
            while !Task.isCancelled, step < chars.count - 1 {
                try? await Task.sleep(for: .seconds(Self.pace))
                if Task.isCancelled { return }
                step += 1
            }
        }
    }
}
