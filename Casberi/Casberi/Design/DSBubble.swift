import SwiftUI

/// **MOVE SPEAKS IN BUBBLES (owner, 2026-12-10, of the canvas's B1: "b1 is
/// awesome", "lets continue with b1").** The Move menu became a thread: what
/// you are told stands left, what you say stands right. Its pages follow:
/// each field is a bubble, and each list is one bubble, so a page is a few
/// objects with edges, never a dozen loose rows, and a list can grow inside
/// its own bubble while the page scrolls as one stack.
///
/// **A WRITTEN EXCEPTION to "no plates" and "two pills" (prd §746, §782),
/// for Move alone:** Home, Activity and every room keep their bare rows.
enum DSBubble {
    /// A bubble you are told, or one at rest: a step up from the page.
    /// Light is a real step under the page's `#f2f2f7`: at `#ebebf0` the two
    /// were 1.06 apart and the bubble could not be seen (2026-12-15).
    static let quiet = Color.adaptive(dark: "#1c1c1e", light: "#e3e3e8")
    /// **WHAT YOUR APPS SAY IS A STEP DARKER (owner, 2026-12-15: "the darker
    /// gray … makes it more easy to scan, and gives the vibe of bubbles and
    /// no bubbles").** The feed's own bubbles, a list's grey in dark: still a
    /// bubble, quiet enough that the words lead. What asks something of you
    /// keeps `quiet`, so it stands out from the news; Home's money took this
    /// one later that day (`HomeSlipPaper.fill`).
    /// **WHITE IN LIGHT (2026-12-15),** as every list is (`SectionPanel.fill`):
    /// `#ebebf0` vanished on the grouped page, and an opening and the list
    /// under it are one paper in either theme.
    static let news = Color.adaptive(dark: "#121214", light: "#ffffff")
    /// Move's shut fields and lists: `news` in dark, and in light a grey,
    /// because Move's sheet is white itself.
    static let field = Color.adaptive(dark: "#121214", light: "#ebebf0")
    /// **A PAGE STARTS AT THE DARKEST GREY (owner, 2026-12-15, canvas
    /// "Casberi: darker grays": "i like the second row too the darker one").**
    /// A page's opening, Move's fields and its lists take `news`, as Home's
    /// money does; this is the one step up, for the field you are in and
    /// Statement's doors. Light keeps `lifted`'s own.
    static let step = Color.adaptive(dark: "#1c1c1e", light: "#dedee3")
    /// The open field, and a grey reply: the Move button's own grey.
    static let lifted = Color.adaptive(dark: "#2c2c2e", light: "#dedee3")
    /// A field's and a list's corner.
    static let radius: CGFloat = 22
    /// The air between two bubbles on a page.
    static let gap: CGFloat = DS.Space.s3
    /// How far a bubble's fill reaches past its content on each side, so
    /// marks and words keep the title's edge.
    static let outset: CGFloat = DS.Space.s3
    /// Where a row's mark starts inside its 40pt lead: a head inside a
    /// bubble starts there too, so the word and the marks under it share
    /// one edge.
    /// How long after a page opens its bubbles still land, and the beat
    /// between two of them.
    static let landWindow: TimeInterval = 0.7
    static let landStep: Double = 0.06
    /// Home's own step: slow enough that each bubble is seen to land.
    static let homeStep: Double = 0.12
    /// Home's bubbles start here and grow (`BubbleArrives.from`).
    static let dealt: CGFloat = 0.72
    static let markEdge: CGFloat = (MovePad.pillMark - MoveDeck.lead) / 2

