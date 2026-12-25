import SwiftUI

/// **A MONEY RECORD'S SHEET IS WHO, THE PAPER, WHAT YOU CAN DO, YOUR HISTORY
/// WITH THEM (user, 2026-12-07, of the canvas "Activity and its sub pages":
/// "the transactions sheets as designed on the board are good to go").**
/// Five sheets had three habits: the name said in the title, the stamp and a
/// line; "Amount" labelling a 40pt figure; a green stamp on money going out.
///
/// Now the head is the other side, its mark and its name on one line, and
/// when. The paper is the amount, what it was worth or what it was for
/// under it, the stamp, and only the lines the head and the figure have not
/// said. A stamp is the paper's ink unless money came in; green is money in
/// on every page. A move still running wears no stamp: its state word, in
/// its ink, stands where the stamp will land.
///
/// Composed by `ThingSheetView.moneyMoveReceipt(_:)` (the Wallet's moves,
/// printed as the sheet opens) and `moneyPlainReceipt(_:)` (a charge, a bank
/// row, a bill: handed over, never printed).
struct MoneyMoveReceipt: View {
    enum Mark: Equatable {
        case asset(String)
        case address(String)
        case app(String)
        /// A bank account's row wears its bank's mark.
        case bank(String?)
        /// A glyph in a place's ink: Aztec's diamond.
        case aztec
    }

    struct Line: Identifiable {
        let label: String
        let value: String
        var mark: Mark? = nil
        /// The amount the receipt leads with: drawn as the figure, never as
        /// a line. A swap's is what you got.
        var leads = false
        var id: String { label }
    }

    /// Where a move that is not over stands, in its ink.
    struct Status {
        let word: String
        var ink: Color = DS.attentionInk
    }

    /// The other side: "Blue Bottle", "Savings", "USDC for ETH".
    let title: String
    /// The other side's mark, before its name.
    var mark: Mark? = nil
    /// What the head opens: what you know about the other side's address.
    var open: (() -> Void)? = nil
    var when: Date? = nil
    /// How it ended, as the paper's stamp ("Swapped"): only a move that is
    /// over wears one.
    var stamp: String? = nil
    /// Money came in: the figure and the stamp take green.
    var gain = false
    var status: Status? = nil
    /// Under the figure, grey: what it was worth, what it was for, what
    /// arrives.
    var worth: String? = nil
    let lines: [Line]
    let facts: [MoveDeckFacts.Fact]
    /// Feeds out as the sheet opens: a move Casberi made. A charge or a bank
    /// row Casberi only read lies on the page as it was handed over.
    var prints = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The mark has dropped into the head.
    @State private var dropped = false

    private var lead: Line? { lines.last(where: \.leads) }

