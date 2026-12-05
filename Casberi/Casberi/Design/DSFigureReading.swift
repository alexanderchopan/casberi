import SwiftUI

/// **ONE NUMBER, ONE CAPTION (prd §936).** Every wallet-family tile's reading.
///
/// The pass before this (§920–§929) gave each tile three lines — caption,
/// figure, sentence — and the sentence was doing the chart's job ("reach 2 of
/// your 5", "Yours · quiet ones nothing reaches"). The user's read of it:
/// *"sometimes i feel it looks vibecoded"*. Apple's Health and Stocks put one
/// number over one small caption and let the drawing say the rest, so that is
/// the grammar now: `number` at `price40`, `caption` at `body17`. `alarm` is
/// the one fact that needs you, appended in the alarm ink — never a second
/// colour for decoration.
///
/// Only the reading clears the gear (§920); the figure under it takes the
/// whole width.
struct DSFigureReading: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let number: String
    let caption: String
    var alarm: String? = nil
    /// The number's ink — the change on a money line is the one place a
    /// number wears gain or loss (§936: red and green mean up and down).
    var numberInk: Color = DS.textPrimary
    /// The caption's ink: a line that says up or down wears the gain's or
    /// the loss's (prd §1809); every other caption is secondary.
    var captionInk: Color = DS.textSecondary
    /// The number is a door (prd §1838): a grey chevron stands after it, as
    /// every door wears one (§1815). The caller makes the reading a button.
    var opens = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: DS.Space.s2) {
            // A number takes `price40` (prd §766's rung for a number in a
            // lead); `heading24` beside a `body17` caption read as the same size.
            Text(number)
                .dsText(.price40)
                .foregroundStyle(numberInk)
                .monospacedDigit()
                // Rolls when its number changes, whoever changed it; in place
                // under Reduce Motion (prd §1379).
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion ? nil : ChartEntrance.roll, value: number)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if opens {
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
            }
            // The caption at the move line's rung (`body17`, secondary), so
            // every tile's second line matches the Home crown's.
            // No caption draws no line (user, 2026-09-26: "$26K" alone —
            // the list under the crown says what it is made of).
            if !caption.isEmpty || !(alarm ?? "").isEmpty {
                captionText
                    .dsText(.body17)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var captionText: Text {
        let base = Text(caption).foregroundStyle(captionInk)
        guard let alarm, !alarm.isEmpty else { return base }
        return base + Text(verbatim: " · ").foregroundStyle(DS.textTertiary)
            + Text(alarm).foregroundStyle(DS.destructiveInk)
    }
}