    /// What you say: every corner round but the one nearest the thumb.
    static func reply(_ r: CGFloat = radius) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r,
                               bottomTrailingRadius: r / 4, topTrailingRadius: r, style: .continuous)
    }
    /// What you are told, and what you are asked.
    static func told(_ r: CGFloat = radius) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r / 4,
                               bottomTrailingRadius: r, topTrailingRadius: r, style: .continuous)
    }
    /// What you are told, in a run of bubbles from the same side.
    static func told(_ r: CGFloat, run: DSThreadRun) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: run.opens ? r : DSThreadRun.joined,
                               bottomLeadingRadius: run.ends ? r / 4 : DSThreadRun.joined,
                               bottomTrailingRadius: r, topTrailingRadius: r, style: .continuous)
    }
    /// The same run said from the other side: its mirror.
    static func reply(_ r: CGFloat, run: DSThreadRun) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r,
                               bottomTrailingRadius: run.ends ? r / 4 : DSThreadRun.joined,
                               topTrailingRadius: run.opens ? r : DSThreadRun.joined, style: .continuous)
    }
    /// **WHAT IS SAID HAS A TAIL (owner, 2026-12-21: "re bubble tails, good";
    /// Messages is the bar).** A message, round all the way, its tail out of
    /// the bottom corner on its speaker's side. Slabs, cards, fields and chips
    /// keep the pointed corner (`told`, `reply`): they hold things, nobody
    /// says them. In a run the last bubble alone has the tail.
    static func says(_ r: CGFloat = DSThreadBubble.radius, yours: Bool = false,
                     run: DSThreadRun = DSThreadRun(), tail: Bool = true) -> DSTailedBubble {
        DSTailedBubble(radius: r, yours: yours, run: run, tail: tail && run.ends)
    }
    /// A list: round all the way.
    static func list(_ r: CGFloat = radius) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: r, style: .continuous)
    }
}

/// A message's shape (`DSBubble.says`). The tail reaches `reach` past the
/// bubble's side and is drawn outside its bounds, so nothing lays out round it
/// and the words never move for it.
struct DSTailedBubble: Shape {
    var radius: CGFloat
    var yours = false
    var run = DSThreadRun()
    var tail = true

    /// How far the tail stands out from the bubble's side.
    static let reach: CGFloat = 7

    func path(in rect: CGRect) -> Path {
        let r = min(radius, rect.height / 2, rect.width / 2)
        let top = run.opens ? r : min(r, DSThreadRun.joined)
        let foot = run.ends ? r : min(r, DSThreadRun.joined)
        let body = UnevenRoundedRectangle(
            topLeadingRadius: yours ? r : top, bottomLeadingRadius: yours ? r : foot,
            bottomTrailingRadius: yours ? foot : r, topTrailingRadius: yours ? top : r,
            style: .continuous).path(in: rect)
        guard tail else { return body }
        var hook = Path()
        hook.move(to: CGPoint(x: 7, y: 0))
        hook.addCurve(to: CGPoint(x: 0, y: 17), control1: CGPoint(x: 7, y: 8), control2: CGPoint(x: 5.5, y: 13.5))
        hook.addCurve(to: CGPoint(x: 17, y: 12), control1: CGPoint(x: 7, y: 18.2), control2: CGPoint(x: 13, y: 16.5))
        hook.addLine(to: CGPoint(x: 22, y: 0))
        hook.closeSubpath()
        // Told: out of the bottom left corner. Yours: its mirror.
        let place = yours
            ? CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.maxX + Self.reach, ty: rect.maxY - 17)
            : CGAffineTransform(translationX: rect.minX - Self.reach, y: rect.maxY - 17)
        return body.union(hook.applying(place))
    }
}

/// **BUBBLES FROM ONE SIDE STAND AS A RUN (owner, 2026-12-14, canvas "Home
/// as a chat", E).** Every bubble on Home had the same point and the same
/// gap, so a section read as a column of cards. In a chat the messages one
/// side sends in a row stand close, their shared corners tucked in, and the
/// last one alone has the point.
struct DSThreadRun: Equatable {
    /// The first of its run: its top corner is round.
    var opens = true
    /// The last of its run: it wears the point.
    var ends = true
    /// Its place among the bubbles told together: they land in turn.
    var order = 0

    /// The corner where two bubbles of a run meet.
    static let joined: CGFloat = 12
    /// Half the gap between two of a run: each side of a row gives this much.
    static let tight: CGFloat = 2

    /// A run of `count`, none of them answered.
    static func at(_ n: Int, of count: Int) -> DSThreadRun {
        DSThreadRun(opens: n == 0, ends: n == count - 1)
    }

    /// Where each bubble stands, given which side each is on: a run ends
    /// where the next bubble is said from the other side.
    static func runs(trailing: [Bool]) -> [DSThreadRun] {
        trailing.indices.map { n in
            DSThreadRun(opens: n == 0 || trailing[n - 1] != trailing[n],
                        ends: n == trailing.count - 1 || trailing[n + 1] != trailing[n], order: n)
        }
    }

    /// Where each bubble stands, given which of them you can answer: your
    /// reply stands under its bubble, so the run ends there and the next
    /// bubble begins another.
    static func runs(answered: [Bool]) -> [DSThreadRun] {
        answered.indices.map { n in
            DSThreadRun(opens: n == 0 || answered[n - 1], ends: n == answered.count - 1 || answered[n], order: n)
        }
    }
}

