import SwiftUI

/// ADD ETH TO STARFISH, AS A SEND (2026-12-16; user: "Add Deposit too").
///
/// Tacit's Make private page, for Starfish: To Starfish, Token ETH, Amount on
/// Move's keys, then the receipt (You get, Fee, Arrives). Review asks your
/// co-signer for Starfish's signature and reads Tacit's fee; Hold to send
/// proves the deposit, hands it to Starfish's leader, and your account sends
/// its one transaction after Face ID. Only ETH: TAC and DAI need a permit
/// your account cannot sign.
struct StarfishDepositSheet: View {
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    @State private var amount = ""
    /// $ | ETH, as every amount on Move's keys (`MoveDollars`).
    @State private var inDollars = false
    @State private var dollars = ""
    private var price: Double? { TacitAccount.shared.ethPrice }
    @State private var open: Open? = .amount
    private enum Open { case amount }

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    /// Your account's ETH on Ethereum, read when the page opens.
    @State private var held: Double?
    /// Max leaves a little ETH for the send's own gas.
    private var most: Double { max(0, (held ?? 0) - 0.0005) }
    private var eth: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Send"), inTray: true, backDisabled: starfish.depositBusy,
                        paper: open == nil, back: {
            withAnimation(DS.Motion.standard) {
                if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
            }
        }, lines: {
            MoveReceiptSteps(steps: deckSteps, disabled: starfish.depositBusy)
        }, content: {
            Group {
                if open == .amount, !starfish.depositBusy {
                    MoveDeckKeys {
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = TacitShieldSheet.maxText(most * Double(p) / 100)
                            return .share(p, on: most > 0 && amount == text) { inDollars = false; amount = text; withAnimation(DS.Motion.standard) { open = nil } }
                        }, disabled: most <= 0)
                        MoveKeypad(text: inDollars ? Binding(get: { dollars }, set: {
                                       dollars = $0
                                       amount = MoveDollars.units(fromUSD: $0, price: price, places: 8)
                                   }) : $amount,
                                   places: inDollars ? 2 : 8, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        // Opens whole, as every private send: its deck clips in the short sheet.
        .onAppear { chrome.moveTall = true }
        // A new amount drops the quote: it is asked again on Review.
        .onChange(of: amount) { starfish.dropQuotes() }
        #if DEBUG
        .task {
            // `-starfishAmount 0.05`: filled and quoted on the demo, for a reel.
            guard DemoMode.isActive, let v = UserDefaults.standard.string(forKey: "starfishAmount"), let n = Double(v) else { return }
            amount = v
            open = nil
            try? await Task.sleep(for: .milliseconds(400))
            starfish.sampleQuote(takeOut: nil, amount: n)
        }
        #endif
        .onDisappear { starfish.endDeposit() }
        .task {
            guard let me = YourAccountKey.address else { return }
            let eth = await YourAccountTokens.held(me, on: YourAccountOp.ethereum).first { $0.token.contract == nil && $0.token.symbol == "ETH" }
            held = eth.flatMap { Double($0.units) }.map { $0 / 1e18 } ?? 0
        }
    }

    private var deckSteps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: "Starfish", glyph: "lock.fill") {
                if let leave { leave() }
            },
            MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true,
                         value: "ETH · Ethereum", mark: MoveRowMark(token: "ETH"), fixed: true) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) ETH"),
                         accessory: price == nil ? nil : AnyView(MoveUnitFlip(symbol: "ETH", dollars: inDollars, tokens: amount, price: price) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: price) }
                             }
                         }),
                         fieldNote: MoveFieldNote.against(typed: amount, have: held.map { TacitShieldSheet.maxText($0) }, symbol: "ETH")) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { open = open == .amount ? nil : .amount }
            },
        ]
    }

    /// What lands, Tacit's fee and when, once quoted; nothing drawn unread.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(title: String(localized: "This send"), facts: quotedFacts + [
                MoveDeckFacts.Fact(name: String(localized: "Arrives"), value: String(localized: "In about 5 minutes"), lead: .symbol("clock.fill")),
            ])
            if case .failed(let why) = starfish.deposit {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var quotedFacts: [MoveDeckFacts.Fact] {
        guard case .quoted(let arrives, let fee) = starfish.deposit else { return [] }
        return [
            MoveDeckFacts.Fact(name: String(localized: "You get"), value: Self.ethText(arrives), lead: .token("ETH")),
            MoveDeckFacts.Fact(name: String(localized: "Fee"), value: Self.ethText(fee), lead: .symbol("dollarsign")),
        ]
    }

    static func ethText(_ v: Double) -> String {
        "\(v.formatted(.number.precision(.significantDigits(1...4)))) ETH"
    }

    // MARK: - The foot

    @ViewBuilder private var foot: some View {
        switch starfish.deposit {
        case .idle:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if let eth, eth > 0, let coSigner {
                MoveFootWord(word: String(localized: "Review")) {
                    withAnimation(DS.Motion.standard) { open = nil }
                    Task { await starfish.quoteDeposit(eth: eth, coSigner: coSigner) }
                }
            } else {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            }
        case .signing:
            MoveFootWord(word: String(localized: "Waiting on your co-signer"), ink: DS.textSecondary)
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the fee…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: String(localized: "Hold to send"), enabled: true) {
                Task { await starfish.sendDeposit() }
            }
        case .proving:
            MoveFootWord(word: String(localized: "Proving…"), ink: DS.textSecondary)
        case .sending:
            MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
        case .sent:
            MoveFootWord(word: String(localized: "Done")) {
                if let leave { leave() } else { dismiss() }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) {
                guard let eth, let coSigner else { return }
                Task { await starfish.quoteDeposit(eth: eth, coSigner: coSigner) }
            }
        }
    }
}
