import SwiftUI

/// A step's state, drawn in a step's lead: done, under way, waiting, failed,
/// or a numbered step not yet reached. One drawing for every list of steps
/// (Send privately, Your account's send, Aztec's way in).
enum DSStepMark: Equatable {
    case done
    case now
    case next
    case failed
    /// A numbered step: `lit` is the one to do next, in `ink`.
    case numbered(Int, lit: Bool, ink: Color)

    /// The lead column every step row draws its mark in.
    static let column: CGFloat = 24

    @ViewBuilder var mark: some View {
        switch self {
        case .done:
            Image(systemName: "checkmark.circle.fill").dsGlyph(.body).foregroundStyle(DS.confirm)
        case .now:
            DSSpinner(size: .small)
        case .next:
            Image(systemName: "circle").dsGlyph(.body, weight: .regular).foregroundStyle(DS.textTertiary)
        case .failed:
            Image(systemName: "exclamationmark.circle.fill").dsGlyph(.body).foregroundStyle(DS.attention)
        case .numbered(let n, let lit, let ink):
            if lit {
                Image(systemName: "\(n).circle").dsGlyph(.body).foregroundStyle(ink)
            } else {
                Image(systemName: "\(n).circle").dsGlyph(.body, weight: .regular).foregroundStyle(DS.textTertiary)
            }
        }
    }
}

/// One step in a list of steps: its mark, its words, and a fact trailing
/// (a time, a progress, a limit). A row at the feed's pitch.
struct DSStepRow: View {
    let mark: DSStepMark
    let title: String
    var ink: Color = DS.textPrimary
    var lineLimit: Int = 1
    var fact: String? = nil

    var body: some View {
        HStack(spacing: DS.Space.s3) {
            mark.mark
                .frame(width: DSStepMark.column)
            Text(verbatim: title)
                .dsText(.heading17)
                .foregroundStyle(ink)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: lineLimit > 1)
            Spacer(minLength: DS.Space.s2)
            if let fact {
                Text(verbatim: fact).dsText(.body17).foregroundStyle(DS.textSecondary)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(minHeight: DSFeed.headHeight)
        .accessibilityElement(children: .combine)
    }
}
