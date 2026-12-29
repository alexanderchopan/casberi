import SwiftUI

/// **WHAT YOU WATCH IS POSTED ON A BOARD.** Following, Watchlist and Risks are
/// three figures somebody else changes: a wallet's worth, a token's day, what a
/// scan found. They stand on one plate as the board such figures are posted
/// on, each digit on a flap of its own, and when a figure changes only the
/// flaps that changed turn. A figure that rolled whole said "this is new"
/// about digits that had not moved.
///
/// A flap is a step darker than its plate, with the seam it folds on and no
/// more: no gloss and no shadow. Words stay words ("new"), and a currency sign
/// stands outside the flaps, small and raised as it is beside the balance.
struct HomeFlaps: View {
    let words: String
    let ink: Color
    @ScaledMetric(relativeTo: .body) private var wide: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var tall: CGFloat = 27

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.s1 + DS.Space.hair) {
            ForEach(Self.parts(words)) { part in
                switch part.kind {
                case .sign:
                    Text(verbatim: part.words).dsText(.label15).fontWeight(.heavy).foregroundStyle(ink)
                        .frame(height: tall, alignment: .top)
                        .padding(.trailing, -DS.Space.s1)
                case .word:
                    Text(verbatim: part.words).dsText(.price20).foregroundStyle(ink)
                case .flaps:
                    let cells = Array(part.words)
                    HStack(spacing: 1) {
                        // Named from the right, where the small digits are: a
                        // figure that grows a digit turns none of the others.
                        ForEach(Array(cells.enumerated()), id: \.offset) { n, one in
                            HomeFlap(char: one, ink: ink, wide: wide, tall: tall)
                        }
                        .id(cells.count)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    struct Part: Identifiable, Equatable {
        enum Kind { case sign, word, flaps }
        let id: Int
        let kind: Kind
        let words: String
    }

    /// Whether a figure has anything to post: a word alone, or a hidden
    /// balance's dots, stays as it is written.
    static func posts(_ words: String) -> Bool { words.contains(where: \.isNumber) }

    private static let marks: Set<Character> = [",", ".", "%", "+", "-", "−", "–"]

    /// A leading currency sign, then runs of digits and runs of words.
    static func parts(_ words: String) -> [Part] {
        var out: [Part] = []
        var rest = Substring(words)
        if let first = rest.first, first.isCurrencySymbol, rest.count > 1 {
            out.append(Part(id: 0, kind: .sign, words: String(first)))
            rest = rest.dropFirst()
        }
        var run = ""
        var flaps = false
        func close() {
            let said = flaps ? run : run.trimmingCharacters(in: .whitespaces)
            if !said.isEmpty { out.append(Part(id: out.count, kind: flaps ? .flaps : .word, words: said)) }
            run = ""
        }
        for one in rest {
            let flap = one.isNumber || marks.contains(one)
            if flap != flaps { close() }
            flaps = flap
            run.append(one)
        }
        close()
        return out
    }
}

/// One flap. It turns when what it shows changes, and only then.
private struct HomeFlap: View {
    let char: Character
    let ink: Color
    let wide: CGFloat
    let tall: CGFloat
    @Environment(\.accessibilityReduceMotion) private var still

    /// Set into the plate: its grey, darkened, whatever plate it is on.
    static let face = Color.adaptive(dark: "#0000008c", light: "#0000000f")
    static let seam = Color.adaptive(dark: "#000000", light: "#0000001a")
    /// A comma or a point takes half a flap, a percent sign a wider one.
    private var width: CGFloat { ",.".contains(char) ? wide * 0.55 : char == "%" ? wide * 1.3 : wide }

    var body: some View {
        Text(verbatim: String(char)).dsText(.price20).fontWeight(.heavy).foregroundStyle(ink)
            .monospacedDigit()
            .lineLimit(1).fixedSize()
            .frame(width: width, height: tall)
            .background {
                RoundedRectangle(cornerRadius: DS.Radius.mark, style: .continuous).fill(Self.face)
                    // The seam it folds on.
                    .overlay { Rectangle().fill(Self.seam).frame(height: 1) }
            }
            // Under Reduce Motion the digit changes where it stands.
            .keyframeAnimator(initialValue: 0.0, trigger: still ? " " : char) { flap, turned in
                flap.rotation3DEffect(.degrees(turned), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            } keyframes: { _ in
                KeyframeTrack {
                    MoveKeyframe(HomeFlapTurn.from)
                    CubicKeyframe(0, duration: HomeFlapTurn.time)
                }
            }
    }
}

private enum HomeFlapTurn {
    /// Edge on, then flat: the new digit comes down over the old.
    static let from = 86.0
    static let time = 0.28
}
