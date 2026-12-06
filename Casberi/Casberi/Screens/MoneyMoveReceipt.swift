import SwiftUI

/// **A MOVE'S RECEIPT LEADS WITH ITS AMOUNT (prd §2056, user, 2026-12-04, of
/// the Sent sheet: "this just looks bad"; of the redrawn one, "Build
/// both").** It was §2022's Ready page: "Sent" over six lines of equal
/// weight, the amount third, the answers in two columns. Now: who it went
/// between, the amount at the balance's size, what happened and when in one
/// grey line, then every other fact in one column, its answer at the right
/// edge.
///
/// The token crosses from one end to the other once as the sheet opens. The
/// other side's face is the door its line was: it opens what you know about
/// that address.
///
/// Composed by `ThingSheetView.moneyMoveReceipt(_:)` for the Wallet's moves
/// only: card charges, bank rows, bills and balances keep their head.
struct MoneyMoveReceipt: View {
    enum Mark: Equatable {
        case asset(String)
        case address(String)
        case app(String)
        /// A glyph in a place's ink: Aztec's diamond (prd §1779).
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

    /// One end the money went between.
    struct End {
        let mark: Mark
        /// What VoiceOver calls it, when it opens something.
        var name: String = ""
        var open: (() -> Void)? = nil
    }

    /// What happened, with whom: "Sent to Sam", "Swapped from 0.15 ETH".
    let title: String
    /// Left to right, where it came from and where it went. Nil where an end
    /// has no mark to wear (a private move's "Private").
    var ends: (from: End, to: End)? = nil
    var when: Date? = nil
    /// How it ended, as the paper's stamp ("Swapped"): only a move that is
    /// over wears one, and then `sub` says the rest of the title ("From
    /// 1,240 USDC") so the word is said once.
    var stamp: String? = nil
    var sub: String? = nil
    let lines: [Line]
    let facts: [MoveDeckFacts.Fact]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    private var lead: Line? { lines.last(where: \.leads) }

    /// The token that crosses: the leading amount's own, when both ends are
    /// places it can cross between (a swap's ends are its two tokens).
    private var traveller: String? {
        guard let ends, case .asset(let symbol)? = lead?.mark else { return nil }
        if case .asset = ends.from.mark { return nil }
        return symbol
    }

    /// The day as the feed says it, and the clock.
    private var whenWords: String? {
        when.map { "\(FeedScreen.dayWord($0)), \($0.formatted(date: .omitted, time: .shortened))" }
    }

    /// The grey line under the amount: the title, or with a stamp the part
    /// of it the stamp does not say.
    private var said: String { stamp != nil ? (sub ?? title) : title }

    var body: some View {
        // **ON PAPER (user, 2026-12-05: "i like the receipt with dark
        // paper"):** the strip Move printed when it landed, as it was left.
        MoveReceiptPaper(stamp: stamp, stampTop: MoveReceiptPaperMetrics.inset + (DS.Face.sheet - 36) / 2) { sheet }
            .padding(.horizontal, DSRoomChassis.leadInset + DS.Space.s1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .onAppear {
                guard !arrived else { return }
                if reduceMotion {
                    arrived = true
                } else {
                    withAnimation(DS.Motion.folder.delay(DS.Motion.duration)) { arrived = true }
                }
            }
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let ends {
                endsRow(ends)
                    .padding(.bottom, DS.Space.s4)
            } else if let token = lead?.mark {
                // With one end to show (a private move), the token and the
                // place it went into or came from.
                markView(token)
                    .overlay(alignment: .bottomTrailing) {
                        if let place = lines.first(where: { !$0.leads && $0.mark != nil })?.mark {
                            markView(place, badge: true)
                                .padding(DS.Space.s1 / 2)
                                .background(DS.receiptPaper, in: Circle())
                                .offset(x: DS.Space.s2, y: DS.Space.s1)
                        }
                    }
                    .accessibilityHidden(true)
                    .padding(.bottom, DS.Space.s4)
            }
            if let lead {
                Text(verbatim: lead.value)
                    .dsText(.price40)
                    .foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(verbatim: [said, whenWords].compactMap { $0 }.joined(separator: " · "))
                    .dsText(.fact15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(2)
                    .padding(.top, DS.Space.s1)
            } else {
                // A move whose row carries no amount: its words lead.
                Text(verbatim: title)
                    .dsText(.heading34)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if let whenWords {
                    Text(verbatim: whenWords)
                        .dsText(.fact15)
                        .foregroundStyle(DS.textSecondary)
                        .padding(.top, DS.Space.s1)
                }
            }
            // **THE LINES SIT CLOSE (user, 2026-12-05: "collapse the lines so
            // there is no space"):** nothing here is a door, so no line keeps
            // the 48pt a finger needs.
            let listed = lines.filter { !$0.leads }.map { MoveDeckFacts.Fact(name: $0.label, value: $0.value) } + facts
            if !listed.isEmpty {
                MoveDeckFacts(facts: listed, lines: true, lineHeight: MoveReceiptPaperMetrics.lineHeight)
                    .padding(.top, MoveReceipt.gap)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Between the two ends: the chevron's room, and how far the token goes.
    private static let between: CGFloat = DS.Hit.min

    private func endsRow(_ ends: (from: End, to: End)) -> some View {
        HStack(spacing: 0) {
            end(ends.from)
            // The review's arrow, turned to run with the ends (canvas "Move:
            // things to tighten", item 6): it drew ↓ there and › here.
            Image(systemName: "arrow.right")
                .dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.textSecondary)
                .frame(width: Self.between)
                .accessibilityHidden(true)
            end(ends.to)
        }
        .overlay(alignment: .bottomLeading) {
            if let traveller {
                AssetMark(name: traveller, size: DS.Face.row)
                    .padding(DS.Space.s1 / 2)
                    .background(DS.receiptPaper, in: Circle())
                    .offset(x: DS.Face.sheet - DS.Face.row + DS.Space.s1
                               + (arrived ? DS.Face.sheet + Self.between : 0),
                            y: DS.Space.s1)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func end(_ end: End) -> some View {
        if let open = end.open {
            Button {
                open()
                DSHaptic.selection()
            } label: {
                markView(end.mark)
            }
            .buttonStyle(PressSpring())
            .accessibilityLabel(Text(verbatim: end.name))
            .accessibilityHint(Text("Opens what you know about this address"))
        } else {
            markView(end.mark)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func markView(_ mark: Mark, badge: Bool = false) -> some View {
        let size = badge ? DS.Face.row : DS.Face.sheet
        switch mark {
        case .asset(let symbol):
            AssetMark(name: symbol, size: size)
        case .address(let address):
            // Always an end, never a badge: a badge is a place.
            WalletFace(address: address, size: DS.Face.sheet, circular: true)
        case .app(let name):
            BridgeIcon(name: name, size: size)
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

    /// The amount the receipt leads with (`Line.leads`).
    static func leadLine(_ label: String, _ figure: String) -> Line {
        var line = amountLine(label, figure)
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
