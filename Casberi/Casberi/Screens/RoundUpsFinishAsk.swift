import SwiftUI
import SwiftData

/// **ROUND-UPS' FIRST MOVE, TO FINISH (2026-12-15).** What was set aside is
/// on Ethereum, in the account's own address; the tap asks Face ID once and
/// registers the account with its first private deposit
/// (`RoundUpsFirstMove.finish`). In Needs you and on the Round-ups page.
struct RoundUpsFinishAsk: View {
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.modelContext) private var context

    private var move: RoundUpsFirstMove { .shared }

    var body: some View {
        if move.ready, let crossing = move.crossing {
            let amount = BalancePrivacy.shared.value(RoundUpsPot.figure(crossing.output))
            Section {
                DSPushRow(title: Text("Finish moving Round-ups"),
                          subtitle: move.finishing ? Text("Moving to Privacy Pools…")
                              : Text("\(amount) on Ethereum · ") + Text("Make private").foregroundStyle(DS.pickInk),
                          subtitleTone: DS.textSecondary, busy: move.finishing, opens: false) {
                    finish()
                } leading: {
                    ZStack {
                        Color.clear.frame(width: DS.Face.row, height: DS.Face.row)
                        Image(systemName: WalletSection.roundUps.glyph)
                            .dsGlyph(.body, weight: .semibold)
                            .foregroundStyle(DS.attention)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityHint(Text("Asks for Face ID"))
                .walletListRow()
            }
        }
    }

    private func finish() {
        guard !move.finishing else { return }
        guard !DemoMode.isActive, !YourAccountDemo.isOn else { return chrome.flash(YourAccountDemo.actsLater) }
        DSHaptic.selection()
        Task {
            do {
                try await move.finish(context: context)
                chrome.flash(move.crossing == nil ? String(localized: "Round-ups is in Privacy Pools")
                             : String(localized: "Sent, not yet seen"), tone: move.crossing == nil ? .success : .neutral)
                chrome.refreshRooms()
            } catch {
                NSLog("roundUpsFirst| finish failed | %@", String(describing: error))
                chrome.flash(RoundUpsPot.why(error), tone: .failure, seconds: 4)
            }
        }
    }
}
