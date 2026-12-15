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
    /// Light mode a step darker than iOS's grouped grey: on the white page
    /// `#f2f2f7` all but vanished (2026-12-10).
    static let quiet = Color.adaptive(dark: "#1c1c1e", light: "#ebebf0")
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
    static let landStep: Double = 0.045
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
    /// A list: round all the way.
    static func list(_ r: CGFloat = radius) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: r, style: .continuous)
    }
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

/// **BUBBLES LAND (2026-12-10, the B1 polish).** A page's bubbles arrive
/// one after another as the menu's verbs do, on the folder's spring: each
/// rises a little and settles. Only in the page's first moments: a bubble
/// that appears later (a list opening) is simply there. Reduce Motion lands
/// them still.
struct DSBubbleClock: ViewModifier {
    @State private var opened = Date()
    func body(content: Content) -> some View {
        content.environment(\.bubblesOpened, opened)
    }
}

private struct BubbleArrives: ViewModifier {
    let order: Int
    @Environment(\.bubblesOpened) private var opened
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var landed = false

    func body(content: Content) -> some View {
        let fresh = !still && !landed && opened.map { Date().timeIntervalSince($0) < DSBubble.landWindow } ?? false
        content
            .opacity(fresh ? 0 : 1)
            .offset(y: fresh ? DS.Space.s3 : 0)
            .scaleEffect(fresh ? 0.97 : 1, anchor: .bottomLeading)
            .onAppear {
                guard !landed else { return }
                withAnimation(DS.Motion.folder.delay(Double(min(order, 8)) * DSBubble.landStep)) { landed = true }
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
    func bubbleArrives(_ order: Int) -> some View { modifier(BubbleArrives(order: order)) }
    /// Press once and settle when `trigger` changes.
    func bubbleAnswers<T: Equatable>(_ trigger: T) -> some View { modifier(BubbleAnswers(trigger: trigger)) }
}

private struct BubblesOpenedKey: EnvironmentKey { static let defaultValue: Date? = nil }
private struct DSInBubbleKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The row stands inside a list's bubble: its head needs no air above.
    /// When the page holding these bubbles opened (`DSBubbleClock`).
    var bubblesOpened: Date? {
        get { self[BubblesOpenedKey.self] }
        set { self[BubblesOpenedKey.self] = newValue }
    }
    var dsInBubble: Bool {
        get { self[DSInBubbleKey.self] }
        set { self[DSInBubbleKey.self] = newValue }
    }
}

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
                            .background(DSBubble.quiet, in: pointed ? AnyShape(DSBubble.told()) : AnyShape(DSBubble.list()))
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
    var body: some View {
        TypingDots()
            .frame(width: 3 * 8 + 2 * 6, height: 8)
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s3 + 2)
            .background(DSBubble.told().fill(DSBubble.quiet))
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
    /// Where the speaker's mark stands inside the bubble (`DSThreadSpeaking`),
    /// it sits this far from the bubble's edge, as Send's field marks do.
    static let markPad: CGFloat = DS.Space.s2
    /// The bubble's grey (`dsThreadFill`): Home's `DSBubble.quiet`; Risks
    /// takes its panels' own grey, so its bubbles and the Privacy and
    /// Ratings panels over them are one tone (owner, 2026-12-10).
    @Environment(\.dsThreadFill) private var fill
    @Environment(\.dsThreadInside) private var inside
    func body(content: Content) -> some View {
        content
            .padding(.leading, inside ? Self.markPad : Self.padH)
            .padding(.trailing, Self.padH)
            .padding(.vertical, Self.padV)
            .background(fill, in: DSBubble.told(Self.radius))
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
    /// Who speaks in this row's bubble: its app's name, drawn over the words
    /// where the bubble holds its mark (`dsThreadInside`). Nil where the
    /// words already name it (Reconnect's app, Account).
    @Entry var dsThreadSpeaker: String? = nil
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
    @Environment(\.dsThreadSpeaker) private var speaker
    /// The mark inside a bubble (owner, 2026-12-14: larger in the feed, "ok").
    static var mark: CGFloat { 36 }

    var body: some View {
        let named = speaker.map { !$0.isEmpty } ?? false
        HStack(alignment: named ? .top : .center, spacing: DS.Space.s2) {
            // The mark at a notification's size: every lead is drawn at the
            // row's 30, so it is scaled, never rebuilt per caller.
            mark
                .frame(width: DS.Mark.row, height: DS.Mark.row)
                .scaleEffect(Self.mark / DS.Mark.row)
                .frame(width: Self.mark, height: Self.mark)
            VStack(alignment: .leading, spacing: 0) {
                if named, let speaker {
                    Text(verbatim: speaker)
                        .dsText(.label12)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
                words
            }
            .layoutPriority(1)
        }
    }
}

/// **A THREAD TELLS TIME AS MESSAGES DOES (canvas "Home threads polish",
/// 2026-12-12).** A thread's head says when its newest came, once, centred
/// ("Today 9:41"); each speaker's label carries its own newest at the
/// trailing edge, shorter ("9:41", "Yesterday", "Tue", "Dec 3"). Rows still
/// carry no age (§902): the time is the section's, said once.
enum ThreadTime {
    /// A label's time: today's clock, "Yesterday", a weekday this week, else the date.
    static func short(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                              to: calendar.startOfDay(for: now)).day, days < 7 {
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    /// The head's stamp, its day and its clock apart, so the day can stand heavier.
    static func stamp(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> (day: String, time: String) {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return (String(localized: "Today"), time) }
        if calendar.isDateInYesterday(date) { return (String(localized: "Yesterday"), time) }
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                              to: calendar.startOfDay(for: now)).day, days < 7 {
            return (date.formatted(.dateTime.weekday(.wide)), time)
        }
        return (date.formatted(.dateTime.month(.abbreviated).day()), time)
    }
}

/// The thread's head: when its newest came, centred, small and grey.
struct ThreadStamp: View {
    let date: Date
    var body: some View {
        let stamp = ThreadTime.stamp(date)
        (Text(verbatim: stamp.day).fontWeight(.semibold) + Text(verbatim: " " + stamp.time))
            .dsText(.subhead12)
            .foregroundStyle(DS.textSecondary)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
    }
}

/// **AN ASK IS ANSWERED BY A REPLY (canvas "Home threads polish",
/// 2026-12-12).** Where a row on Home asks you to do one thing ("Reconnect",
/// "Finish setup"), the verb stands under it at the trailing edge as your
/// reply: Move's reply shape, your colour, at the thumb. It does what a tap
/// on the row does, so VoiceOver hears it once, as the row's value.
struct DSReplyBubble: View {
    let word: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(verbatim: word)
                .dsText(.body17)
                .fontWeight(.semibold)
                .foregroundStyle(DS.onPickFill)
                .lineLimit(1)
                .padding(.horizontal, DSThreadBubble.padH + 2)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DS.pickFill, in: DSBubble.reply(DSThreadBubble.radius))
                .contentShape(DSBubble.reply(DSThreadBubble.radius))
        }
        .buttonStyle(PressSpring())
        .accessibilityHidden(true)
    }
}
