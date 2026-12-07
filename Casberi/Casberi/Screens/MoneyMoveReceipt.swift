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
    /// The coin has dropped into the amount.
    @State private var dropped = false

    private var lead: Line? { lines.last(where: \.leads) }

    /// The coin that drops into the amount: the leading amount's own token,
    /// else the end the money went to.
    private var coin: Mark? { lead?.mark ?? ends?.to.mark }

    /// The other side's door, as a line of the paper: the end that opens
    /// what you know about an address.
    private var door: (label: String, end: End)? {
        guard let ends else { return nil }
        if ends.to.open != nil { return (String(localized: "To"), ends.to) }
        if ends.from.open != nil { return (String(localized: "From"), ends.from) }
        return nil
    }

    /// The day as the feed says it, and the clock.
    private var whenWords: String? {
        when.map { "\(FeedScreen.dayWord($0)), \($0.formatted(date: .omitted, time: .shortened))" }
    }

    var body: some View {
        // **THE SLIP PRINTS AGAIN (user, 2026-12-06, of the canvas "Wallet
        // activity sheets": "i like B"):** what happened and when stand
        // over the paper as the page's name; the paper Move printed when it
        // landed feeds down out of its slot as the sheet opens, the coin
        // drops into the amount, the stamp lands last.
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .dsText(.heading28)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if let whenWords {
                Text(verbatim: whenWords)
                    .dsText(.fact15)
                    .foregroundStyle(DS.textSecondary)
                    .padding(.top, DS.Space.s1 / 2)
            }
            Capsule()
                .fill(DS.fillFaint)
                .frame(height: Self.slot)
                .padding(.top, DS.Space.s4)
                .accessibilityHidden(true)
            MoveReceiptPaper(stamp: stamp, prints: true, travel: -MoveReceiptPaperMetrics.travel) { sheet }
                .padding(.horizontal, DS.Space.s2)
                .padding(.top, -Self.slot / 2)
                // Out of the slot: nothing of the paper shows above it.
                .mask(alignment: .top) {
                    Rectangle()
                        .padding(.horizontal, -DS.Space.s6)
                        .padding(.bottom, -DS.Space.s6)
                }
        }
        .padding(.horizontal, DSRoomChassis.leadInset + DS.Space.s1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .onAppear {
            guard !dropped else { return }
            if reduceMotion {
                dropped = true
            } else {
                // Once most of the paper is out, before the stamp.
                withAnimation(.spring(duration: 0.55, bounce: 0.3)
                                .delay(MoveReceiptPaperMetrics.feedSeconds * 0.8)) { dropped = true }
            }
        }
    }

    /// The slot the paper comes out of.
    private static let slot: CGFloat = DS.Space.s2
    /// What the stamp at the paper's top right takes from the amount's line.
    private static let stampRoom: CGFloat = 96

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The coin and what the amount is, clear of the stamp; the amount
            // under them, the paper's width.
            HStack(alignment: .center, spacing: DS.Space.s2) {
                if let coin {
                    markView(coin, badge: true)
                        .rotation3DEffect(.degrees(dropped ? 720 : 0), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                        .offset(y: dropped ? 0 : -DS.Space.s8)
                        .opacity(dropped ? 1 : 0)
                        .accessibilityHidden(true)
                }
                Text(verbatim: lead?.label ?? sub ?? "")
                    .dsText(.fact15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
            }
            .padding(.trailing, stamp == nil ? 0 : Self.stampRoom)
            if let lead {
                Text(verbatim: lead.value)
                    .dsText(.price40)
                    .foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.top, DS.Space.s1)
            }
            if let door {
                end(door.end, label: door.label)
                    .padding(.top, MoveReceipt.gap)
            }
            // **THE LINES SIT CLOSE (user, 2026-12-05: "collapse the lines so
            // there is no space"):** nothing here is a door, so no line keeps
            // the 48pt a finger needs.
            let listed = lines.filter { !$0.leads }.map { MoveDeckFacts.Fact(name: $0.label, value: $0.value) } + facts
            if !listed.isEmpty {
                MoveDeckFacts(facts: listed, lines: true, lineHeight: MoveReceiptPaperMetrics.lineHeight)
                    .padding(.top, door == nil ? MoveReceipt.gap : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The other side, a line of the paper that opens what you know about
    /// its address: its name grey at the left, its face and name at the right.
    private func end(_ end: End, label: String) -> some View {
        Button {
            end.open?()
            DSHaptic.selection()
        } label: {
            MoveReceiptPaperLine(name: label, value: end.name) {
                markView(end.mark, badge: true)
            }
            .frame(minHeight: DSFeed.headHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Opens what you know about this address"))
    }

    @ViewBuilder
    private func markView(_ mark: Mark, badge: Bool = false) -> some View {
        let size = badge ? DS.Face.row : DS.Face.sheet
        switch mark {
        case .asset(let symbol):
            AssetMark(name: symbol, size: size)
        case .address(let address):
            WalletFace(address: address, size: size, circular: true)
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
