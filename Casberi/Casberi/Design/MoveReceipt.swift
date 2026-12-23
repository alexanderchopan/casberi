import SwiftUI

/// **MOVE IS A RECEIPT OF CHIPS (prd §1931).** Every verb's page is its name,
/// then one line per thing it asks: a grey word in a fixed column and the
/// answer as a chip, the open one lit. Under the lines stands what the open
/// line asks (its list, the keys, the facts at Ready), and the foot. No
/// sentence while choosing, no panel, no steps track: the lines are the steps
/// and the summary at once.
///
/// **ONE RHYTHM (user, 2026-11-21: "why not use the exact same spacing"):**
/// every line, bar, section name and list row is `lineHeight` tall with `gap`
/// between them.
enum MoveReceipt {
    static let lineHeight: CGFloat = 44
    static let gap: CGFloat = 12
    /// **A FACT IS A LINE OF TEXT, NOT A CHIP (prd §2061, user, 2026-12-04, of
    /// Swap at Ready: "this giant laundry list and it has to scroll … maybe
    /// the stuff below the chips doesn't need as much row spacing").** What
    /// you chose keeps the chips' pitch; what the move says back (Gets, Fee,
    /// Check, a warning) stands at the text's own, with `factGap` between,
    /// so Ready reads on one screen.
    static let factHeight: CGFloat = 30
    static let factGap: CGFloat = 0
    /// A receipt row: a title over its grey line, with the lists' air.
    static let rowHeight: CGFloat = 48
    static let labelWidth: CGFloat = 78
    /// How far into its pill a chip's words stand.
    static let chipInset: CGFloat = 16
    /// **ONE EDGE FOR EVERY WORD (prd §2073, user, 2026-12-05: "the words
    /// don't line exactly up b/c they are in pills … we'd need to push the
    /// receipt ones out further").** A chip's words start `chipInset` into
    /// the pill, so every word under the chips (a receipt row, a list row,
    /// Details) starts there too; their marks keep the label column.
    static let wordsColumn: CGFloat = labelWidth + chipInset
    /// **A LIST ROW'S WORDS STAND BY ITS MARK (2026-12-05 screen walk: "a
    /// wide empty column between icon and name").** Since §2076 the sides
    /// are pills above the list, so no chip's words stand at `wordsColumn`
    /// over a list: a list row (a token, a place, a person, a category) is
    /// Holdings' row, its words one gap after its mark. The receipt's big
    /// marks keep `wordsColumn`.
    ///
    /// **ONE AXIS UNDER THE FIELDS (user, 2026-12-08: "not aligned").** A
    /// list stands under the pad's fields, so its 30pt mark is centred
    /// under their 40pt one and its words start where theirs do: the
    /// column is the field's (`MovePad.leadColumn` and its gap), drawn by
    /// `moveListLead()`. Left edges matched and nothing else did.
    static var listColumn: CGFloat { MovePad.leadColumn + DS.Space.s3 }
    /// **A RECEIPT'S WORDS STAND WHERE THE WORDS ABOVE THEM DO (2026-12-05
    /// walk, of a payment-app send: "a wide empty gap between icon and
    /// text").** Under chip lines (a grey word in the label column, its answer
    /// a pill) a receipt row's words line up with the chips' words, at
    /// `wordsColumn` (prd §2073); under the pad's two sides too, whose words
    /// stand there (user, 2026-12-05: "the fact rows could line up w/ the
    /// stuff at the top"), and the pad's own lines (When) start their answer
    /// there (`MovePad.wordWidth`). One column, whatever stands above.
    ///
    /// **UNDER THE PAD'S BUBBLES, THEIR COLUMN (owner, 2026-12-22, of Earn:
    /// "the circles are all different and so is the text").** Since the
    /// sides became bubbles (2026-12-10) their mark stands `plateOutset` in
    /// and their words one gap after it, 30 points short of `wordsColumn`:
    /// a fact's mark stood at the page's edge and its words past theirs.
    /// With no chip line above, a fact's words start at `padColumn` and its
    /// mark is centred under the bubbles' (`moveMarkCentred`).
    static func column(chipsAbove: Bool) -> CGFloat { chipsAbove ? wordsColumn : padColumn }
    /// Where a pad bubble's words start, from the page's edge.
    static var padColumn: CGFloat { MovePad.inset + MovePad.plateOutset + MovePad.leadColumn + DS.Space.s3 }
    static let chipHeight: CGFloat = 40
    /// A chip's face or mark: the ramp's row tier (prd §1941), never a
    /// number of its own.
    static let chipMark: CGFloat = DS.Face.row
}

