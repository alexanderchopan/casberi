import SwiftUI

/// **A MOVE'S RECEIPT IS A STRIP OF PAPER (user, 2026-12-05, of the canvas
/// "Review turns into a receipt": "i like the receipt with dark paper").**
/// One strip with a torn end, set a degree off straight, its facts name at
/// the left and answer at the right, set close. A move that just landed
/// feeds it up out of the foot in a printer's steps, tears it off, and
/// presses its stamp on: the one word that says how it ended.
///
/// The two things nothing else in the app draws, both here only and both
/// ruled on that canvas: a plate under content (the paper) and an outline
/// (the stamp's). No barcode ("the barcode is meaningless": the explorer's
/// door is a line of the receipt), and the stamp's word is said once, never
/// again under the amount.
struct MoveReceiptPaper<Content: View>: View {
    /// How it ended, pressed on once it is over; nil stamps nothing (a move
    /// still waiting, or one not seen yet, is not stamped: the honesty rule).
    let stamp: String?
    /// Feeds up from the foot once as it appears: a move that just landed.
    /// A receipt opened later lies as it was left.
    let prints: Bool
    /// How far down the stamp stands, so it clears the receipt's lead.
    let stampTop: CGFloat
    /// How far below its place the feed starts: past the foot for a page,
    /// a strip's own height for one fed out of the toast.
    let travel: CGFloat
    let onPrinted: () -> Void
    /// Set a degree off straight, as a receipt just torn off lies; a page's
    /// statement stands straight (Statement, 2026-12-07).
    let tilts: Bool
    /// The stamp's ink: the paper's own, green only when money came in
    /// (user, 2026-12-07: green means money in on every page, and "yes
    /// change move's too").
    let stampInk: Color
    let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fed: CGFloat
    @State private var torn: Bool
    @State private var stamped: Bool
    @State private var started = false

    init(stamp: String? = nil, prints: Bool = false, stampTop: CGFloat = MoveReceiptPaperMetrics.inset,
         travel: CGFloat = MoveReceiptPaperMetrics.travel, tilts: Bool = true,
         stampInk: Color = DS.textPrimary,
         onPrinted: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.tilts = tilts
        self.stampInk = stampInk
        self.stamp = stamp
        self.prints = prints
        self.stampTop = stampTop
        self.travel = travel
        self.onPrinted = onPrinted
        self.content = content()
        _fed = State(initialValue: prints ? 0 : 1)
        _torn = State(initialValue: !prints)
        _stamped = State(initialValue: !prints)
    }

    var body: some View {
        content
            // The paper keeps its own pitch on an airier page (B1).
            .environment(\.dsAiryRows, false)
            .padding(.horizontal, MoveReceiptPaperMetrics.inset)
            .padding(.top, MoveReceiptPaperMetrics.inset)
            .padding(.bottom, MoveReceiptPaperMetrics.inset + MoveReceiptTornEdge.depth)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { MoveReceiptTornEdge().fill(DS.receiptPaper).overlay(MoveReceiptFoot(edge: MoveReceiptTornEdge())) }
            // One layer, so the perforation's holes cut through the paper to
            // the page behind it.
            .compositingGroup()
            // The sheet's top edge catches the light; its face stays plain.
            .cardEdge(outline: MoveReceiptTornEdge())
            .overlay(alignment: .topTrailing) {
                if let stamp {
                    MoveReceiptStamp(word: stamp, ink: stampInk)
                        .scaleEffect(stamped ? 1 : 1.8)
                        .opacity(stamped ? 1 : 0)
                        .padding(.top, stampTop)
                        .padding(.trailing, MoveReceiptPaperMetrics.inset)
                }
            }
            .rotationEffect(.degrees(torn && tilts ? MoveReceiptPaperMetrics.tilt : 0))
            .modifier(MoveReceiptFeed(progress: fed, travel: travel))
            .onAppear(perform: print)
    }

    private func print() {
        guard prints, !started else { return }
        started = true
        guard !reduceMotion else {
            fed = 1
            torn = true
            stamped = true
            onPrinted()
            return
        }
        withAnimation(.linear(duration: MoveReceiptPaperMetrics.feedSeconds)) { fed = 1 }
        Task { @MainActor in
            // A tick as the lines come out, as a printer's head would.
            let ticks = 6
            for _ in 0..<ticks {
                DSHaptic.selection()
                try? await Task.sleep(for: .milliseconds(Int(MoveReceiptPaperMetrics.feedSeconds * 1000) / ticks))
            }
            withAnimation(DS.Motion.folder) { torn = true }
            try? await Task.sleep(for: .milliseconds(320))
            withAnimation(.easeIn(duration: 0.14)) { stamped = true }
            try? await Task.sleep(for: .milliseconds(140))
            if stamp != nil { DSHaptic.lift() }
            onPrinted()
        }
    }
}

enum MoveReceiptPaperMetrics {
    /// The paper's own margin.
    static let inset: CGFloat = DS.Space.s4
    /// A fact line's height: a line of `body20` and air enough that a white
    /// answer never runs into the grey name under it (owner, 2026-12-22, of
    /// a swap's slip at 30: "too busy … the white text blurs with the gray").
    static let lineHeight: CGFloat = 38
    /// Torn off by hand: a degree off straight.
    static let tilt: Double = -1.2
    static let feedSeconds: Double = 1.2
    /// The feed's steps, and how far below its place it starts (past the
    /// foot on any phone).
    static let steps: CGFloat = 20
    static let travel: CGFloat = 900
}

/// The paper's outline: straight at the top and sides, torn into teeth at
/// its end.
struct MoveReceiptTornEdge: Shape {
    static let depth: CGFloat = 7
    private static let tooth: CGFloat = 13

