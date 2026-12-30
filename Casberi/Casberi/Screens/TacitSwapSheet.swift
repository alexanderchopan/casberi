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
    /// Swap · Sweep in the title's place, as Swap's own page draws it.
    var header: AnyView? = nil
    /// The ETH your account holds on Ethereum, as Move's From list reads it:
    /// the amount's note and 25% · 50% · Max, as every Move amount's.
    var have: Double = 0

    @Bindable private var swap = TacitSwap.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(ShellChrome.self) private var chrome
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
        MoveReceiptDeck(title: String(localized: "Swap"), inTray: true, backDisabled: swap.busy, paper: !keys && !amount.isEmpty,
                        stamp: swap.step == .done ? String(localized: "Swapped") : nil, back: close,
                        header: header, lines: {
            // **THE LINES STAND WHILE IT GOES, AS EVERY PRIVATE SEND'S
            // (2026-12-12, user: "tacit should be the same as every other").**
            MoveReceiptSteps(steps: steps, disabled: swap.busy)
        }, content: {
            Group {
                if keys, !swap.busy {
                    MoveDeckKeys {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = TacitShieldSheet.maxText(have * Double(p) / 100)
                            return .share(p, on: have > 0 && amount == text) {
                                inDollars = false; amount = text
                                withAnimation(DS.Motion.standard) { keys = false }
                            }
                        }, disabled: have <= 0)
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
        .onChange(of: quote) { _, q in
            // Max leaves the relay's tip and the fee.
            guard let q, q.over == true, !swap.busy,
                  let fit = TacitFarmJoinSheet.maxLeavingFee(have: have, typed: amount, value: q.value, fee: q.fee) else { return }
            inDollars = false
            amount = fit
        }
        #if DEBUG || TESTS
        .task { if let f = PhoneTests.take(), let a = f.amount { amount = a; keys = false } }
        #endif
        .task(id: amount) {
            ticked = false
            try? await Task.sleep(for: .milliseconds(500))
            guard !swap.busy, TacitFarmCheck.wei(amount) != nil else { return }
            await swap.quote(to: to, eth: amount)
        }
        .onAppear {
            swap.reset()
            // In Move's tray the proof goes behind it, the slip printing the
            // rest (user, 2026-12-08: "shouldn't this be a slip toast").
            swap.onAway = chrome.moveTray ? { chrome.moveTray = false } : nil
        }
    }

    private func close() {
        withAnimation(DS.Motion.standard) { if let leave { leave() } else { dismiss() } }
    }

    private var steps: [MoveDeckStep] {
        [
            // A swap's two sides are From and To, as Railgun's private
            // swap and public Swap draw them (2026-12-08 walk:
            // "none of that design looks like how the rest of Move is").
            MoveDeckStep(id: "token", word: String(localized: "From"), answered: true, value: "ETH · Ethereum",
                         mark: MoveRowMark(token: "ETH", network: MoveSentence.networkMark(chainId: 1))) { close() },
            MoveDeckStep(id: "buy", word: String(localized: "To"), answered: true, value: "\(to) · Tacit",
                         mark: MoveRowMark(token: to)) { close() },
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: keys, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) ETH"),
                         accessory: ethPrice == nil ? nil : AnyView(MoveUnitFlip(symbol: "ETH", dollars: inDollars, tokens: amount, price: ethPrice) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: ethPrice) }
                             }
                         }),
                         fieldNote: MoveFieldNote.against(typed: amount, have: TacitShieldSheet.maxText(have), symbol: "ETH"),
                         warn: quote?.over == true, slip: .swap(gets: gets, buys: to, paying: amount, "ETH", price: ethPrice)) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { keys.toggle() }
            },
        ]
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(facts: facts)
            if asks, !swap.busy, swap.step != .done {
                Button {
                    DSHaptic.selection()
                    ticked.toggle()
                } label: {
                    HStack(spacing: DS.Space.s2) {
                        Text(quote?.checked == true ? String(localized: "I accept giving up \(cost)%")
                                                    : String(localized: "I accept a price no one checked"))
                            .dsText(.body20).foregroundStyle(ticked ? DS.moveInk : DS.textPrimary)
                        Spacer(minLength: DS.Space.s2)
                        if ticked { Image(systemName: "checkmark").dsGlyph(.body, weight: .semibold).foregroundStyle(DS.moveInk) }
                    }
                    .frame(minHeight: MoveDeck.rowHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityAddTraits(ticked ? [.isSelected] : [])
            }
            if case .failed(let why) = swap.step {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What comes back, as quoted: the slip's own figure.
    private var gets: String? {
        quote.flatMap { Double($0.out) }.map { "≈ \($0.formatted(.number.precision(.significantDigits(1...4)))) \(to)" }
    }

    private var facts: [MoveDeckFacts.Fact] {
        guard let q = quote else { return [] }
        var out: [MoveDeckFacts.Fact] = []
        if let tip = TacitFarmCheck.amount(q.tip) {
            out.append(.init(name: String(localized: "Tacit's relay"), value: TacitAccount.shared.feeCost(eth: NSDecimalNumber(decimal: tip).doubleValue)?.amount ?? TacitFarmJoinSheet.eth(tip), lead: .none))
        }
        if let fee = TacitFarmCheck.amount(q.fee) {
            out.append(.init(name: String(localized: "Network fee"), value: TacitFarmJoinSheet.upTo(eth: fee), lead: .symbol("dollarsign")))
        }
        out.append(.init(name: String(localized: "Price"),
                         value: q.checked != true ? String(localized: "Not checked") : TacitFarmJoinSheet.price(cost), lead: .none))
        out.append(.init(name: String(localized: "Stays"), value: String(localized: "Private in Tacit"), lead: .symbol("lock.fill")))
        return out
    }

    @ViewBuilder private var foot: some View {
        switch swap.step {
        case .opening:
            MoveFootWord(word: TacitAccount.shared.openingWord, ink: DS.textSecondary)
        case .proving:
            MoveFootWord(word: String(localized: "Tacit is preparing the swap…"), ink: DS.textSecondary)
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
                MoveHoldWord(word: String(localized: "Hold to swap"), enabled: quote != nil && (!asks || ticked) && coSigner != nil && !TacitWalk.on) {
                    guard let coSigner else { return }
                    Task { await swap.swap(coSigner: coSigner) }
                }
            }
        }
    }
}