/// A picture a bubble is (`HomeMessage.picture`): it fills the bubble's top,
/// the mark, name and words under it.
struct DSThreadPicture: Equatable {
    let url: String
    let aspect: CGFloat
    var perishable = false
    /// A pictured bubble's width: short of the page on the narrowest phone.
    static let width: CGFloat = 264
    /// A small one's side (`dsThreadThumb`) and its corner, the bubble's 20
    /// less the padding around it.
    static let thumb: CGFloat = 54
    static let thumbRadius: CGFloat = 12
}

extension ContainerValues {
    /// This row heads a group: a new bubble starts at it (`DSBubbleStack`).
    @Entry var bubbleHead = false
    /// This row stands on the page, outside any bubble (a paste row, a strip).
    @Entry var bubbleLoose = false
    /// This row draws nothing (a carrier for a `.task`): it is kept alive
    /// behind the stack and never given a bubble of its own.
    @Entry var bubbleHidden = false
}

/// **THE PAGE IS IN FRONT AGAIN (owner, 2026-12-23: Home's thread comes
/// back "same way … popping in").** Move's screen stood over Home; when it
/// shuts, the bubbles that ask to (`returns`) land again. Home's money card
/// does not: it was never away. It reads Move's flag itself, so a press of
/// Move still redraws nothing of the feed (prd §2007).
struct DSBubblesReturn: ViewModifier {
    @Environment(ShellChrome.self) private var chrome
    @State private var returned: Date?
    func body(content: Content) -> some View {
        content.environment(\.bubblesBack, returned)
            .onChange(of: chrome.moveMenu) { _, open in if !open { returned = Date() } }
    }
}

/// **BUBBLES LAND (2026-12-10, the B1 polish).** A page's bubbles arrive
/// one after another as the menu's verbs do, on the folder's spring: each
/// rises a little and settles. Only in the page's first moments: a bubble
/// that appears later (a list opening) is simply there. Reduce Motion lands
/// them still.
struct DSBubbleClock: ViewModifier {
    /// When the page is first SEEN, where that is later than when it is
    /// built. Home stands hidden until it is seated (`homeSeated`): the
    /// clock ran out behind the black, and its bubbles were all simply
    /// there (recorded 2026-12-22: nothing landed, ever). The clock starts
    /// again when this turns true.
    var shown = true
    /// Seconds between one bubble and the next. Home deals slower than a
    /// Move page (owner, 2026-12-22, on build 1227: "on home everything
    /// loads at once for me"; recorded, its rows were 60 ms apart, which
    /// is two frames, and the list faded in over them).
    var step = DSBubble.landStep
    @State private var opened = Date()
    func body(content: Content) -> some View {
        content.environment(\.bubblesOpened, opened)
            .environment(\.bubbleStep, step)
            .onChange(of: shown) { _, now in if now { opened = Date() } }
    }
}

private struct BubbleArrives: ViewModifier {
    let order: Int
    /// How small it starts. Move's fields settle; Home's bubbles and a
    /// picked category's are dealt, growing out of the corner they point
    /// from as the Move menu's verbs do (owner, 2026-12-14).
    var from: CGFloat = 0.97
    /// A page's opening lands once an opening: its row is rebuilt when the
    /// figure reads, and would come in again each time (2026-12-15).
    var once = false
    /// Lands again when the page comes back to the front (`DSBubblesReturn`).
    var returns = false
    @MainActor private static var landedFor: Date?
    @Environment(\.bubblesOpened) private var first
    @Environment(\.bubblesBack) private var back
    /// The clock this bubble lands by: the page's opening, or its return.
    private var opened: Date? {
        guard returns, let back else { return first }
        return first.map { max($0, back) } ?? back
    }
    @Environment(\.bubbleStep) private var step
    @Environment(\.dsThreadTrailing) private var trailing
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var landed = false

