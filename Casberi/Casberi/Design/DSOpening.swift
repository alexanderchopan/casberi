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

/// An opening whose figure is still being read: its caption, the figure you
/// tapped to get here (`FigureFlight.carried`) or a bar its height, and what
/// it waits on. The bubble is the size the page's will be.
struct DSOpeningWaiting: View {
    let caption: String
    let words: String
    @State private var figure = FigureFlight.shared.carried

    var body: some View {
        DSOpening(wide: true) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                if let figure {
                    DSTypedHead(caption: caption, figure: figure)
                } else {
                    Text(verbatim: caption).dsText(.fact15).foregroundStyle(DS.textSecondary)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DSSkeleton.shape).frame(width: 148, height: 40)
                }
                Text(verbatim: words).dsText(.fact15).foregroundStyle(DS.textSecondary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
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

    /// In one line at the smallest rung, over something you read; two lines
    /// where the words do not fit, the last two always together.
    var line = false

    var body: some View {
        Group {
            if line {
                ViewThatFits(in: .horizontal) {
                    row(acts)
                    VStack(alignment: .trailing, spacing: DS.Space.s2) {
                        if acts.count > 2 { row(Array(acts.dropLast(2))) }
                        row(Array(acts.suffix(2)))
                    }
                    VStack(alignment: .trailing, spacing: DS.Space.s2) {
                        ForEach(acts) { bubble($0, rung: 0, up: 0) }
                    }
                }
            } else {
                VStack(alignment: .trailing, spacing: DS.Space.s2) {
                    ForEach(Array(acts.enumerated()), id: \.element.id) { i, act in
                        let up = acts.count - 1 - i
                        let step = pair && up == 1 ? 0 : up
                        bubble(act, rung: act.quiet ? 0 : max(0, min(largest, Self.rungs.count - 1) - step), up: up)
                    }
                }
            }
        }
        .environment(\.dsThreadTrailing, true)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .contain)
    }

    private func row(_ acts: [Act]) -> some View {
        HStack(spacing: DS.Space.s2) {
            ForEach(acts) { bubble($0, rung: 0, up: 0).fixedSize() }
        }
    }

    private func bubble(_ act: Act, rung i: Int, up: Int) -> some View {
        let rung = Self.rungs[i]
        return Button {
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
