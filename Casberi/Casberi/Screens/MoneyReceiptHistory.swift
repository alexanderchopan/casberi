import SwiftUI

// The receipt's list under its tiles: the sheet's list, never
// its head, so its section names take the rooms' pink as every list does.

/// THE HISTORY AS ROWS (user, of the bars: "this is dumb"): the
/// last three with this party, each opening its own sheet. The door to all
/// of them is `MoneyYearTotals`', on the address card.
struct MoneyHistoryRows: View {
    let title: String
    let rows: [KeyedThing]
    /// The header's trailing figure (a card spend: this month's total).
    var trailing: String? = nil
    /// A row's amount, trailing: a card spend's visits read as
    /// their day and what they cost, never the shop's name again.
    var amount: ((Thing) -> String?)? = nil
    /// The door to every one of them: a More row under the last.
    var onAll: (() -> Void)? = nil
    var onOpen: (Thing) -> Void

    var body: some View {
        // NOTHING BEFORE THIS ONE DRAWS NOTHING (the user of the
        // Safe sheet's "At Everyday — Nothing before this one."): a card that
        // only says it is empty is a section with nothing to show.
        if !rows.isEmpty {
            card
        }
    }

    /// A list row's height: the name over its day, 60pt, as the
    /// feed's rows stand.
    static let rowHeight: CGFloat = DS.Hit.min + DS.Space.s4

    private var card: some View {
        // A list's name on the Feed's card, its figure trailing.
        SheetCard(name: title, trailing: trailing) {
            ForEach(rows) { row in
                if let thing = row.live {
                    Button { onOpen(thing) } label: {
                        HStack(spacing: DS.Space.s3) {
                            if let amount {
                                Text(verbatim: FeedScreen.dayWord(thing.capturedAt))
                                    .dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                                Spacer(minLength: DS.Space.s2)
                                Text(verbatim: amount(thing) ?? "")
                                    .dsText(.body20).monospacedDigit().foregroundStyle(DS.textPrimary)
                            } else if let trade = SwapStage(thing) {
                                swapRow(trade, at: thing.capturedAt)
                            } else if let moved = MovedStage(thing) {
                                // What moved, then who to who under it.
                                VStack(alignment: .leading, spacing: 1) {
                                    ledgerLine(String(localized: "Moved"), day: thing.capturedAt, figure: moved.shown)
                                    Text(verbatim: moved.pair)
                                        .dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
                                }
                            } else if let figure = Self.figure(thing) {
                                // **A TRANSFER IS ONE LINE:** what
                                // happened, its day in grey, the amount with
                                // its unit. Under "With Sam" it never says Sam
                                // or the amount twice.
                                ledgerLine(thing.transferDirection == "received" ? String(localized: "Received") : String(localized: "Sent"),
                                           day: thing.capturedAt,
                                           figure: [figure.number.trimmingCharacters(in: CharacterSet(charactersIn: "+−")), figure.unit ?? ""]
                                               .filter { !$0.isEmpty }.joined(separator: " "))
                            } else {
                                // THE NAME OVER ITS DAY: two short
                                // lines, nothing cut.
                                VStack(alignment: .leading, spacing: 1) {
                                    // The thing alone (the one title seam): under "More from
                                    // Boards of Canada" a row never says the artist again.
                                    Text(verbatim: TitleSeam.split(thing.title).name)
                                        .dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    // The one day word.
                                    Text(verbatim: FeedScreen.dayWord(thing.capturedAt))
                                        .dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
                                }
                                Spacer(minLength: DS.Space.s2)
                            }
                        }
                        .frame(minHeight: Self.oneLine(thing, dated: amount != nil) ? DS.Hit.min : Self.rowHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                }
            }
            if let onAll {
                DSMoreRow(title: Text("Every transfer"), action: onAll)
            }
        }
        // At the sheet's inset: the card pads its own words.
        .padding(.horizontal, DSRoomChassis.inset)
    }

    /// A transfer's signed figure and its unit, off the bridge's own stamped
    /// amount; nil where the row stamped none.
    static func figure(_ thing: Thing) -> (number: String, unit: String?)? {
        guard let amount = WalletValue.transferAmount(thing), !amount.isEmpty else { return nil }
        let parts = MoneyReceipt.split(amount)
        let bare = parts.number.trimmingCharacters(in: CharacterSet(charactersIn: "+-−"))
        guard !bare.isEmpty else { return nil }
        let sign = thing.transferDirection == "received" ? "+" : "−"
        return (sign + bare, parts.unit)
    }

    /// Whether a row draws on one line: a dated charge, a trade, a transfer.
    static func oneLine(_ thing: Thing, dated: Bool) -> Bool {
        dated || SwapStage(thing) != nil || figure(thing) != nil
    }

    /// One line of the receipt's ledger: the words, the day in grey beside
    /// them, the figure at the edge, as a Holdings row reads.
    @ViewBuilder
    private func ledgerLine(_ words: String, day: Date, figure: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            Text(verbatim: words)
                .dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                .layoutPriority(1)
            Text(verbatim: FeedScreen.dayWord(day))
                .dsText(.label15).foregroundStyle(DS.textSecondary).lineLimit(1)
            Spacer(minLength: DS.Space.s2)
            Text(verbatim: figure)
                .dsText(.price20).monospacedDigit().foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    /// A trade as a trade (one line now): "MUSEGOD for
    /// MAG7", its day, what came in with its unit.
    @ViewBuilder
    private func swapRow(_ trade: SwapStage, at day: Date) -> some View {
        let out = MoneyReceipt.split(trade.outAmount), into = MoneyReceipt.split(trade.inAmount)
        let outName = out.unit ?? trade.outAmount, inName = into.unit ?? trade.inAmount
        ledgerLine(String(localized: "\(outName) for \(inName)"), day: day,
                   figure: [into.number.isEmpty ? trade.inAmount : into.number, into.unit ?? ""]
                       .filter { !$0.isEmpty }.joined(separator: " "))
    }
}