    func body(content: Content) -> some View {
        let fresh = !still && !landed && !(once && opened != nil && Self.landedFor == opened) && opened.map { Date().timeIntervalSince($0) < max(DSBubble.landWindow, 8 * step + 0.4) } ?? false
        content
            .opacity(fresh ? 0 : 1)
            .offset(y: fresh ? DS.Space.s3 : 0)
            .scaleEffect(fresh ? from : 1, anchor: trailing ? .bottomTrailing : .bottomLeading)
            // Out of a blur, as the words of a reply arrive (2026-12-22).
            .blur(radius: fresh ? DS.Space.s1 : 0)
            .onAppear {
                guard !landed else { return }
                if once { Self.landedFor = opened }
                withAnimation(DS.Motion.folder.delay(Double(min(order, 8)) * step)) { landed = true }
            }
            // The clock started again (the page is only now seen): a bubble
            // that landed behind the cover lands where it can be watched.
            .onChange(of: opened) { _, _ in
                guard !still else { return }
                var quiet = Transaction()
                quiet.disablesAnimations = true
                withTransaction(quiet) { landed = false }
                DispatchQueue.main.async {
                    if once { Self.landedFor = opened }
                    withAnimation(DS.Motion.folder.delay(Double(min(order, 8)) * step)) { landed = true }
                }
            }
    }
}

/// **A PICK ANSWERS (2026-12-10).** A field that takes a new answer gives
/// one small press and settles, with the selection haptic it already has.
private struct BubbleAnswers<T: Equatable>: ViewModifier {
    let trigger: T
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        if still {
            content
        } else {
            content.keyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { view, scale in
                view.scaleEffect(scale, anchor: .leading)
            } keyframes: { _ in
                SpringKeyframe(0.96, duration: 0.09)
                SpringKeyframe(1, duration: 0.32, spring: .snappy)
            }
        }
    }
}

extension View {
    /// Land in turn with the page's other bubbles (`DSBubbleClock`).
    func bubbleArrives(_ order: Int, from: CGFloat = 0.97, once: Bool = false, returns: Bool = false) -> some View {
        modifier(BubbleArrives(order: order, from: from, once: once, returns: returns))
    }
    /// Press once and settle when `trigger` changes.
    func bubbleAnswers<T: Equatable>(_ trigger: T) -> some View { modifier(BubbleAnswers(trigger: trigger)) }
}

private struct BubblesOpenedKey: EnvironmentKey { static let defaultValue: Date? = nil }
private struct DSInBubbleKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The row stands inside a list's bubble: its head needs no air above.
    /// When the page holding these bubbles opened (`DSBubbleClock`).
    var bubbleStep: Double {
        get { self[BubbleStepKey.self] }
        set { self[BubbleStepKey.self] = newValue }
    }
    var bubblesBack: Date? {
        get { self[BubblesBackKey.self] }
        set { self[BubblesBackKey.self] = newValue }
    }
    var bubblesOpened: Date? {
        get { self[BubblesOpenedKey.self] }
        set { self[BubblesOpenedKey.self] = newValue }
    }
    var dsInBubble: Bool {
        get { self[DSInBubbleKey.self] }
        set { self[DSInBubbleKey.self] = newValue }
    }
}
private struct BubblesBackKey: EnvironmentKey { static let defaultValue: Date? = nil }

/// **A LIST AS BUBBLES, WITH NO CHANGE TO HOW THE LIST IS WRITTEN.** Move's
/// lists are flat runs of heads and rows behind conditions. This reads the
/// rows it is given and starts a bubble at each head (`bubbleHead`); rows
/// before the first head share one; a row marked `bubbleLoose` stands on the
/// page between them.
struct DSBubbleStack<Content: View>: View {
    /// Each bubble keeps the point of one that is told (`DSBubble.told`), so
    /// a list of places reads as bubbles, never as cards (2026-12-12, user).
    var pointed = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        // The flag goes on the rows where they are written: a subview keeps
        // the environment of its declaration, not of where the stack lays it.
        Group(subviews: content().environment(\.dsInBubble, true)) { rows in
            VStack(alignment: .leading, spacing: DSBubble.gap) {
                ForEach(Array(Self.runs(rows).enumerated()), id: \.element.id) { n, run in
                    Group {
                    if run.loose {
                        VStack(alignment: .leading, spacing: 0) { ForEach(run.rows) { $0 } }
                    } else {
                        VStack(alignment: .leading, spacing: 0) { ForEach(run.rows) { $0 } }
                            .environment(\.dsInBubble, true)
                            // Inside the column: a scroll view clips what
                            // reaches past it, corners included.
                            .padding(.horizontal, DSBubble.outset)
                            .padding(.vertical, DS.Space.s2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(DSBubble.field, in: pointed ? AnyShape(DSBubble.told()) : AnyShape(DSBubble.list()))
                            // One container per bubble: VoiceOver's
                            // containers rotor walks section to section.
                            .accessibilityElement(children: .contain)
                    }
                    }
                    .bubbleArrives(3 + n)
                }
            }
            // A row that draws nothing never makes an empty bubble.
            .background { ForEach(rows.filter { $0.containerValues.bubbleHidden }) { $0 } }
        }
    }

