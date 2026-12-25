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
            // **A PAGE'S HEAD IS THE WALLET'S CARD (owner, 2026-12-23: "do
            // 1").** The width, corners and grey of Home's money card
            // (`HomeLensStack`), so a page opens on a card drawn from the
            // same wallet. It hugged its words in the feed's grey, and stood
            // at six widths across the pages; `wide` no longer changes it.
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(DS.Space.s4)
            .background(HomeLensStack.front, in: HomeLensStack.shape)
            .cardEdge(HomeLensStack.shape)
            // The bubble tapped on Home grows to here (`CardGrow`).
            .cardGrowTarget()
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
    var ink: Color = DS.textPrimary
    @State private var figure = FigureFlight.shared.carried

    var body: some View {
        DSOpening(wide: true) {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                if let figure {
                    DSTypedHead(caption: caption, figure: figure, ink: ink)
                } else {
                    Text(verbatim: caption).dsText(.label15).foregroundStyle(DS.textSecondary)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(DSSkeleton.shape).frame(width: 148, height: 40)
                }
                Text(verbatim: words).dsText(.label15).foregroundStyle(DS.textSecondary)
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
        (.heading20, DS.Space.s4, DS.Space.s3, 22),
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
                .background(DSBubble.lifted, in: DSBubble.says(rung.r, yours: true))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .disabled(act.waits)
        .bubbleArrives(1 + up, from: DSBubble.dealt)
    }
}

/// **WHERE YOU CAN GO ANSWERS ON YOUR SIDE (owner, 2026-12-15).** The pages a
/// page leads to, in one reply bubble, as Home's five places answer the
/// balance: the name, what stands there in grey, a chevron. Statement's
/// Places, Subscriptions and Fees; Holdings' Linked, Positions and NFTs. Only
/// a warning takes a colour.
struct DSReplyDoors: View {
    struct Door: Identifiable {
        let name: String
        var figure: String? = nil
        var ink: Color = DS.textSecondary
        /// Nil where there is nothing in it: the line stands and opens nothing.
        var open: (() -> Void)? = nil
        var id: String { name }
    }

    let doors: [Door]
    /// `step` where the page has no other grey this light (Statement).
    var fill: Color = DSBubble.lifted
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ForEach(doors) { door in
                if let open = door.open {
                    Button {
                        DSHaptic.selection()
                        open()
                    } label: { line(door) }
                    .buttonStyle(RowPress())
                } else {
                    line(door).accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s2)
        .background(fill, in: DSBubble.reply(HomeSlipPaper.corner))
        .bubbleArrives(1, from: DSBubble.dealt)
        .environment(\.dsThreadTrailing, true)
        .padding(.leading, HomeSlipPaper.short)
    }

    private func line(_ door: Door) -> some View {
        ViewThatFits(in: .horizontal) {
            row(door, fitted: true)
            // The largest sizes: the figure under its name, nothing cut. At
            // the rest a long warning gives a size, never the line.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Space.s1) {
                    name(door)
                    figure(door)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                row(door, fitted: false)
            }
        }
        .frame(minHeight: DSFeed.headHeight)
        .contentShape(Rectangle())
    }

    private func row(_ door: Door, fitted: Bool) -> some View {
        HStack(spacing: DS.Space.s2) {
            name(door).fixedSize()
            Spacer(minLength: 0)
            if fitted { figure(door).fixedSize() } else { figure(door) }
        }
    }

    private func name(_ door: Door) -> some View {
        Text(verbatim: door.name).dsText(.body20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.7)
    }

    private func figure(_ door: Door) -> some View {
        HStack(spacing: DS.Space.s2) {
            if let figure = door.figure {
                Text(verbatim: figure).dsText(.body20).monospacedDigit().foregroundStyle(door.ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            if door.open != nil {
                Image(systemName: "chevron.right")
                    .dsGlyph(.tick, weight: .bold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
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