/// A chip line stands in this page's lines (`MoveReceipt.column(chipsAbove:)`).
struct MoveChipLinesKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct MoveWordsColumnKey: EnvironmentKey { static let defaultValue: CGFloat = MoveReceipt.wordsColumn }
private struct MoveMarkCentredKey: EnvironmentKey { static let defaultValue = false }
private struct MovePaperKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Where a receipt row's words start (`MoveReceipt.column(chipsAbove:)`).
    var moveWordsColumn: CGFloat {
        get { self[MoveWordsColumnKey.self] }
        set { self[MoveWordsColumnKey.self] = newValue }
    }
    /// **READY IS THE PAPER (user, 2026-12-06: "i do prefer how it doesn't
    /// have all those icons down the left"):** on it a receipt row is a
    /// printed line, its name grey at the left and its answer at the right,
    /// no mark leading.
    var movePaper: Bool {
        get { self[MovePaperKey.self] }
        set { self[MovePaperKey.self] = newValue }
    }
    /// Under the pad's two sides a receipt row's mark stands centred under
    /// their 44pt marks; under chip lines it keeps the label's left edge.
    var moveMarkCentred: Bool {
        get { self[MoveMarkCentredKey.self] }
        set { self[MoveMarkCentredKey.self] = newValue }
    }
}

// MARK: - The pick flies (prd §1933)

private struct MoveFlightKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
/// Where a line's pick lights: its place in the receipt, and how many lines
/// the hold reads (prd §1933).
private struct MoveHoldSlotKey: EnvironmentKey { static let defaultValue: (index: Int, count: Int)? = nil }

extension EnvironmentValues {
    /// **THE PICK FLIES INTO ITS CHIP (prd §1933):** Move's namespace, so a
    /// token row's mark and the Token chip are one thing moving.
    var moveFlight: Namespace.ID? {
        get { self[MoveFlightKey.self] }
        set { self[MoveFlightKey.self] = newValue }
    }
    var moveHoldSlot: (index: Int, count: Int)? {
        get { self[MoveHoldSlotKey.self] }
        set { self[MoveHoldSlotKey.self] = newValue }
    }
}

extension View {
    /// Matched by position only: the chip travels from the row's mark to its
    /// line, never stretched through the mark's size.
    @ViewBuilder func moveFlight(_ key: String?, in ns: Namespace.ID?) -> some View {
        if let key, let ns {
            matchedGeometryEffect(id: key, in: ns, properties: .position)
        } else {
            self
        }
    }
}

enum MoveFlight {
    /// One token on one network: the key its row and its chip share.
    static func key(symbol: String, network: String) -> String { "flight|\(symbol)|\(network)" }
}

/// **THE TITLE IS THE TYPE (prd §1934, user: "agree on 2").** A verb with
/// two kinds names both at the title's size, the one you are in white and
/// the other grey; a tap on the grey one switches. No Type line under it.
struct MoveKindTitle: View {
    struct Kind: Identifiable {
        let id: String
        let word: String
        let on: Bool
        let pick: () -> Void
    }
    let kinds: [Kind]
    var disabled = false

    /// **ONE SIZE FOR EVERY WORD (user, 2026-11-27, of Earn · Deposit ·
    /// Withdraw: "why is withdraw in smaller font").** Each word shrank on its
    /// own, so only the last that did not fit got smaller; the row now steps
    /// down a rung as a whole until it fits.
    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(.heading34)
            // Three words (Earn · Deposit · Withdraw) close up before they
            // step down, so every Move page's title is one size where it
            // can be (2026-12-08 walk: Earn's stood a rung under Swap's).
            row(.heading34, gap: DS.Space.s3)
            // **EVERY MOVE TITLE ONE SIZE (review item 3, 2026-12-09):** a
            // rung down made Earn's title smaller than Send's, and the page
            // jumped between verbs; where the words do not fit they wrap,
            // a kind to a line, never a word smaller than the next.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(kinds) { k in word(k, .heading34) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(disabled)
        .animation(DS.Motion.standard, value: kinds.map(\.on))
    }

    private func row(_ rung: DSTextStyle, gap: CGFloat = DS.Space.s4) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: gap) {
            ForEach(kinds) { k in word(k, rung) }
        }
    }

    private func word(_ k: Kind, _ rung: DSTextStyle) -> some View {
                Button {
                    guard !k.on else { return }
                    k.pick()
                    DSHaptic.selection()
                } label: {
                    Text(verbatim: k.word)
                        .dsText(rung)
                        .foregroundStyle(k.on ? DS.textPrimary : DS.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityAddTraits(k.on ? [.isSelected, .isHeader] : [])
    }
}

/// One line of the receipt: its word in the label column, then what answers it.
struct MoveReceiptLine<Content: View>: View {
    let label: String
    var labelInk: Color = DS.textSecondary
    /// A chip's line, or a fact's (`MoveReceipt.factHeight`).
    var height: CGFloat = MoveReceipt.lineHeight
    /// Its answer is a chip, so the receipt's words under it start where the
    /// chip's do (`MoveChipLinesKey`).
    var chip = false
    @ViewBuilder let content: () -> Content

    /// **THE HOLD READS THE RECEIPT (prd §1933):** while the act is held
    /// each line's word turns white in turn, top to bottom, at the hold's
    /// pace; let go and they go back.
    @State private var lit = false

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(verbatim: label)
                .dsText(.body20)
                .foregroundStyle(lit ? DS.textPrimary : labelInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: MoveReceipt.labelWidth, alignment: .leading)
                .accessibilityHidden(label.isEmpty)
            HStack(alignment: .center, spacing: 6) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Never wider than the page: a line that outgrows it scales down.
            .minimumScaleFactor(0.8)
        }
        .frame(height: height)
        .accessibilityElement(children: .contain)
        .moveHoldReads($lit)
        .preference(key: MoveChipLinesKey.self, value: chip)
    }
}

