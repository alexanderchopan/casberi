import SwiftUI

/// **ETH INTO A TACIT FARM (2026-12-08), from Earn · Deposit.** The farm's
/// row opened Tacit's site; it opens this instead, Move's deck as Make
/// private's: Farm and Token fixed, Amount in ETH on Move's keys, then what
/// the quote says, what it gives up against the market and what that asks
/// of you (Tacit's own thresholds, `TacitFarmJoin`), and Hold to deposit.
/// No new verb: it is Earn's Deposit.
struct TacitFarmJoinSheet: View {
    let lpAsset: String
    /// "TAC · ETH", as the farm's row says it.
    let name: String
    /// Earn · Deposit · Withdraw in the title's place, as Make private's.
    var header: AnyView? = nil
    var leave: (() -> Void)? = nil

    @Bindable private var join = TacitFarmJoin.shared
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    /// $ | ETH on the amount, as every Move amount (`MoveUnitFlip`).
    @State private var inDollars = false
    @State private var dollars = ""
    private var ethPrice: Double? { TacitAccount.shared.ethPrice }
    @State private var keys = true
    /// A tick, or the percent typed, where the quote gives up enough to ask.
    @State private var ticked = false
    @State private var typed = ""

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var quote: TacitEngineWire.FarmJoinQuote? {
        join.lpAsset == lpAsset && join.eth == amount ? join.quote : nil
    }
    private var cost: Int { Int((quote?.cost ?? 0).rounded()) }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Deposit"), inTray: true, backDisabled: join.busy, back: close,
                        header: header, lines: {
            if !join.busy { MoveReceiptSteps(steps: steps) }
        }, content: {
            Group {
                if keys, !join.busy {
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
            ticked = false; typed = ""
            try? await Task.sleep(for: .milliseconds(500))
            guard !join.busy, TacitFarmCheck.wei(amount) != nil else { return }
            await join.quote(lpAsset: lpAsset, eth: amount)
        }
        .onAppear { join.reset() }
    }

    private func close() {
        withAnimation(DS.Motion.standard) { if let leave { leave() } else { dismiss() } }
    }

    private var steps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "farm", word: String(localized: "Farm"), answered: true, value: name,
                         mark: MoveRowMark(token: "TAC"), fixed: true) {},
            MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true, value: "ETH · Ethereum",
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

    /// The quote's facts; the price check's ask under them.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(title: String(localized: "This deposit"), facts: facts)
            if let ask = quote?.ack, !join.busy, join.step != .done {
                ackRow(ask)
            }
            if case .failed(let why) = join.step {
                Text(verbatim: why).dsText(.body17).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var facts: [MoveDeckFacts.Fact] {
        guard let q = quote, q.plan else { return [] }
        var out: [MoveDeckFacts.Fact] = []
        if let eth = TacitFarmCheck.amount(q.value) {
            out.append(.init(name: String(localized: "Into the pool"), value: Self.eth(eth), lead: .token("ETH")))
        }
        if let fee = TacitFarmCheck.amount(q.fee) {
            out.append(.init(name: String(localized: "Network fee, at most"), value: Self.eth(fee), lead: .symbol("dollarsign")))
        }
        if q.checked == true {
            out.append(.init(name: String(localized: "Against the market"),
                             value: cost <= 0 ? String(localized: "Nothing given up") : String(localized: "\(cost)% given up"), lead: .none))
        } else {
            out.append(.init(name: String(localized: "Against the market"), value: String(localized: "Not checked"), lead: .none))
        }
        out.append(.init(name: String(localized: "Private"), value: String(localized: "Your share, in Tacit's pool"), lead: .none))
        out.append(.init(name: String(localized: "Take back"), value: String(localized: "Withdraw, any time"), lead: .none))
        return out
    }

    /// Tacit's ask, as its farm page words it: a tick from 15% given up (or
    /// any price it could not check), the figure typed from 30%.
    @ViewBuilder private func ackRow(_ ask: String) -> some View {
        if ask == "type" {
            HStack(spacing: DS.Space.s2) {
                Text("Type \(cost) to give up \(cost)%").dsText(.body17).foregroundStyle(DS.textPrimary)
                Spacer(minLength: DS.Space.s2)
                TextField(String(cost), text: $typed)
                    .keyboardType(.numberPad)
                    .dsText(.body17).monospacedDigit()
                    .multilineTextAlignment(.trailing)
                    .tint(DS.pickInk)
                    .frame(maxWidth: 64)
            }
            .frame(minHeight: MoveDeck.rowHeight)
        } else {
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
    }

    private var acked: Bool {
        switch quote?.ack {
        case nil: true
        case "type": typed.trimmingCharacters(in: .whitespaces) == String(cost)
        default: ticked
        }
    }

    @ViewBuilder private var foot: some View {
        switch join.step {
        case .opening:
            MoveFootWord(word: TacitAccount.shared.openingWord, ink: DS.textSecondary)
        case .proving:
            MoveFootWord(word: String(localized: "Tacit is proving your share…"), ink: DS.textSecondary)
        case .signing:
            MoveFootWord(word: String(localized: "Signing…"), ink: DS.textSecondary)
        case .sending:
            MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
        case .bonding:
            MoveFootWord(word: String(localized: "Tacit is adding it to the farm…"), ink: DS.textSecondary)
        case .done:
            MoveFootWord(word: String(localized: "Done")) { close() }
        case .away:
            MoveFootWord(word: String(localized: "Sent. It shows once Tacit sees it")) { close() }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) {
                join.reset()
                Task { await join.quote(lpAsset: lpAsset, eth: amount) }
            }
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the pool…"), ink: DS.textSecondary)
        case .ready:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if amount.isEmpty || TacitFarmCheck.wei(amount) == nil {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            } else if quote?.over == true {
                MoveFootWord(word: String(localized: "More than your account holds"), ink: DS.attentionInk)
            } else if let q = quote, !q.plan {
                MoveFootWord(word: String(localized: "Too little for a share"), ink: DS.attentionInk)
            } else {
                MoveHoldWord(word: String(localized: "Hold to deposit"), enabled: quote != nil && acked && coSigner != nil) {
                    guard let coSigner else { return }
                    Task { await join.join(coSigner: coSigner) }
                }
            }
        }
    }

    static func eth(_ value: Decimal) -> String {
        "\(NSDecimalNumber(decimal: value).doubleValue.formatted(.number.precision(.significantDigits(1...4)))) ETH"
    }
}
