import SwiftUI

/// **WHAT YOU WATCH IS POSTED ON A BOARD.** Following, Watchlist and Risks are
/// three figures somebody else changes: a wallet's worth, a token's day, what a
/// scan found. They stand on one plate as the board such figures are posted
/// on, each digit on a flap of its own, and when a figure changes only the
/// flaps that changed turn. A figure that rolled whole said "this is new"
/// about digits that had not moved.
///
/// A flap stands off its plate: a step lighter than it, the light on its top
/// edge, the seam it folds on either side of the digit, and its lower leaf in
/// a little shade. A step darker than the plate, with the seam behind the
/// digit, the flaps were lost on the dark plate and the board read as a
/// second typeface and nothing more. Words stay words ("new"), and a currency
/// sign stands outside the flaps, small and raised as it is beside the balance.
struct HomeFlaps: View {
    let words: String
    let ink: Color
    @ScaledMetric(relativeTo: .body) private var wide: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var tall: CGFloat = 27
    /// From a flap's middle down to its digit's foot.
    @ScaledMetric(relativeTo: .body) private var foot: CGFloat = 7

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
                    HStack(spacing: 2) {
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
        // A name beside it stands on the digits' foot: taken from the raised
        // currency sign, money's rows stood higher than the others.
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + foot }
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

    /// Off the plate: your reply's grey in dark, the picked key's in light.
    /// White in light was lost on the near-white plate, and its seam stood
    /// alone under the digits like a line struck through them.
    static let face = Color.adaptive(dark: DSGrey.lifted, light: DSPale.key)
    static let seam = Color.adaptive(dark: "#000000", light: "#00000024")
    /// The lower leaf hangs below the fold, out of the light.
    static let under = Color.adaptive(dark: "#00000029", light: "#0000000a")
    private static let shape = RoundedRectangle(cornerRadius: DS.Radius.mark + 1, style: .continuous)
    /// A comma or a point takes half a flap, a percent sign a wider one.
    private var width: CGFloat { ",.".contains(char) ? wide * 0.55 : char == "%" ? wide * 1.3 : wide }

    var body: some View {
        Text(verbatim: String(char)).dsText(.price20).fontWeight(.heavy).foregroundStyle(ink)
            .monospacedDigit()
            .lineLimit(1).fixedSize()
            .frame(width: width, height: tall)
            .background {
                Self.shape.fill(Self.face)
                    .overlay(alignment: .bottom) { Rectangle().fill(Self.under).frame(height: tall / 2) }
                    // The seam it folds on, behind the digit: across it,
                    // the figure looked struck out.
                    .overlay { Rectangle().fill(Self.seam).frame(height: 1) }
                    .clipShape(Self.shape)
            }
            .cardEdge(Self.shape, light: KeyFace.light)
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