    struct Run: Identifiable {
        let id: AnyHashable
        let loose: Bool
        var rows: [Subview]
    }

    static func runs(_ rows: SubviewsCollection) -> [Run] {
        var out: [Run] = []
        for row in rows where !row.containerValues.bubbleHidden {
            let loose = row.containerValues.bubbleLoose
            let head = row.containerValues.bubbleHead
            if let last = out.last, last.loose == loose, !head {
                out[out.count - 1].rows.append(row)
            } else {
                out.append(Run(id: AnyHashable(row.id), loose: loose, rows: [row]))
            }
        }
        return out
    }
}

/// **A SECTION STILL READING TYPES (owner, 2026-12-10, canvas "Bubbles:
/// refine and delight", 5).** Before its first answer a list draws a told
/// bubble with three dots breathing in turn, as someone typing does, never
/// grey bars: the bars stay for a list that read and is empty (prd §769).
/// The dots are CoreAnimation, because a read runs ingest on the main actor
/// and SwiftUI motion stutters exactly then (`TileRain`'s rule). Reduce
/// Motion holds them still.
struct DSTypingBubble: View {
    @Environment(\.dsThreadTrailing) private var trailing
    var body: some View {
        TypingDots()
            .frame(width: 3 * 8 + 2 * 6, height: 8)
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s3 + 2)
            .background(trailing ? DSBubble.lifted : DSBubble.quiet, in: DSBubble.says(yours: trailing))
            .accessibilityElement()
            .accessibilityLabel(Text("Reading"))
    }
}

