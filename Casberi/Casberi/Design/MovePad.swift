import SwiftUI

/// **SEND AND SWAP ARE A PAD (prd §2076, user, 2026-12-05: "i want to go with
/// A. i like it").** Two sides on top, each its word over one wide pill; the
/// amount large in the middle with the keys under it; and, once answered, the
/// two sides said large on the receipt itself ("in the receipt it doesn't
/// really say what you are swapping or sending to"), the rest of it a step
/// down, as Holdings sizes what matters most.
enum MovePad {
    /// A side's pill: taller than a line's chip, half the page wide.
    static let pillHeight: CGFloat = 52
    /// The mark at a pill's end.
    static let pillMark: CGFloat = 32
    /// A side said on the receipt: its mark.
    static let sideMark: CGFloat = 44
}

/// One side of the move: its word, then its pill. The words lead and the mark
/// ends the pill, as every Move chip's do (prd §2073).
struct MovePadSide: View {
    let word: String
    let text: String
    var mark: MoveRowMark?
    var face: AnyView?
    /// A glyph before the words where there is no mark (a private place's lock).
    var glyph: String?
    var tone: MoveChipTone = .answered
    var disabled = false
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Text(verbatim: word)
                .dsText(.fact15)
                .foregroundStyle(DS.textSecondary)
                .padding(.leading, MoveReceipt.chipInset)
                .accessibilityHidden(true)
            Button {
                action()
                DSHaptic.selection()
            } label: {
                HStack(spacing: DS.Space.s2) {
                    if let glyph {
                        Image(systemName: glyph)
                            .dsGlyph(.caption, weight: .semibold)
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: text)
                        .dsText(.heading17)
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
                .padding(.trailing, (mark != nil || face != nil) ? 10 : MoveReceipt.chipInset)
                .frame(maxWidth: .infinity, minHeight: MovePad.pillHeight, maxHeight: MovePad.pillHeight)
                .background(tone == .open ? DS.fillStrong : DS.fillFaint, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(PressSpring())
            .disabled(disabled)
            .accessibilityLabel(Text(verbatim: "\(word), \(text)"))
            .accessibilityAddTraits(tone == .open ? [.isSelected] : [])
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ink: Color {
        switch tone {
        case .open: DS.pickInk
        case .empty: DS.textSecondary
        case .warn: DS.attentionInk
        case .aztec, .aztecOpen: DS.aztecInk
        case .answered, .done: DS.textPrimary
        }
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
