import SwiftUI

/// **AN ACTIVITY SHEET IS MOVE'S RECEIPT (prd §2022, user, 2026-11-29: "can
/// we make our activity sheets when you open one of the rows look like our
/// receipt pages … like the page right before you hit send, where it lists
/// all the categories and fees"; of the answers, "Plain words").** What
/// happened, at the deck's title size; one line per part in Move's label
/// column (From, To, Amount; Paid and Got for a swap), the answer as plain
/// words with its mark, never a chip, since nothing on a finished move
/// changes; then the facts at the page's edge, as Move's Ready lists the
/// fee and when it arrives. A line that has somewhere to go (the other side's
/// address card) presses as a row does.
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
        var open: (() -> Void)? = nil
        var id: String { label }
    }

    let title: String
    let lines: [Line]
    let facts: [MoveDeckFacts.Fact]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .dsText(.heading34)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: MoveReceipt.gap) {
                    ForEach(lines) { line in
                        MoveReceiptLine(label: line.label) { answer(line) }
                    }
                }
                .padding(.top, MoveReceipt.gap)
            }
            if !facts.isEmpty {
                MoveDeckFacts(facts: facts)
                    .padding(.top, MoveReceipt.gap)
            }
        }
        .padding(.horizontal, DSRoomChassis.leadInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func answer(_ line: Line) -> some View {
        if let open = line.open {
            Button {
                open()
                DSHaptic.selection()
            } label: {
                words(line).contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .accessibilityHint(Text("Opens what you know about this address"))
        } else {
            words(line)
        }
    }

    private func words(_ line: Line) -> some View {
        HStack(alignment: .center, spacing: DS.Space.s2) {
            if let mark = line.mark { markView(mark) }
            Text(verbatim: line.value)
                .dsText(.body17)
                .foregroundStyle(DS.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    @ViewBuilder
    private func markView(_ mark: Mark) -> some View {
        switch mark {
        case .asset(let symbol):
            AssetMark(name: symbol, size: DS.Face.row)
        case .address(let address):
            WalletFace(address: address, size: DS.Face.row, circular: true)
        case .app(let name):
            BridgeIcon(name: name, size: DS.Face.row)
        case .aztec:
            Image(systemName: "diamond")
                .dsGlyph(.caption, weight: .semibold)
                .foregroundStyle(DS.aztecInk)
                .frame(width: DS.Face.row, height: DS.Face.row)
                .accessibilityHidden(true)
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

    /// A place's line: Aztec wears its diamond, any other app its icon.
    static func placeLine(_ label: String, _ place: String) -> Line {
        Line(label: label, value: place, mark: place == "Aztec" ? .aztec : .app(place))
    }

    /// When it happened, the day as the feed says it and the clock.
    static func when(_ date: Date) -> MoveDeckFacts.Fact {
        MoveDeckFacts.Fact(name: String(localized: "When"),
                           value: "\(FeedScreen.dayWord(date)) \(date.formatted(date: .omitted, time: .shortened))")
    }

    /// What it was worth or cost, in dollars, as Move's Ready says a fee:
    /// under a cent says so.
    static func dollars(_ usd: Double) -> String {
        usd < 0.01 ? String(localized: "Under a cent") : MoveSentence.money(usd)
    }
}