    /// **THE PAPER HAS THE BUBBLES' SHOULDERS (user, 2026-12-10, canvas
    /// "The chat look, across the app", A1).** Its top corners take
    /// `DSBubble.radius`, so the slip under Move's bubbles, Transactions'
    /// and Statement's heads and the toast read as one family; the torn end
    /// stays square, as torn paper is. Every paper draws its top here: the
    /// left side up, both shoulders, the right side down to `maxY`.
    static func shoulders(in rect: CGRect) -> Path {
        let r = min(DSBubble.radius, rect.width / 2, max(0, rect.height - depth) / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY),
                 tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: r)
        p.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
                 tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: r)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return p
    }

    func path(in rect: CGRect) -> Path {
        var p = Self.shoulders(in: rect)
        let teeth = max(1, Int((rect.width / Self.tooth).rounded()))
        let step = rect.width / CGFloat(teeth)
        for n in 0..<teeth {
            let x = rect.maxX - CGFloat(n) * step
            p.addLine(to: CGPoint(x: x - step / 2, y: rect.maxY - Self.depth))
            p.addLine(to: CGPoint(x: x - step, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}

/// **TORN PAPER LIFTS AT ITS FOOT (owner, 2026-12-23, of the canvas "Home
/// card, elevated": the fold, grain and mottle were turned down, "less like
/// paper and more like a fuzzy monitor"; the foot stayed).** The last of the
/// strip curls up off the page: a soft shade over the tear, then the teeth a
/// step lighter where they catch the light. Shape alone says paper on a dark
/// page; no texture is drawn. Every torn paper lays it over its fill, cut to
/// its own outline.
struct MoveReceiptFoot<Edge: Shape>: View {
    let edge: Edge
    /// How much of the strip's end lifts.
    static var reach: CGFloat { 34 }
    private static var shade: Color { Color.adaptive(dark: "#00000047", light: "#00000014") }
    private static var lit: Color { Color.adaptive(dark: "#ffffff12", light: "#ffffff99") }

    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0),
                               .init(color: Self.shade, location: 0.55),
                               .init(color: .clear, location: 0.8),
                               .init(color: Self.lit, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: Self.reach)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .clipShape(edge)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// **A RECEIPT IS PERFORATED WHERE ITS STUB TEARS OFF (owner, of the canvas
/// "Skeuomorphism in Casberi", picking C of three textures).** A row of
/// holes from edge to edge, between the amount and the facts under it, each
/// punched through to the page. Grain was turned down on this paper as "a
/// fuzzy monitor": on a black screen noise reads as a fault, so the paper's
/// one texture is structure, drawn where no words stand.
struct MoveReceiptPerforation: View {
    private static let hole: CGFloat = 4
    private static let pitch: CGFloat = 12

    var body: some View {
        Canvas { context, size in
            let count = max(1, Int((size.width / Self.pitch).rounded(.down)))
            let step = size.width / CGFloat(count)
            for n in 0..<count {
                let x = step * (CGFloat(n) + 0.5) - Self.hole / 2
                context.fill(Path(ellipseIn: CGRect(x: x, y: 0, width: Self.hole, height: Self.hole)),
                             with: .color(.black))
            }
        }
        .frame(height: Self.hole)
        // Out to the paper's own edges, past its margin.
        .padding(.horizontal, -MoveReceiptPaperMetrics.inset)
        .blendMode(.destinationOut)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// How the move ended, as an inked stamp: its word inside its own outline,
/// pressed on at an angle. The paper's own ink; green only when money came
/// in (user, 2026-12-07, reversing 2026-12-05's green for every success:
/// on every page green means money in). Never the pick's pink: that is a
/// thing to tap, and the explorer's door under it is one.
struct MoveReceiptStamp: View {
    let word: String
    var ink: Color = DS.textPrimary

    var body: some View {
        Text(verbatim: word)
            .dsText(.heading20)
            .foregroundStyle(ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, DS.Space.s3)
            .padding(.vertical, DS.Space.s1)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ink, lineWidth: 3))
            .rotationEffect(.degrees(-9))
    }
}

/// One line of the paper: its name grey at the left, its answer at the
/// right, a mark before the answer where it has one.
struct MoveReceiptPaperLine<Mark: View>: View {
    let name: String
    var value: String?
    var ink: Color = DS.textPrimary
    @ViewBuilder var mark: () -> Mark
    /// The line's pitch grows with the type (design pass D20): at the
    /// first accessibility size a fixed pitch let two lines touch.
    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1

    var body: some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            Text(verbatim: name)
                .dsText(.body20)
                .foregroundStyle(value == nil ? ink : DS.textSecondary)
                .lineLimit(value == nil ? 2 : 1)
            if let value {
                Spacer(minLength: DS.Space.s2)
                mark()
                Text(verbatim: value)
                    .dsText(.body20)
                    .foregroundStyle(ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: MoveReceiptPaperMetrics.lineHeight * typeScale, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

extension MoveReceiptPaperLine where Mark == EmptyView {
    init(name: String, value: String? = nil, ink: Color = DS.textPrimary) {
        self.init(name: name, value: value, ink: ink) { EmptyView() }
    }
}

/// The paper comes out in steps, as a printer feeds it: `progress` runs
/// 0…1 evenly and the paper moves only on each step.
private struct MoveReceiptFeed: ViewModifier, Animatable {
    var progress: CGFloat
    let travel: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let stepped = (progress * MoveReceiptPaperMetrics.steps).rounded(.down) / MoveReceiptPaperMetrics.steps
        content.offset(y: (1 - min(1, stepped)) * travel)
    }
}
