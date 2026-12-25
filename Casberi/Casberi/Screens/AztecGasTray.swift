import SwiftUI

/// **GAS ON AZTEC, AND ADD GAS.** Gas came only two ways: riding
/// along with a move in, or from an "Add gas" that Send showed after a send
/// had already failed for want of it. Someone who opened an app first had no
/// way to get any. Holdings' gas row opens this: what the account holds, how
/// it stands, and the one top-up.
struct AztecGasTray: View {
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    @State private var failed: String?
    /// AZTEC's dollar price, read as the tray opens; unread, the cost is AZTEC alone.
    @State private var price: Double?

    var body: some View {
        let store = AztecAccountStore.shared
        let juice = store.shown.holdings.first { $0.kind == .feeJuice }
        // Holdings' own figure: what Aztec has carried for the next send to
        // mint counts; the tray said 0 beside a row saying 30.
        let held = (juice?.gasUnits ?? 0) + (DemoMode.isActive ? 0 : AztecGas.carried(store.snapshot.gas ?? []))
        // The Holdings row's own standing (`gasStanding`): gas held is never
        // "None" (walked 2026-11-21: 2.5 drawn beside an amber "None").
        let state = adding ? AztecGas.Standing.arriving
            : FeedScreen.gasStanding(NSDecimalNumber(decimal: held).stringValue)
        DSTray(title: String(localized: "Gas on Aztec"), height: 360) {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    Text(verbatim: FeedScreen.gasFigure(held))
                        .dsText(.price40).monospacedDigit().foregroundStyle(DS.textPrimary)
                    Text(verbatim: "AZTEC").dsText(.body20).foregroundStyle(DS.textSecondary)
                    Spacer(minLength: DS.Space.s2)
                    if let word = Self.word(state) {
                        Text(verbatim: word.words).dsText(.body20)
                            .foregroundStyle(word.attention ? DS.attentionInk : DS.textSecondary)
                    }
                }
                Text(verbatim: price.map { String(localized: "30 AZTEC, about \((30 * $0).formatted(.currency(code: "USD").precision(.fractionLength(2)))), plus Ethereum gas") }
                     ?? String(localized: "30 AZTEC, plus Ethereum gas"))
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                // The tray ends on the thread's pill, at the thumb. While gas
                // is on its way the word above says so and the pill stands
                // down, so nothing inert is left to press.
                if state != .arriving {
                    DSAskButton(word: String(localized: "Add private gas")) { add() }
                        .disabled(DemoMode.isActive)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .transition(.opacity)
                }
                if let failed {
                    Text(verbatim: failed).dsText(.subhead15).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .task {
            price = DemoMode.isActive ? 0.0124
                : await DefiLlamaPrices.prices(for: [("eth-mainnet", AztecGas.token)]).values.first?.price
        }
    }

    /// The state in one word; none when there is enough.
    static func word(_ state: AztecGas.Standing) -> (words: String, attention: Bool)? {
        switch state {
        case .arriving: (String(localized: "On its way"), false)
        case .none: (String(localized: "None"), true)
        case .low: (String(localized: "Low"), true)
        case .enough: nil
        }
    }

    private func add() {
        adding = true
        failed = nil
        Task {
            do {
                _ = try await AztecGas.topUp { _ in }
                DSHaptic.success()
                dismiss()
            } catch {
                failed = AztecEngine.words(error)
            }
            adding = false
        }
    }
}
