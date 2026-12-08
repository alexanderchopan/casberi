import SwiftUI

/// **ETH INTO PRIVATE TAC, USD OR BTC (2026-12-08), from Swap's own list.**
/// Its private place, Tacit, offers the three; a pick raises this page,
/// Move's deck as Earn's farm deposit: Buy and Pay with fixed, Amount in ETH
/// on Move's keys, then what the pool quotes, the relay's tip and the network
/// fee, what it gives up against the market, and Hold to swap (`TacitSwap`).
/// No new verb: it is Swap.
struct TacitSwapSheet: View {
    /// TAC, USD or BTC.
    let to: String
    var leave: (() -> Void)? = nil

    @Bindable private var swap = TacitSwap.shared
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    /// $ | ETH on the amount, as every Move amount (`MoveUnitFlip`).
    @State private var inDollars = false
    @State private var dollars = ""
    private var ethPrice: Double? { TacitAccount.shared.ethPrice }
    @State private var keys = true
    /// A tick where the quote gives up a lot, or no price could check it.
    @State private var ticked = false

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var quote: TacitEngineWire.SwapQuote? {
        swap.to == to && swap.eth == amount ? swap.quote : nil
    }
    private var cost: Int { Int((quote?.cost ?? 0).rounded()) }
    /// Tacit's farm page asks from 15% given up, or a price no one checked.
    private var asks: Bool { quote.map { $0.checked != true || cost >= 15 } ?? false }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Swap"), inTray: true, backDisabled: swap.busy, back: close, lines: {
            if !swap.busy { MoveReceiptSteps(steps: steps) }
        }, content: {
            Group {
                if keys, !swap.busy {
                    MoveDeckKeys {
                        MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: {
                                       dollars = $0
                                       amount = MoveDollars.units(fromUSD: $0, price: ethPrice, places: 6)
                                   }) : $amount,
                                   places: inDollars ? 2 : 6, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: keys)
        .task(id: amount) {
            ticked = false
            try? await Task.sleep(for: .milliseconds(500))
            guard !swap.busy, TacitFarmCheck.wei(amount) != nil else { return }
            await swap.quote(to: to, eth: amount)
        }
        .onAppear { swap.reset() }
    }

    private func close() {
        withAnimation(DS.Motion.standard) { if let leave { leave() } else { dismiss() } }
    }

    private var steps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "buy", word: String(localized: "Buy"), answered: true, value: String(localized: "\(to) · Private"),
                         mark: MoveRowMark(token: to), fixed: true) {},
            MoveDeckStep(id: "pay", word: String(localized: "Pay with"), answered: true, value: "ETH · Ethereum",
                         mark: MoveRowMark(token: "ETH"), fixed: true) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: keys, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) ETH"),
                         accessory: ethPrice == nil ? nil : AnyView(MoveUnitFlip(symbol: "ETH", dollars: inDollars, tokens: amount, price: ethPrice) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: ethPrice) }
                             }
                         }),
                         warn: quote?.over == true) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { keys.toggle() }
            },
        ]
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(title: String(localized: "This swap"), facts: facts)
            if asks, !swap.busy, swap.step != .done {
                Button {
                    DSHaptic.selection()
                    ticked.toggle()
                } label: {
                    HStack(spacing: DS.Space.s2) {
                        Text(quote?.checked == true ? String(localized: "I accept giving up \(cost)%")
                                                    : String(localized: "I accept a price no one checked"))
                            .dsText(.body17).foregroundStyle(ticked ? DS.pickInk : DS.textPrimary)
                        Spacer(minLength: DS.Space.s2)
                        if ticked { Image(systemName: "checkmark").dsGlyph(.body, weight: .semibold).foregroundStyle(DS.pickInk) }
                    }
                    .frame(minHeight: MoveDeck.rowHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityAddTraits(ticked ? [.isSelected] : [])
            }
            if case .failed(let why) = swap.step {
                Text(verbatim: why).dsText(.body17).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var facts: [MoveDeckFacts.Fact] {
        guard let q = quote else { return [] }
        var out: [MoveDeckFacts.Fact] = []
        if let got = Double(q.out) {
            out.append(.init(name: String(localized: "You get, about"),
                             value: "\(got.formatted(.number.precision(.significantDigits(1...4)))) \(to)", lead: .token(to)))
        }
        if let tip = TacitFarmCheck.amount(q.tip) {
            out.append(.init(name: String(localized: "Tacit's relay"), value: TacitFarmJoinSheet.eth(tip), lead: .none))
        }
        if let fee = TacitFarmCheck.amount(q.fee) {
            out.append(.init(name: String(localized: "Network fee, at most"), value: TacitFarmJoinSheet.eth(fee), lead: .symbol("dollarsign")))
        }
        out.append(.init(name: String(localized: "Against the market"),
                         value: q.checked != true ? String(localized: "Not checked")
                             : cost <= 0 ? String(localized: "Nothing given up") : String(localized: "\(cost)% given up"), lead: .none))
        out.append(.init(name: String(localized: "Private"), value: String(localized: "In your Tacit account"), lead: .none))
        return out
    }

    @ViewBuilder private var foot: some View {
        switch swap.step {
        case .opening:
            MoveFootWord(word: TacitAccount.shared.openingWord, ink: DS.textSecondary)
        case .proving:
            MoveFootWord(word: String(localized: "Tacit is proving the swap…"), ink: DS.textSecondary)
        case .signing:
            MoveFootWord(word: String(localized: "Signing…"), ink: DS.textSecondary)
        case .sending:
            MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
        case .done:
            MoveFootWord(word: String(localized: "Done")) { close() }
        case .away:
            MoveFootWord(word: String(localized: "Sent. It shows once Tacit sees it")) { close() }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) {
                swap.reset()
                Task { await swap.quote(to: to, eth: amount) }
            }
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the pool…"), ink: DS.textSecondary)
        case .ready:
            if amount.isEmpty || TacitFarmCheck.wei(amount) == nil {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            } else if quote?.over == true {
                MoveFootWord(word: String(localized: "More than your account holds"), ink: DS.attentionInk)
            } else {
                MoveHoldWord(word: String(localized: "Hold to swap"), enabled: quote != nil && (!asks || ticked) && coSigner != nil) {
                    guard let coSigner else { return }
                    Task { await swap.swap(coSigner: coSigner) }
                }
            }
        }
    }
}