/// A line's turn in the hold's reading (prd §1933), for every line it has.
private struct MoveHoldReads: ViewModifier {
    @Binding var lit: Bool
    @Environment(\.moveHoldSlot) private var slot
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
        .task(id: slot == nil ? false : MoveHoldState.shared.held) {
            guard let slot else { return }
            guard MoveHoldState.shared.held else {
                withAnimation(DS.Motion.standard) { lit = false }
                return
            }
            let at = MoveDeck.hold * Double(min(slot.index, slot.count - 1) + 1) / Double(slot.count + 1)
            try? await Task.sleep(for: .seconds(still ? 0 : at))
            guard !Task.isCancelled, MoveHoldState.shared.held else { return }
            withAnimation(.easeOut(duration: 0.15)) { lit = true }
        }
    }
}

extension View {
    func moveHoldReads(_ lit: Binding<Bool>) -> some View { modifier(MoveHoldReads(lit: lit)) }
}

/// **A FACT IN THE PICKER'S ROW (prd §2065).** Its mark in the label column,
/// its words where the words above start (`moveWordsColumn`), a grey line under them: the shape the
/// lists that stand in the same place have (`MoveSentence.listRow`).
struct MoveReceiptRow<Lead: View>: View {
    let title: String
    var sub: String?
    var ink: Color = DS.textPrimary
    var rung: DSTextStyle = .heading20
    /// It opens a page.
    var door = false
    /// On the paper its lead still stands before its words: a step's tick.
    var paperLead = false
    @ViewBuilder let lead: () -> Lead

    @Environment(\.moveWordsColumn) private var column
    @Environment(\.moveMarkCentred) private var centred
    @Environment(\.movePaper) private var paper
    @State private var lit = false
    /// The line's pitch grows with the type (design pass D20): at the
    /// first accessibility size a fixed pitch let two lines touch.
    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1

    var body: some View {
        if paper { printed } else { listed }
    }

    /// A line of the paper: the name (the row's grey line) at the left, the
    /// answer at the right; a row of one line is that line, in its ink.
    private var printed: some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            if paperLead { lead().accessibilityHidden(true) }
            if let sub {
                // Name and answer on one line where both fit whole; else the
                // answer stands under its name (2026-12-09: at the first
                // accessibility size "You get" was cut to "Y…").
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: DS.Space.s2) {
                        printedName(sub).lineLimit(1)
                        Spacer(minLength: DS.Space.s2)
                        printedAnswer.layoutPriority(1)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        printedName(sub).fixedSize(horizontal: false, vertical: true)
                        printedAnswer
                    }
                    // Two lines are one fact: air round them, as a wrapped line has.
                    .padding(.vertical, DS.Space.s1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text(verbatim: title)
                    .dsText(.body20)
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                    // A line that wraps keeps the lines' air: a two-line
                    // warning ran flush into the fee under it (2026-12-08).
                    // One line is shorter than the row, so it does not move.
                    .padding(.vertical, DS.Space.s1)
                Spacer(minLength: DS.Space.s2)
            }
            if door {
                Image(systemName: "chevron.right").dsGlyph(.caption, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: MoveReceiptPaperMetrics.lineHeight * typeScale, alignment: .leading)
        .accessibilityElement(children: .combine)
        .moveHoldReads($lit)
    }

