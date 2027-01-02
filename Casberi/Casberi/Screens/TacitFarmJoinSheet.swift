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
    /// The ETH your account holds on Ethereum, as Move's From list reads it:
    /// the amount's note and 25% · 50% · Max, as every Move amount's.
    var have: Double = 0

    @Bindable private var join = TacitFarmJoin.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(ShellChrome.self) private var chrome
    @State private var amount = ""
    /// $ | ETH on the amount, as every Move amount (`MoveUnitFlip`).
    @State private var inDollars = false
    @State private var dollars = ""
    private var ethPrice: Double? { TacitAccount.shared.ethPrice }
    @State private var keys = true
    /// A tick, where the quote gives up enough to ask.
    @State private var ticked = false

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var quote: TacitEngineWire.FarmJoinQuote? {
        join.lpAsset == lpAsset && join.eth == amount ? join.quote : nil
    }
    private var cost: Int { Int((quote?.cost ?? 0).rounded()) }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Deposit"), inTray: true, backDisabled: join.busy, paper: !keys && !amount.isEmpty,
                        stamp: join.step == .done ? String(localized: "Deposited") : nil, back: close,
                        header: header, lines: {
            // **THE LINES STAND WHILE IT GOES, AS EVERY PRIVATE SEND'S
            // (2026-12-12, user: "tacit should be the same as every other").**
            MoveReceiptSteps(steps: steps, disabled: join.busy)
        }, content: {
            Group {
                if keys, !join.busy {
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
            guard let q, q.over == true, !join.busy,
                  let fit = Self.maxLeavingFee(have: have, typed: amount, value: q.value, fee: q.fee) else { return }
            inDollars = false
            amount = fit
        }
        #if DEBUG || TESTS
        .task { if let f = PhoneTests.take(), let a = f.amount { amount = a; keys = false } }
        #endif
        #if DEBUG && targetEnvironment(simulator)
        // A run ticks what a person would: its amount is a few cents.
        .onChange(of: quote?.ack != nil) { _, now in if now, PhoneTests.runs { ticked = true } }
        #endif
        .task(id: amount) {
            ticked = false
            try? await Task.sleep(for: .milliseconds(500))
            guard !join.busy, TacitFarmCheck.wei(amount) != nil else { return }
            await join.quote(lpAsset: lpAsset, eth: amount)
        }
        .onAppear {
            join.reset()
            join.name = name
            // In Move's tray the proof goes behind it, the slip printing the
            // rest (user, 2026-12-08: "shouldn't this be a slip toast").
            join.onAway = chrome.moveTray ? { chrome.moveTray = false } : nil
        }
    }

    private func close() {
        withAnimation(DS.Motion.standard) { if let leave { leave() } else { dismiss() } }
    }

    private var steps: [MoveDeckStep] {
        [
            // Make private's two sides (TacitShieldSheet): the token
            // leaving is From, the farm To; Move's deck draws them as rows.
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: name,
                         mark: MoveRowMark(token: name)) { close() },
            MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true, value: "ETH · Ethereum",
                         mark: MoveRowMark(token: "ETH", network: MoveSentence.networkMark(chainId: 1)), fixed: true) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: keys, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) ETH"),
                         accessory: ethPrice == nil ? nil : AnyView(MoveUnitFlip(symbol: "ETH", dollars: inDollars, tokens: amount, price: ethPrice) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: ethPrice) }
                             }
                         }),
                         fieldNote: MoveFieldNote.against(typed: amount, have: TacitShieldSheet.maxText(have), symbol: "ETH"),
                         warn: quote?.over == true, slip: .tokens(amount, "ETH", price: ethPrice)) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { keys.toggle() }
            },
        ]
    }

    /// The quote's facts; the price check's ask under them.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(facts: facts)
            if quote?.ack != nil, !join.busy, join.step != .done {
                ackRow
            }
            if case .failed(let why) = join.step {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The most a fee may take, in dollars where ETH has a price.
    static func upTo(eth fee: Decimal) -> String {
        TacitAccount.shared.feeCost(eth: NSDecimalNumber(decimal: fee).doubleValue).map { $0.usd < 0.01 ? $0.amount : String(localized: "Up to \(PrivateCost.figure($0.usd))") }
            ?? String(localized: "Up to \(Self.eth(fee))")
    }

    /// The pool's price beside the market's, `cost` percent under it.
    static func price(_ cost: Int) -> String {
        cost <= 0 ? String(localized: "At the market") : String(localized: "\(cost)% under market")
    }

    private var facts: [MoveDeckFacts.Fact] {
        guard let q = quote, q.plan else { return [] }
        var out: [MoveDeckFacts.Fact] = []
        if let eth = TacitFarmCheck.amount(q.value) {
            out.append(.init(name: String(localized: "Into the pool"), value: Self.eth(eth), lead: .token("ETH")))
        }
        if let fee = TacitFarmCheck.amount(q.fee) {
            out.append(.init(name: String(localized: "Network fee"), value: Self.upTo(eth: fee), lead: .symbol("dollarsign")))
        }
        if q.checked == true {
            out.append(.init(name: String(localized: "Price"), value: Self.price(cost), lead: .none))
        } else {
            out.append(.init(name: String(localized: "Price"), value: String(localized: "Not checked"), lead: .none))
        }
        out.append(.init(name: String(localized: "Your share"), value: String(localized: "Private in Tacit"), lead: .symbol("lock.fill")))
        out.append(.init(name: String(localized: "Withdraw"), value: String(localized: "Any time"), lead: .none))
        return out
    }

    /// Tacit's ask, as every Move page asks it: one tick, "I accept giving
    /// up N%" (2026-12-08 walk, user: "is that how it is on other screens?";
    /// the typed figure Tacit's site asks from 30% was this sheet's alone).
    private var ackRow: some View {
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

    private var acked: Bool {
        switch quote?.ack {
        case nil: true
        default: ticked
        }
    }

    @ViewBuilder private var foot: some View {
        switch join.step {
        case .opening:
            MoveFootWord(word: TacitAccount.shared.openingWord, ink: DS.textSecondary)
        case .proving:
            MoveFootWord(word: String(localized: "Tacit is checking your share…"), ink: DS.textSecondary)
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
        case .failed where join.unbonded:
            // The ETH is in Tacit already: never a second deposit from here.
            MoveFootWord(word: String(localized: "Done")) { close() }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) {
                join.reset()
                Task { await join.quote(lpAsset: lpAsset, eth: amount) }
            }
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the pool…"), ink: DS.textSecondary)
        case .ready:
            if DemoMode.isActive, !TacitWalk.on {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if amount.isEmpty || TacitFarmCheck.wei(amount) == nil {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            } else if quote?.over == true {
                MoveFootWord(word: String(localized: "More than your account holds"), ink: DS.attentionInk)
            } else if let q = quote, !q.plan {
                MoveFootWord(word: String(localized: "Too little for a share"), ink: DS.attentionInk)
            } else {
                MoveHoldWord(word: String(localized: "Hold to deposit"), enabled: quote != nil && acked && coSigner != nil && !TacitWalk.on) {
                    guard let coSigner else { return }
                    Task { await join.join(coSigner: coSigner) }
                }
            }
        }
    }

    /// **MAX LEAVES THE FEE, AS MOVE'S DOES (`maxLeavesFee`).**
    /// Max typed all the ETH there is; once Tacit's quote says that is over
    /// (it takes `value`, the relay's tip included, and the network fee on
    /// top), Max becomes all of it but what the quote adds and the fee, and
    /// a tenth more of the fee for a price that moves. Nil when Max was not
    /// what was typed, the quote is not over, or nothing would be left.
    static func maxLeavingFee(have: Double, typed: String, value: String?, fee: String?) -> String? {
        let all = TacitShieldSheet.maxText(have)
        guard typed == all, let held = Decimal(string: all), let sent = Decimal(string: typed),
              let fee = TacitFarmCheck.amount(fee) else { return nil }
        let takes = TacitFarmCheck.amount(value) ?? sent
        let keep = max(takes - sent, 0) + fee + fee / 10
        var left = held - keep
        guard left > 0 else { return nil }
        var down = Decimal()
        NSDecimalRound(&down, &left, 8, .down)
        return NSDecimalNumber(decimal: down).stringValue
    }

    static func eth(_ value: Decimal) -> String {
        "\(NSDecimalNumber(decimal: value).doubleValue.formatted(.number.precision(.significantDigits(1...4)))) ETH"
    }
}
