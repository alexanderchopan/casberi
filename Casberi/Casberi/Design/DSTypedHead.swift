import SwiftUI

/// **A PAGE'S HEAD AS TYPE (2026-12-07, the canvas "Activity and its sub
/// pages": "one head, one row, one slip a page").** What the figure is, the
/// figure at `price40`, and one line that says what the figure cannot:
/// "In 10 linked accounts" / "$32,892" / "$17,452 of it at Chase";
/// "ETH today" / "+2.1%" / "Moved most of the 5 tokens you watch". Any of
/// the three but the figure may be left out.
///
/// The one template for it (user, 2026-12-07: "as long as we follow a rule
/// and don't hand roll"): Linked's head and the Watchlist's compose this.
/// `DSFigureReading` is the older grammar, the number over its caption, for
/// a box whose figure is a count.
struct DSTypedHead: View {
    var caption: String? = nil
    let figure: String
    /// The figure's ink: gain or loss where the figure is a change (§936).
    var ink: Color = DS.textPrimary
    var line: String? = nil

    /// The opening's figure, the far end of a trip from Home (`FigureFlight`).
    static let place = "opening"

    @Environment(\.dsInOpening) private var inOpening
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            if let caption {
                Text(verbatim: caption)
                    .dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
            }
            Text(verbatim: figure)
                .dsText(.price40).monospacedDigit().foregroundStyle(ink)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion ? nil : ChartEntrance.roll, value: figure)
                .lineLimit(1).minimumScaleFactor(0.6)
                .figurePlace(Self.place, figure: inOpening ? figure : nil, ink: ink)
            if let line {
                Text(verbatim: line)
                    .dsText(.label15).foregroundStyle(DS.textSecondary)
                    // Large text takes a second line before it is cut.
                    .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // In a page's opening the bubble hugs these words (`DSOpening`).
        .frame(maxWidth: inOpening ? nil : .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