    private func printedName(_ sub: String) -> some View {
        Text(verbatim: sub.replacingOccurrences(of: "\n", with: ", "))
            .dsText(.body20)
            .foregroundStyle(lit ? DS.textPrimary : DS.textSecondary)
    }

    private var printedAnswer: some View {
        Text(verbatim: title)
            .dsText(.body20)
            .foregroundStyle(ink)
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var listed: some View {
        HStack(spacing: 0) {
            // A row with no mark keeps the column. Under the pad's sides its
            // mark stands centred under theirs (`MovePad.sideMark`; user,
            // 2026-12-05: "these should align too").
            ZStack(alignment: .leading) {
                Color.clear.frame(height: 1)
                lead().frame(width: centred ? MovePad.sideMark : nil)
                    .padding(.leading, centred ? MovePad.inset + MovePad.plateOutset : 0)
            }
                .frame(width: column, alignment: .leading)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .dsText(rung)
                    .foregroundStyle(ink)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
                if let sub {
                    Text(verbatim: sub)
                        .dsText(.label15)
                        .foregroundStyle(lit ? DS.textPrimary : DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // The lists' air (`walletRowPitch`), on the words: around the row,
            // Railgun's first one lost it.
            .padding(.vertical, FeedScreen.rowAir)
            .layoutPriority(1)
            Spacer(minLength: DS.Space.s2)
            if door {
                Image(systemName: "chevron.right").dsGlyph(.caption, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        // Every row one height, a line or two: the receipt keeps one beat.
        .frame(minHeight: MoveReceipt.rowHeight)
        .accessibilityElement(children: .combine)
        .moveHoldReads($lit)
    }
}

/// What leads a fact's row (prd §2065).
enum MoveFactLead: Equatable {
    case token(String, network: String? = nil)
    /// A network's bundled mark (`MoveSentence.networkMark`).
    case network(String?)
    /// An app's or a place's mark, by its catalogue name.
    case brand(String)
    /// A glyph for what has no mark of its own, on the disc the lists draw:
    /// `dollarsign` for what it costs, `clock.fill` for how long. A glyph a
    /// person has to decode is no mark (user, 2026-12-04, of a Σ: "what is
    /// this", "why not just use $"), so each one says its row plainly.
    /// **NO ROW WITHOUT ONE (user, 2026-12-05, of Aztec's "This iPhone ·
    /// Signs" and "Shield · Through": "we should have glyphs for things …
    /// there shouldn't be an empty row like that looks weird"):** a fact
    /// with no lead takes `MoveFactLead.glyph(forFact:)`.
    case symbol(String)
    /// A status: its glyph in its hue.
    case status(String, Color)
    case none

    /// A fact's glyph by its name, where it names no token, network or app:
    /// who signs, the route, the time, the cost, what it earns.
    static func glyph(forFact name: String) -> String {
        switch name {
        case String(localized: "Signs"): "iphone"
        case String(localized: "Co-signer"), String(localized: "Over $100 a day"): "key.fill"
        case String(localized: "Through"), String(localized: "Round-up"): "arrow.triangle.branch"
        case String(localized: "Arrives"), String(localized: "On its way"): "clock.fill"
        case String(localized: "Fee"), String(localized: "Fees"), String(localized: "Cost"), String(localized: "Costs"),
             String(localized: "Network fee"), String(localized: "zk.money keeps"): "dollarsign"
        case String(localized: "Earned"), String(localized: "Earns"): "chart.line.uptrend.xyaxis"
        case String(localized: "Casberi tells you when"): "bell.fill"
        case String(localized: "Take back"): "arrow.uturn.backward"
        // Where a buy lands is an account, as From is (2026-12-05 walk).
        case String(localized: "From"), String(localized: "Arrives in"): "wallet.bifold"
        case String(localized: "To"): "person"
        default:
            name.hasPrefix(String(localized: "In a year")) ? "chart.line.uptrend.xyaxis"
                : name.hasPrefix(String(localized: "Gas from")) ? "fuelpump.fill"
                : name.hasPrefix(String(localized: "Finishing")) ? "arrow.clockwise"
                : name.hasPrefix(String(localized: "Claimed")) ? "eye.fill"
                : "info.circle"
        }
    }
}

struct MoveFactMark: View {
    let lead: MoveFactLead

    var body: some View {
        switch lead {
        case .token(let t, let n): MoveRowMark(token: t, network: n, size: MoveDeck.lead)
        case .network(let n?): MoveRowMark(network: n, size: MoveDeck.lead)
        case .network(nil): disc("network")
        case .brand(let b): BridgeIcon(name: b, size: DS.Face.row, circular: true)
        case .symbol(let g): disc(g)
        case .status(let g, let hue): MoveReceiptGlyph(symbol: g, ink: hue)
        case .none: EmptyView()
        }
    }

    private func disc(_ symbol: String) -> some View {
        Circle().fill(DS.fillStrong)
            .frame(width: MoveDeck.lead, height: MoveDeck.lead)
            .overlay(Image(systemName: symbol).dsGlyph(.subhead, weight: .semibold).foregroundStyle(DS.textSecondary))
    }
}

/// A row's lead when it has no mark: a glyph, the mark's size.
struct MoveReceiptGlyph: View {
    let symbol: String
    let ink: Color

    var body: some View {
        // As wide as the marks over and under it, so every lead has one left edge.
        Image(systemName: symbol)
            .resizable()
            .scaledToFit()
            .foregroundStyle(ink)
            .frame(width: MoveDeck.lead, height: MoveDeck.lead)
            .accessibilityHidden(true)
    }
}

/// **THE STATUS SAYS WHERE IT IS, IN PLACE (prd §1933):** one word that
/// turns into the next (Signing, Sending, On its way), never a row of chips.
struct MoveStatusLine: View {
    let word: String
    var ink: Color = DS.textPrimary

    var body: some View {
        MoveReceiptLine(label: String(localized: "Status"), height: MoveReceipt.factHeight) {
            Text(verbatim: word)
                .dsText(.body20)
                .foregroundStyle(ink)
                .contentTransition(.interpolate)
                .padding(.leading, 16)
                .animation(DS.Motion.standard, value: word)
        }
        .accessibilityElement(children: .combine)
    }
}

/// How a chip reads: answered, still to answer, the one open, or a warning.
enum MoveChipTone: Equatable {
    case answered, empty, open, warn, aztec, aztecOpen, done
}

/// The chip's face: a mark, its words, a caret while a figure is typed.
struct MoveChipLabel: View {
    let text: String
    var mark: MoveRowMark?
    /// A face of its own in place of a mark (a contact's).
    var face: AnyView?
    var tone: MoveChipTone = .answered
    var caret = false
    /// A quick amount on the Amount line: tighter at its sides.
    var compact = false
    var glyph: String?
    /// A glyph after the words: Details' chevron.
    var trail: String?

    var body: some View {
        // **THE WORDS LEAD, THE MARK FOLLOWS (prd §2073):** a mark before
        // the words put them 28pt further in than a chip without one, so the
        // chips' words stood on two edges. Every chip's words start at
        // `chipInset`; a face or mark ends the chip.
        HStack(spacing: DS.Space.s2) {
            if face == nil, mark == nil, let glyph {
                Image(systemName: glyph).dsGlyph(.caption, weight: .semibold).accessibilityHidden(true)
            }
            Text(verbatim: text)
                .dsText(compact ? .label15 : .heading20)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .monospacedDigit()
                .contentTransition(.numericText())
                .layoutPriority(1)
            if caret {
                // A caret at the chip's own size: Move's blinks at the
                // sentence's and pushed the figure out of its chip.
                Capsule().fill(tone == .warn ? DS.attentionInk : DS.moveInk).frame(width: 2, height: 18)
                    .accessibilityHidden(true)
            }
            if let face {
                face.frame(width: MoveReceipt.chipMark, height: MoveReceipt.chipMark)
            } else if let mark {
                MoveRowMark(token: mark.token, network: mark.network, brand: mark.brand, size: MoveReceipt.chipMark)
            }
            if let trail {
                Image(systemName: trail).dsGlyph(.caption, weight: .semibold).accessibilityHidden(true)
            }
        }
        .foregroundStyle(ink)
        .padding(.leading, compact ? 10 : MoveReceipt.chipInset)
        .padding(.trailing, (mark != nil || face != nil) ? 6 + badgeRoom : (compact ? 10 : MoveReceipt.chipInset))
        .frame(height: MoveReceipt.chipHeight)
        .background(fill, in: Capsule())
        .contentShape(Capsule())
        // The figure being typed is never cut to make room: the quick chips
        // beside it give way.
        .fixedSize(horizontal: caret || compact, vertical: false)
    }

    /// A network's badge sits off the mark's corner (`MoveRowMark`); at the
    /// chip's end it needs the room, or it stands past the pill.
    private var badgeRoom: CGFloat { mark?.network != nil && mark?.token != nil ? MoveReceipt.chipMark / 6 : 0 }

    private var ink: Color {
        switch tone {
        case .answered, .done: DS.textPrimary
        case .empty: DS.textSecondary
        case .open: DS.moveInk
        case .warn: DS.attentionInk
        case .aztec, .aztecOpen: DS.textPrimary
        }
    }

    private var fill: Color {
        switch tone {
        case .open, .aztecOpen: DS.fillStrong
        // **DONE, THE CHIPS GO FLAT (prd §1932):** the answers stay where
        // they were, their fills drain, and the page reads as a receipt.
        case .done: .clear
        default: DS.fillFaint
        }
    }
}

/// A fact on the receipt: its word in the label column, its value where a
/// chip's words start (prd §1932).
struct MoveReceiptFact: View {
    let label: String
    let value: String
    var ink: Color = DS.textPrimary
    var marks: AnyView? = nil

    var body: some View {
        MoveReceiptLine(label: label, height: MoveReceipt.factHeight) {
            HStack(spacing: DS.Space.s2) {
                if let marks { marks }
                Text(verbatim: value)
                    .dsText(.body20)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .monospacedDigit()
            }
            .padding(.leading, 16)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A chip that is tapped.
struct MoveChip: View {
    let text: String
    var mark: MoveRowMark?
    var face: AnyView?
    var tone: MoveChipTone = .answered
    var caret = false
    var compact = false
    var glyph: String?
    var trail: String?
    var disabled = false
    /// Nothing typed yet: the field's figure is a grey "0" (prd §1989).
    var placeholder = false
    /// Inside the open field, before the figure: a price's + / − (prd §1989).
    var lead: AnyView? = nil
    /// Inside the open field, at its end: the unit it is typed in (prd §1989).
    var accessory: AnyView? = nil
    let action: () -> Void

    var body: some View {
        if caret {
            MoveField(text: text, tone: tone, placeholder: placeholder, lead: lead, accessory: accessory,
                      disabled: disabled, action: action)
        } else {
            Button {
                action()
                DSHaptic.selection()
            } label: {
                MoveChipLabel(text: text, mark: mark, face: face, tone: tone, caret: caret, compact: compact, glyph: glyph, trail: trail)
            }
            .buttonStyle(PressSpring())
            .disabled(disabled)
            .accessibilityAddTraits(tone == .open || tone == .aztecOpen ? [.isSelected] : [])
        }
    }
}

/// **THE OPEN CHIP IS THE FIELD (prd §1989, user picked A on the canvas
/// "Move custom input").** A figure being typed stretches its chip across
/// the line, as To's search does: the figure at `heading24`, its unit a step
/// down and grey, a blinking caret, and the unit it is typed in at the
/// field's end, beside the number it changes. Tapped, it closes.
struct MoveField: View {
    let text: String
    var tone: MoveChipTone = .open
    var placeholder = false
    var lead: AnyView? = nil
    var accessory: AnyView? = nil
    var disabled = false
    /// Inside a pad row's well (When, open): the row draws the fill and the
    /// word, so the field draws neither.
    var bare = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let lead { lead.padding(.trailing, DS.Space.s2) }
            Button {
                action()
                DSHaptic.selection()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(verbatim: parts.figure)
                        .dsText(.heading24)
                        .monospacedDigit()
                        .foregroundStyle(figureInk)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .layoutPriority(1)
                    MoveCaret(ink: tone == .warn ? DS.attentionInk : DS.moveInk, width: 2, height: 24)
                        .alignmentGuide(.firstTextBaseline) { d in d[.bottom] - 5 }
                        .padding(.leading, 2)
                    if let unit = parts.unit {
                        Text(verbatim: unit)
                            .dsText(.heading20)
                            .foregroundStyle(DS.textSecondary)
                            .lineLimit(1)
                            .padding(.leading, 6)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: MoveReceipt.chipHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .disabled(disabled)
            .accessibilityLabel(Text(verbatim: placeholder ? "0" : text))
            .accessibilityHint(Text("Closes the keys"))
            if let accessory { accessory }
        }
        .padding(.leading, bare ? 0 : lead == nil ? 16 : 5)
        .padding(.trailing, bare ? 0 : accessory == nil ? 16 : 2)
        .frame(maxWidth: .infinity, minHeight: MoveReceipt.chipHeight, maxHeight: MoveReceipt.chipHeight, alignment: .leading)
        .background(bare ? AnyShapeStyle(Color.clear) : AnyShapeStyle(tone == .aztecOpen ? DS.aztecInk.opacity(0.18) : DS.fillStrong), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isSelected)
    }

    /// "0.05 ETH" is a figure and its unit; "$50" and "12.5" are a figure.
    private var parts: (figure: String, unit: String?) {
        if placeholder {
            if let space = text.lastIndex(of: " ") { return ("0", String(text[text.index(after: space)...])) }
            return (text.hasPrefix("$") ? "$0" : "0", nil)
        }
        guard let space = text.lastIndex(of: " ") else { return (text, nil) }
        let unit = String(text[text.index(after: space)...])
        guard unit.contains(where: \.isLetter) || unit == "%" else { return (text, nil) }
        return (String(text[..<space]), unit)
    }

    private var figureInk: Color {
        if placeholder { return DS.textTertiary }
        switch tone {
        case .warn: return DS.attentionInk
        case .aztec, .aztecOpen: return DS.textPrimary
        default: return DS.textPrimary
        }
    }
}

/// **WHAT THE FIGURE MEANS, UNDER IT (prd §1989).** The line under an open
/// field, with no word: what you have before a digit, the figure in the
/// other unit while you type, the balance in amber once it is over (the foot
/// says by how much). Where the field's figure starts.
struct MoveFieldNote: View {
    let text: String
    var ink: Color = DS.textSecondary
    /// Where the words start: the line's words column, or a pill's text
    /// on the pad (prd §2076 item 13), so the note reads as that pill's.
    var inset: CGFloat = MoveReceipt.wordsColumn

    var body: some View {
        // It belongs to the field over it: half the line's height, and the
        // gap between them taken back, so it reads as the field's caption.
        Text(verbatim: text)
            .dsText(.label15)
            .foregroundStyle(ink)
            .monospacedDigit()
            // Wraps rather than cut off (2026-11-27, user: "don't have the
            // ellipsis"): a note truncated reads as more to read.
            .lineLimit(1...3)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
            .padding(.leading, inset)
            .frame(maxWidth: .infinity, minHeight: MoveReceipt.lineHeight / 2, alignment: .leading)
            .padding(.top, -MoveReceipt.gap / 2)
            .animation(DS.Motion.standard, value: text)
            .transition(.opacity)
    }

    /// Base units as a plain figure, rounded down to `places`: "1.25".
    static func plain(units: String?, decimals: Int, places: Int = 6) -> String? {
        guard let units, var d = Decimal(string: units) else { return nil }
        d /= pow(10, decimals)
        var r = Decimal()
        NSDecimalRound(&r, &d, places, .down)
        return NSDecimalNumber(decimal: r).stringValue
    }

    /// What a plain typed figure says against a plain balance in one unit
    /// ("0.25" of "1.5"): what you have, what is left of it, or amber once over.
    static func against(typed: String, have: String?, symbol: String) -> (text: String, ink: Color)? {
        guard let have, let h = Decimal(string: have) else { return nil }
        let haveWords = "\(MoveSentence.grouped(have)) \(symbol)"
        guard let t = Decimal(string: typed), t > 0 else { return (String(localized: "You have \(haveWords)"), DS.textSecondary) }
        if t > h { return (String(localized: "You have \(haveWords)"), DS.attentionInk) }
        // "You have" before a digit and after it, as Send's line (the
        // 2026-12-08 walk: "of 248.4 USDC" changed the line's grammar
        // mid-typing on Earn and the private sends).
        return (String(localized: "You have \(haveWords)"), DS.textSecondary)
    }
}

/// **THE OPEN CHIP IS THE SEARCH (prd §1931, user: "when you tap choose you
/// could be inside a search bar w/ the list already populated").** The chip
/// stretches across its line, the magnifier and the caller's field in it.
struct MoveChipField<Field: View>: View {
    @ViewBuilder let field: () -> Field

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: "magnifyingglass")
                .dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.textSecondary)
                .accessibilityHidden(true)
            field()
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: MoveReceipt.chipHeight, maxHeight: MoveReceipt.chipHeight, alignment: .leading)
        .background(DS.fillStrong, in: Capsule())
    }
}

/// **THE QUICK AMOUNTS ARE THE KEYPAD'S TOP ROW (prd §1932, user picked
/// 2b):** three equal chips over the keys, the Amount line keeping the
/// figure alone, so a long figure never pushes the page.
struct MoveQuickKeys: View {
    struct Key: Identifiable {
        let id: String
        let word: String
        var on = false
        let act: () -> Void

        /// **ONE MAX (user, 2026-11-26: "the 'max' button is different on
        /// different screens. please make sure it is the same").** Every
        /// amount's whole is this key, worded "Max" on every page.
        static func max(on: Bool, _ act: @escaping () -> Void) -> Key {
            Key(id: "max", word: String(localized: "Max"), on: on, act: act)
        }

        /// A share of what there is, "25%" or "50%"; 100 is `max`.
        static func share(_ percent: Int, on: Bool, _ act: @escaping () -> Void) -> Key {
            percent >= 100 ? max(on: on, act) : Key(id: "\(percent)", word: "\(percent)%", on: on, act: act)
        }
    }

    /// The shares every amount offers: 25%, 50%, Max.
    static let shares = [25, 50, 100]
    let keys: [Key]
    var disabled = false
    /// The lit key's ink: the pick's, or Aztec's own (prd §1779).
    var onInk: Color = DS.moveInk

    var body: some View {
        HStack(spacing: MoveReceipt.gap) {
            ForEach(keys) { k in
                Button {
                    k.act()
                    DSHaptic.selection()
                } label: {
                    Text(verbatim: k.word)
                        .dsText(.heading20)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        // A key that cannot act looks it (prd §83).
                        .foregroundStyle(disabled ? DS.textTertiary : k.on ? onInk : DS.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: MoveReceipt.lineHeight)
                        .background(k.on ? DS.fillStrong : DS.fillFaint, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(PressSpring())
                .accessibilityAddTraits(k.on ? [.isSelected] : [])
            }
        }
        .disabled(disabled)
        .animation(DS.Motion.standard, value: keys.map(\.on))
    }
}

/// **THE FIGURE IN THE OTHER UNIT, A TAP FLIPS TO IT (as public Send's and
/// Swap's Amount row, 2026-12-08).** The private pages, Earn and Tacit drew
/// `MoveUnitSwitch` where Send had retired it, so the same row changed its
/// control from one page to the next. `tokens` is the amount in the token,
/// whichever unit is being typed.
struct MoveUnitFlip: View {
    let symbol: String
    let dollars: Bool
    let tokens: String
    let price: Double?
    let pick: (Bool) -> Void

    private var value: String {
        if dollars { return tokens.isEmpty ? "0" : MoveSentence.grouped(tokens) }
        let usd = MoveDollars.usd(from: tokens, price: price)
        return "$" + (usd.isEmpty ? "0" : MoveSentence.grouped(usd))
    }

    var body: some View {
        let word = dollars ? symbol : String(localized: "In dollars")
        Button {
            pick(!dollars)
            DSHaptic.selection()
        } label: {
            MovePadFact(word: word, value: value, flips: true)
                .frame(minHeight: DS.Hit.min)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .fixedSize()
        .accessibilityLabel(Text(verbatim: word + ", " + value))
        .accessibilityHint(Text("Types the amount in the other unit"))
    }
}

/// **$ | TOKEN (prd §1931, user: "something that allows the amount to change
/// between dollars or tokens").** Two segments on one track at the end of
/// the Token line; the lit one is the unit typed in.
struct MoveUnitSwitch: View {
    let symbol: String
    let dollars: Bool
    var disabled = false
    /// The first segment's word: "$", or a price's "%" (prd §1989).
    var first = "$"
    let pick: (Bool) -> Void

    var body: some View {
        HStack(spacing: 0) {
            segment(first, on: dollars) { pick(true) }
            segment(symbol, on: !dollars) { pick(false) }
        }
        .padding(3)
        .frame(height: 36)
        .background(DS.fillFaint, in: Capsule())
        .fixedSize()
        .disabled(disabled)
        .animation(DS.Motion.standard, value: dollars)
    }

    private func segment(_ word: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button {
            act()
            DSHaptic.selection()
        } label: {
            Text(verbatim: word)
                .dsText(.label15)
                .lineLimit(1)
                .foregroundStyle(on ? DS.textPrimary : DS.textSecondary)
                .padding(.horizontal, 10)
                .frame(minWidth: 36, minHeight: 30)
                .background { if on { Capsule().fill(DS.fillStrong) } }
                .dsTapTarget()
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(word == "$" ? Text("Dollars") : word == "%" ? Text("Percent") : Text(verbatim: word))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

extension View {
    /// A Move list row's lead: centred on the fields' mark, in their column.
    func moveListLead() -> some View { modifier(MoveListLead()) }
}

/// Under an open place its tokens start at the place's NAME: the mark's
/// left edge on that edge, the words one gap after (the fields' column
/// twice over pushed a token's name half-way across the row).
private struct MoveListLead: ViewModifier {
    @Environment(\.moveListNested) private var nested
    func body(content: Content) -> some View {
        if nested {
            content.frame(width: DS.Mark.row + DS.Space.s3, alignment: .leading)
        } else {
            content.frame(width: MovePad.pillMark)
                .frame(width: MoveReceipt.listColumn, alignment: .leading)
        }
    }
}

extension EnvironmentValues {
    /// The row is a token under an open place (`MoveTokenGrid`).
    @Entry var moveListNested = false
}