private struct TypingDots: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 36, height: 8))
        let still = UIAccessibility.isReduceMotionEnabled
        for i in 0..<3 {
            let dot = CALayer()
            dot.frame = CGRect(x: CGFloat(i) * 14, y: 0, width: 8, height: 8)
            dot.cornerRadius = 4
            dot.backgroundColor = UIColor.systemGray.cgColor
            dot.opacity = 0.45
            view.layer.addSublayer(dot)
            guard !still else { continue }
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 0.35
            pulse.toValue = 1
            pulse.duration = 0.45
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.beginTime = CACurrentMediaTime() + Double(i) * 0.18
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.fillMode = .backwards
            dot.add(pulse, forKey: "typing")
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

/// **A THREAD'S BUBBLE (owner, 2026-12-10, canvas "Home: bubbles, not
/// cards", A: "lets go with A").** Home's panels were full width, all one
/// width, a title inside and a list in each: cards. A bubble hugs its words,
/// is said by someone and holds one thing. So on Home each row is its own
/// told bubble, the app's mark beside it as the speaker (`dsThread`).
struct DSThreadBubble: ViewModifier {
    static let padH: CGFloat = 14
    static let padV: CGFloat = 8
    static let radius: CGFloat = 20
    /// **TWO LINES (2026-12-10, owner: "should feed items be allowed to be
    /// two lines long so there isn't so much truncation").** A message that
    /// wraps is a chat's normal; the mark and the padding cost a thread
    /// ~60pt, so one line cut most titles mid-thought. Three would let one
    /// bubble grow into a wall. Ledgers keep one line (§902).
    static let lines = 2
    /// **A WRAPPED LINE STANDS AT 22 (owner, 2026-12-15, canvas "Home feed,
    /// more native").** The ramp's `body20` opens its lines to 25 for reading;
    /// in a bubble two lines that far apart read as two things. 22 is a
    /// message's own leading. Set on the words before `dsText`, whose own
    /// spacing would win from outside.
    static let leading: CGFloat = 1.2
    /// Where the speaker's mark stands inside the bubble (`DSThreadSpeaking`),
    /// it sits this far from the bubble's edge, as Send's field marks do.
    static let markPad: CGFloat = DS.Space.s2
    /// The bubble's grey (`dsThreadFill`): Home's `DSBubble.quiet`; Risks
    /// takes its panels' own grey, so its bubbles and the Privacy and
    /// Ratings panels over them are one tone (owner, 2026-12-10).
    @Environment(\.dsThreadFill) private var fill
    @Environment(\.dsThreadInside) private var inside
    @Environment(\.dsThreadRun) private var run
    @Environment(\.dsThreadPicture) private var picture
    @Environment(\.dsThreadThumb) private var thumb
    @Environment(\.dsThreadTrailing) private var trailing
    func body(content: Content) -> some View {
        let markSide = inside ? Self.markPad : Self.padH
        VStack(alignment: .leading, spacing: 0) {
            if let picture { DSThreadPictureView(picture: picture) }
            content
                .padding(.leading, trailing ? Self.padH : markSide)
                .padding(.trailing, trailing || thumb != nil ? markSide : Self.padH)
                .padding(.vertical, Self.padV)
        }
            .frame(width: picture == nil ? nil : DSThreadPicture.width, alignment: .leading)
            // The picture and words stay in the bubble; the tail is its ground's.
            .clipShape(DSBubble.says(Self.radius, yours: trailing, run: run, tail: false))
            .background(trailing ? DSBubble.lifted : fill, in: DSBubble.says(Self.radius, yours: trailing, run: run))
            // The words take the line before the air beside them does: with
            // a `Spacer` sharing the row, a title wrapped at half the width.
            .layoutPriority(1)
    }
}

extension EnvironmentValues {
    /// Rows in this subtree are a thread: the lead stands outside, the words
    /// in a bubble that hugs them (Home, `DSThreadBubble`).
    @Entry var dsThread = false
    /// A thread's bubble carries the row's line under its words, up to
    /// `DSThreadBubble.lines` (Risks). Off on Home, whose bubbles are titles.
    @Entry var dsThreadLine = false
    /// A thread bubble's grey (`DSThreadBubble`).
    @Entry var dsThreadFill: Color = DSBubble.quiet
    /// The speaker's mark stands INSIDE its bubble, its name over the words,
    /// as Send's fields draw a mark and a label over their value (Home,
    /// `DSThreadSpeaking`).
    @Entry var dsThreadInside = false
    /// A thread's words: Home's feed takes `DS.newsInk`, so white on Home is
    /// your money and what needs you.
    @Entry var dsThreadInk: Color = DS.textPrimary
    /// The figure at `heading28`: Home with only a wallet, whose three
    /// transactions are the page. In a feed it is the words' own size.
    @Entry var dsThreadFigureLarge = false
    /// Who speaks in this row's bubble: its app's name, drawn over the words
    /// where the bubble holds its mark (`dsThreadInside`). Nil where the
    /// words already name it (Reconnect's app, Account).
    @Entry var dsThreadSpeaker: String? = nil
    /// Who a bubble is from, or what it asks (`DSThreadName`).
    @Entry var dsThreadName: DSThreadName? = nil
    /// The figure says it all: no line of words under it.
    @Entry var dsThreadWordless = false
    /// The figure is an ask's: the line over it takes the attention ink.
    @Entry var dsThreadAsks = false
    /// This bubble stands on the trailing side, its mark at that edge, a step
    /// lighter: what you wrote or asked yourself (`FeedScreen.yours`).
    @Entry var dsThreadTrailing = false
    /// Where this bubble stands among the ones its side says in a row.
    @Entry var dsThreadRun = DSThreadRun()
    /// A sale's amount, between the name and the words
    /// (`HomeMessage.sale`).
    @Entry var dsThreadFigure: String? = nil
    /// The thing has not been seen: a dot after its name (`DSNewDot`).
    @Entry var dsThreadNew = false
    /// The picture this bubble is (`HomeMessage.picture`).
    @Entry var dsThreadPicture: DSThreadPicture? = nil
    /// A small picture at the bubble's trailing edge, for every pictured
    /// thing but its section's newest, which is drawn large.
    @Entry var dsThreadThumb: DSThreadPicture? = nil
    /// Whoever speaks is still at it: three dots after its words.
    @Entry var dsThreadTyping = false
}

/// **ONE SHAPE, THE NAME OVER THE WORDS (owner, 2026-12-15, the critique's
/// item 5; over 2026-12-14's name that opened the words).** A person's row
/// had its name above and an app's had it inline, so the titles down one
/// list never lined up, and the inline name pushed most titles onto a second
/// line anyway. Every bubble now says who in a small line and what under it;
/// an ask says what it asks there, in the attention ink.
struct DSThreadName: Equatable {
    let name: String
    var asks = false
    var new = false
}

extension String {
    /// The clause after the last dot kept whole: "1 more move" moves to the
    /// next line together, never "1" alone at the end of this one.
    var tailBound: String {
        guard let dot = range(of: " · ", options: .backwards) else { return self }
        return self[..<dot.lowerBound] + "\u{00A0}· " + self[dot.upperBound...].replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    /// **A SEPARATOR NEVER OPENS A LINE (2026-12-15).** A dot or a dash is
    /// held to the word before it, and a title's only one to the word after
    /// as well, so a wrap never strands it. Two held both ways would make the
    /// whole title one unbreakable run.
    var seamBound: String {
        var out = self
        for mark in ["·", "—"] {
            let once = components(separatedBy: " \(mark) ").count == 2
            out = out.replacingOccurrences(of: " \(mark) ", with: "\u{00A0}\(mark)" + (once ? "\u{00A0}" : " "))
        }
        return out
    }
}

/// A bubble's picture. One that cannot be had takes no room: the bubble is
/// its mark and words, as any other, never a grey slab with a glyph on it.
private struct DSThreadPictureView: View {
    let picture: DSThreadPicture
    /// The small square at a bubble's trailing edge.
    var small = false
    @State private var image: UIImage?
    @State private var failed = false

    private var width: CGFloat { small ? DSThreadPicture.thumb : DSThreadPicture.width }
    private var height: CGFloat { small ? width : (width / picture.aspect).rounded() }

    var body: some View {
        if !failed {
            ZStack {
                DS.fillFaint
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .transition(.opacity)
                }
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: small ? DSThreadPicture.thumbRadius : 0, style: .continuous))
            .accessibilityHidden(true)
            .task(id: picture.url) { await load() }
        }
    }

    private func load() async {
        // A wide still fills the small square by its height.
        let side = (small ? DSThreadPicture.thumb * max(picture.aspect, 1) : DSThreadPicture.width) * 3
        if !picture.perishable, let hit = RemoteImageLoader.cachedImage(urlString: picture.url, targetSide: side) {
            image = hit
            return
        }
        switch await RemoteImageLoader.load(urlString: picture.url, targetSide: side, cached: !picture.perishable) {
        case .image(let art, let fresh):
            if fresh { withAnimation(DS.Motion.standard) { image = art } } else { image = art }
        case .transientFailure, .dead:
            guard !Task.isCancelled else { return }
            failed = true
        }
    }
}