    /// The day as the feed says it, and the clock.
    private var whenWords: String? {
        when.map { "\(FeedScreen.dayWord($0)), \($0.formatted(date: .omitted, time: .shortened))" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
            if let whenWords {
                Text(verbatim: whenWords)
                    .dsText(.label15)
                    .foregroundStyle(DS.textSecondary)
                    .padding(.top, DS.Space.s1)
            }
            // No slot (user, 2026-12-07: "do we even need it?"): the paper
            // comes out of an edge no one sees, under the time.
            // **NO GREEN ON THE PAPER (2026-12-08, user: "green receipts"):**
            // the "+" and the word Received say it came in; the paper keeps
            // its one ink, as Sent's does.
            MoveReceiptPaper(stamp: stamp, prints: prints, travel: -MoveReceiptPaperMetrics.travel,
                             stampInk: DS.textPrimary) { sheet }
                .mask(alignment: .top) {
                    Rectangle()
                        .padding(.horizontal, -DS.Space.s6)
                        .padding(.bottom, -DS.Space.s6)
                }
                .padding(.top, DS.Space.s4)
        }
        .padding(.horizontal, DSRoomChassis.leadInset + DS.Space.s1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .onAppear {
            guard !dropped else { return }
            if reduceMotion || !prints {
                dropped = true
            } else {
                withAnimation(DS.Motion.stamp.delay(0.1)) { dropped = true }
            }
        }
    }

    /// Who it was with: the mark and the name, one line. A door when the
    /// other side is an address.
    @ViewBuilder
    private var head: some View {
        let row = HStack(alignment: .center, spacing: DS.Space.s3) {
            if let mark {
                markView(mark)
                    .rotation3DEffect(.degrees(dropped ? 720 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                    .offset(y: dropped ? 0 : -DS.Space.s6)
                    .opacity(dropped ? 1 : 0)
                    .accessibilityHidden(true)
            }
            Text(verbatim: title)
                .dsText(.heading24)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(minHeight: DSFeed.headHeight, alignment: .leading)
        if let open {
            Button {
                open()
                DSHaptic.selection()
            } label: {
                row.contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .accessibilityHint(Text("Opens what you know about this address"))
        } else {
            row
        }
    }

    /// What the stamp takes from the amount's line: its longest word
    /// ("Received", "Swapped") at its angle, so a long figure shrinks
    /// beside it and never runs under it.
    private static let stampRoom: CGFloat = 140

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                if let lead {
                    Text(verbatim: lead.value)
                        .dsText(.price40)
                        .foregroundStyle(DS.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                Spacer(minLength: 0)
                if let status {
                    Text(verbatim: status.word)
                        .dsText(.price20)
                        .foregroundStyle(status.ink)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.trailing, stamp == nil ? 0 : Self.stampRoom)
            if let worth {
                Text(verbatim: worth)
                    .dsText(.label15)
                    .foregroundStyle(DS.textSecondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .padding(.top, DS.Space.s1 / 2)
            }
            // **THE LINES SIT CLOSE (user, 2026-12-05: "collapse the lines so
            // there is no space"):** nothing here is a door, so no line keeps
            // the 48pt a finger needs.
            let listed = lines.filter { !$0.leads }.map { MoveDeckFacts.Fact(name: $0.label, value: $0.value) } + facts
            if !listed.isEmpty {
                MoveReceiptPerforation()
                    .padding(.top, MoveReceipt.gap)
                MoveDeckFacts(facts: listed, lines: true, lineHeight: MoveReceiptPaperMetrics.lineHeight)
                    .padding(.top, MoveReceipt.gap)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func markView(_ mark: Mark) -> some View {
        let size = DS.Face.row
        switch mark {
        case .asset(let symbol):
            AssetMark(name: symbol, size: size)
        case .address(let address):
            WalletFace(address: address, size: size, circular: true)
        case .app(let name):
            BridgeIcon(name: name, size: size)
        case .bank(let connID):
            BankMark(connID: connID, size: size)
        case .aztec:
            Image(systemName: "diamond")
                .dsGlyph(.title, weight: .semibold)
                .foregroundStyle(DS.aztecInk)
                .frame(width: size, height: size)
        }
    }
}

extension MoneyMoveReceipt {
    /// "1 USDC" as its number and its unit's mark; a figure with no unit
    /// draws no mark.
    static func amountLine(_ label: String, _ figure: String) -> Line {
        let parts = MoneyReceipt.split(figure)
        let bare = parts.number.trimmingCharacters(in: CharacterSet(charactersIn: "+-−"))
        let value = [bare, parts.unit ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        return Line(label: label, value: value.isEmpty ? figure : value, mark: parts.unit.map { .asset($0) })
    }

    /// The amount the receipt leads with (`Line.leads`); money that came in
    /// says so with its sign.
    static func leadLine(_ label: String, _ figure: String, gain: Bool = false) -> Line {
        var line = amountLine(label, figure)
        if gain { line = Line(label: line.label, value: "+" + line.value, mark: line.mark) }
        line.leads = true
        return line
    }

    /// A place's line: Aztec wears its diamond, any other app its icon.
    static func placeLine(_ label: String, _ place: String) -> Line {
        Line(label: label, value: place, mark: place == "Aztec" ? .aztec : .app(place))
    }

    /// What it was worth or cost, in dollars, as Move's Ready says a fee:
    /// under a cent says so.
    static func dollars(_ usd: Double) -> String {
        usd < 0.01 ? String(localized: "Under a cent") : MoveSentence.money(usd)
    }
}
