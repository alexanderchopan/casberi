import SwiftUI

/// **EVERY PAGE OPENS WITH ITS ANSWER (owner, 2026-12-15, the canvas
/// "Casberi, pushed further").** One bubble said to you, at the bubbles' edge,
/// holding the page's figure, its one fact and its chart, as Move's menu opens
/// on "Ready to move". It hugs its words; with a chart in it, it is `wide`.
/// What you pick from stands under it as chips (`DSRangeChips`), never inside.
///
/// Its words stand in the page's column: the bubble's padding is exactly what
/// `dsOpeningEdge()` reaches past it.
struct DSOpening<Content: View>: View {
    var wide = false
    var spacing: CGFloat = DS.Space.s3
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content() }
            .environment(\.dsInOpening, true)
            .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
            .padding(DS.Space.s4)
            .background(DSBubble.quiet, in: DSBubble.told(HomeSlipPaper.corner))
            .bubbleArrives(0, from: DSBubble.dealt, once: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
    }
}

/// **WHAT YOU CAN DO IS ON YOUR SIDE (owner, 2026-12-15).** A page's or a
/// sheet's verbs as replies, trailing, as Move's menu sets its own: the last
/// is the likeliest and the largest, nearest the thumb, and each one above it
/// steps down the ramp. Grey, never pink: pink is Move and what is new.
struct DSReplyActs: View {
    struct Act: Identifiable {
        let id: String
        let word: String
        /// Its word said in the quiet ink: Share, the older act.
        var quiet = false
        /// A state word in place of a verb, waiting its turn.
        var waits = false
        let act: () -> Void

        init(_ word: String, id: String? = nil, quiet: Bool = false, waits: Bool = false,
             act: @escaping () -> Void) {
            self.id = id ?? word
            self.word = word
            self.quiet = quiet
            self.waits = waits
            self.act = act
        }
    }

    let acts: [Act]
    /// The largest rung the last act takes: a post's is a screen's one act,
    /// a page's stands over rows and stays a step under them.
    var largest = 2
    /// The last two share the largest rung, as Move's Send and Swap do.
    var pair = false

    /// The rungs from the foot up: type, then air at the sides and over.
    private static let rungs: [(text: DSTextStyle, h: CGFloat, v: CGFloat, r: CGFloat)] = [
        (.heading17, DS.Space.s4, DS.Space.s3, 22),
        (.heading20, 18, 14, 24),
        (.heading24, 20, DS.Space.s4, 26),
        (.heading28, DS.Space.s6, 18, HomeSlipPaper.corner),
    ]

    var body: some View {
        VStack(alignment: .trailing, spacing: DS.Space.s2) {
            ForEach(Array(acts.enumerated()), id: \.element.id) { i, act in
                let up = acts.count - 1 - i
                let step = pair && up == 1 ? 0 : up
                let rung = Self.rungs[act.quiet ? 0 : max(0, min(largest, Self.rungs.count - 1) - step)]
                Button {
                    DSHaptic.selection()
                    act.act()
                } label: {
                    Text(verbatim: act.word)
                        .dsText(rung.text)
                        .foregroundStyle(act.quiet || act.waits ? DS.textSecondary : DS.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentTransition(.opacity)
                        .padding(.horizontal, rung.h)
                        .padding(.vertical, rung.v)
                        .background(DSBubble.lifted, in: DSBubble.reply(rung.r))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .disabled(act.waits)
                .bubbleArrives(1 + up, from: DSBubble.dealt)
            }
        }
        .environment(\.dsThreadTrailing, true)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Out to the bubbles' edge from a row or a head in the page's column.
    func dsOpeningEdge() -> some View {
        padding(.horizontal, HomeSlipPaper.margin - DSRoomChassis.rowInset)
    }
}

extension EnvironmentValues {
    /// Inside a page's opening bubble: a head takes its words' width.
    @Entry var dsInOpening = false
}