/// **NEW IS A DOT, AND NOTHING MARKS WHAT YOU HAVE READ (owner, 2026-12-14,
/// canvas "New and read on Home").** One small brand dot after the name of a
/// thing you have not seen, over 2026-12-11's semibold words, which could not
/// be told beside a sale's large figure. No check on a read one: everything
/// here is said to you, and a check is the other person's receipt. It would
/// also mark nearly every row.
struct DSNewDot: View {
    var body: some View {
        Circle()
            .fill(DS.brand)
            .frame(width: Self.size, height: Self.size)
            .accessibilityHidden(true)
    }

    /// Under the name's own height: several stand down a section at once
    /// after a day away, and at 10pt they outweighed the words.
    static let size: CGFloat = 7
}

/// **HOME'S BUBBLE IS A NOTIFICATION (owner, 2026-12-14, canvas "Home feed
/// improvements", C: "putting the icon inside the chat bubble ... makes it
/// read more like a notification and actually is an easier way to read
/// it").** Home's bubbles stood in one grey column beside a column of marks
/// and read as a wall. The speaker now stands inside its bubble, as Send's
/// fields hold their mark: the app's mark at the leading edge, its name small
/// and grey over the words, the words still up to two lines. Each bubble
/// opens on its own colour and its own name. Outside `dsThreadInside` the
/// mark stands beside the bubble, as before.
struct DSThreadSpeaking<Mark: View, Words: View>: View {
    @ViewBuilder var mark: Mark
    @ViewBuilder var words: Words
    @Environment(\.dsThreadSpeaker) private var said
    @Environment(\.dsThreadName) private var opening
    @Environment(\.dsThreadFigure) private var figure
    @Environment(\.dsThreadNew) private var fresh
    @Environment(\.dsThreadTrailing) private var trailing
    @Environment(\.dsThreadPicture) private var picture
    @Environment(\.dsThreadAsks) private var asks
    @Environment(\.dsThreadWordless) private var wordless
    @Environment(\.dsThreadThumb) private var thumb
    @Environment(\.dsThreadTyping) private var typing
    @Environment(\.dsThreadInk) private var wordsInk
    @Environment(\.dsThreadFigureLarge) private var largeFigure
    /// The mark inside a bubble (owner, 2026-12-14: larger in the feed, "ok").
    static var mark: CGFloat { 36 }

