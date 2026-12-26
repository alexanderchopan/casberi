import SwiftUI

/// **HOME'S DOORS ARE BUBBLES (owner, 2026-12-16: "i just worry that they
/// seem like things to read. or they need to be in bubbles"; retires the bare
/// word doors).** Accounts, Risks and Apps are places, each in the
/// widgets' own card, its dark grey and its told corner: on Home a dark card
/// opens something, and the lighter chips only filter what is under them.
///
/// A door changes only to say something: Risks takes the attention ink and
/// a count while a finding is unseen, and Accounts takes it while its setup
/// waits.
struct DSHomeDoor: View {
    enum Tone: Equatable {
        /// Nothing to say: the word alone.
        case rest
        /// Something waits on you behind this door.
        case attention
    }

    let name: String
    var tone: Tone = .rest
    /// How many wait behind it, after the word; nil draws none.
    var count: Int? = nil
    /// The doors share the row between them, as the widgets do; one that
    /// stands alone (a first run's Apps) is as wide as its word.
    var shares = true

    var body: some View {
        HStack(spacing: DS.Space.s1) {
            Text(verbatim: name)
            if let count, count > 0 {
                Text(verbatim: "\(count)").monospacedDigit()
            }
        }
        .dsText(.body20)
        .fontWeight(.medium)
        .foregroundStyle(tone == .attention ? DS.attentionInk : DS.textPrimary)
        .lineLimit(1)
        // **A DOOR IS NEVER SHRUNK OR CUT (2026-11-28, #563).** At the largest
        // text sizes the doors shrank by different amounts and then cut
        // ("Accou…"); the row wraps instead (`homeAccountLine`).
        .fixedSize()
        .padding(.horizontal, HomeWidgetShape.side)
        .padding(.vertical, DS.Space.s2)
        .frame(maxWidth: shares ? .infinity : nil, minHeight: DS.Hit.min, alignment: .leading)
        .background(HomeSlipPaper.fill, in: DSBubble.list())
        .contentShape(DSBubble.list())
        .animation(DS.Motion.standard, value: tone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        // "3 unseen", never a bare number (spec 2026-12-10).
        .accessibilityValue(count.flatMap { $0 > 0 ? Text("\($0) unseen") : nil } ?? Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
    }
}

/// A token face and its column, Move's tiles (Home's circles wore it until
/// 2026-12-14).
enum DSHomeCircleMetrics {
    /// The circle, and the column its word may fill. A seat's face since
    /// the head redesign (was `hero`, 60pt): five apps fit across a phone.
    static let face: CGFloat = DS.Face.seat
    static let column: CGFloat = 60
}