    var body: some View {
        if let thumb {
            HStack(spacing: DS.Space.s3) {
                spoken
                DSThreadPictureView(picture: thumb, small: true)
            }
        } else {
            spoken
        }
    }

    private var spoken: some View {
        let speaker = opening?.name ?? said
        let new = fresh || opening?.new == true
        let named = speaker.map { !$0.isEmpty } ?? false
        return HStack(alignment: named ? .top : .center, spacing: DS.Space.s2) {
            // The mark at a notification's size: every lead is drawn at the
            // row's 30, so it is scaled, never rebuilt per caller.
            if !trailing { face }
            VStack(alignment: .leading, spacing: 0) {
                if named, let speaker {
                    HStack(spacing: DS.Space.s1) {
                        Text(verbatim: speaker)
                            .dsText(.label15)
                            .foregroundStyle(opening?.asks == true || (asks && figure != nil) ? DS.attentionInk : DS.textSecondary)
                            .lineLimit(1)
                        if new { DSNewDot() }
                    }
                }
                if let figure {
                    Text(verbatim: figure)
                        // One heavy number on Home, the balance (2026-12-15).
                        .dsText(largeFigure ? .heading28 : .body20)
                        .monospacedDigit()
                        // Money is money: the amber is on the small line that says
                        // what it asks, as every other ask's is (2026-12-15).
                        .foregroundStyle(largeFigure ? DS.textPrimary : wordsInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                // A row that says only its app's name takes the dot there.
                if !wordless {
                    HStack(spacing: DS.Space.s2) {
                        words
                        if new, !named { DSNewDot() }
                        if typing {
                            TypingDots()
                                .frame(width: 3 * 8 + 2 * 6, height: 8)
                                .scaleEffect(0.7)
                                .frame(width: 26, height: 6)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
            .layoutPriority(1)
            if trailing {
                // Under a picture the bubble is wider than its words, and
                // the mark keeps the edge.
                if picture != nil { Spacer(minLength: 0) }
                face
            }
        }
    }

    private var face: some View {
        mark
            .frame(width: DS.Mark.row, height: DS.Mark.row)
            .scaleEffect(Self.mark / DS.Mark.row)
            .frame(width: Self.mark, height: Self.mark)
    }
}

/// **WHAT ACTS IS A BUTTON, NOT A BUBBLE (owner, 2026-12-21: "is a user going
/// to understand that as a bubble you press for an action when the other
/// bubbles open rooms?").** On Home a bubble opens its page, so the verb that
/// answers an ask is a solid pill: the pick's white, the page's colour in its
/// words, no tail and no arrow.
struct DSAskButton: View {
    let word: String
    let action: () -> Void
    var body: some View {
        Button {
            DSHaptic.tap()
            action()
        } label: {
            Text(verbatim: word)
                .dsText(.heading20)
                .foregroundStyle(DS.onPickInk)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, DS.Space.s6)
                .frame(minHeight: DS.Hit.min)
                .background(DS.pickInk, in: Capsule(style: .continuous))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(PressSpring())
    }
}

/// **AN ASK IS ANSWERED BY A REPLY (canvas "Home threads polish",
/// 2026-12-12).** Where a row on Home asks you to do one thing ("Reconnect",
/// "Finish setup"), the verb stands under it at the trailing edge as your
/// reply: Move's reply shape, at the thumb. Pink, the page's one pink bubble
/// (2026-12-14): a section can stand on this side too, in the grey your
/// colour may be, so the ask to tap has to look like one. It does what a tap
/// on the row does, so VoiceOver hears it once, as the row's value.
struct DSReplyBubble: View {
    let word: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(verbatim: word)
                .dsText(.body20)
                .fontWeight(.semibold)
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, DSThreadBubble.padH + 2)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DS.brand, in: DSBubble.says(yours: true))
                .contentShape(DSBubble.reply(DSThreadBubble.radius))
        }
        .buttonStyle(PressSpring())
        .accessibilityHidden(true)
    }
}

private struct BubbleStepKey: EnvironmentKey {
    static let defaultValue: Double = DSBubble.landStep
}
