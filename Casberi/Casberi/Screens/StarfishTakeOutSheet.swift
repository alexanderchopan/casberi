import SwiftUI

/// TAKE OUT OF STARFISH, TO YOUR ACCOUNT (2026-12-16; user: "so we have a
/// full loop").
///
/// From a Starfish token's page: From Starfish, To your account, the token
/// fixed, the amount on Move's keys. Review asks your co-signer for
/// Starfish's signature and reads Tacit's fee; Hold to take out proves the
/// exit here and hands it to Starfish's leader, and the block that takes it
/// pays your account. Your account sends nothing, so there is no Face ID.
struct StarfishTakeOutSheet: View {
    let symbol: String
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    @State private var amount = ""
    @State private var inDollars = false
    @State private var dollars = ""
    @State private var open: Open? = .amount
    private enum Open { case amount }

    private var coSigner: String? { YourAccountFacts.coSigners.first }
    private var typed: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }
    private var held: Double { starfish.reading?.held.first { $0.symbol == symbol }?.amount ?? 0 }
    private var price: Double? { starfish.usd(TacitStarfish.Coin(symbol: symbol, amount: 1)) }
    private var tooMuch: Bool { (typed ?? 0) > held }
    /// What Max means: what you hold, as Tacit's take-back's keys say it.
    private var most: Double { held }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Take out"), inTray: true, backDisabled: starfish.takeOutBusy,
                        paper: open == nil, back: {
            withAnimation(DS.Motion.standard) {
                if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
            }
        }, lines: {
            MoveReceiptSteps(steps: deckSteps, disabled: starfish.takeOutBusy)
        }, content: {
            Group {
                if open == .amount, !starfish.takeOutBusy {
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
        .onChange(of: amount) { starfish.dropQuotes() }
        #if DEBUG
        .task {
            // `-starfishAmount 0.05`: filled and quoted on the demo, for a reel.
            guard DemoMode.isActive, let v = UserDefaults.standard.string(forKey: "starfishAmount"), let n = Double(v) else { return }
            amount = v
            open = nil
            try? await Task.sleep(for: .milliseconds(400))
            starfish.sampleQuote(takeOut: symbol, amount: n)
        }
        #endif
        .onDisappear { starfish.endTakeOut() }
    }

    private var deckSteps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Starfish", glyph: "lock.fill") {
                if let leave { leave() }
            },
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true,
                         value: String(localized: "Your public account"), fixed: true, face: YourAccountDemo.shownAddress) {},
            MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true,
                         value: "\(symbol) · Ethereum", mark: MoveRowMark(token: symbol), fixed: true) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                         value: inDollars ? (dollars.isEmpty ? "" : "$\(dollars)") : (amount.isEmpty ? "" : "\(amount) \(symbol)"),
                         accessory: price == nil ? nil : AnyView(MoveUnitFlip(symbol: symbol, dollars: inDollars, tokens: amount, price: price) { on in
                             withAnimation(DS.Motion.standard) {
                                 inDollars = on
                                 if on { dollars = MoveDollars.usd(from: amount, price: price) }
                             }
                         }),
                         fieldNote: MoveFieldNote.against(typed: amount, have: TacitShieldSheet.maxText(held), symbol: symbol),
                         warn: tooMuch) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { open = open == .amount ? nil : .amount }
            },
        ]
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(title: String(localized: "This send"), facts: quotedFacts + [
                MoveDeckFacts.Fact(name: String(localized: "Arrives"), value: String(localized: "In about 5 minutes"), lead: .symbol("clock.fill")),
            ])
            if case .failed(let why) = starfish.takeOut {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var quotedFacts: [MoveDeckFacts.Fact] {
        guard case .quoted(let arrives, let fee) = starfish.takeOut else { return [] }
        return [
            MoveDeckFacts.Fact(name: String(localized: "You get"), value: text(arrives), lead: .token(symbol)),
            MoveDeckFacts.Fact(name: String(localized: "Fee"), value: text(fee), lead: .symbol("dollarsign")),
        ]
    }

    private func text(_ v: Double) -> String {
        "\(v.formatted(.number.precision(.significantDigits(1...4)))) \(symbol)"
    }

    @ViewBuilder private var foot: some View {
        switch starfish.takeOut {
        case .idle:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if tooMuch {
                MoveFootWord(word: String(localized: "More than you have"), ink: DS.attentionInk)
            } else if let typed, typed > 0, let coSigner {
                MoveFootWord(word: String(localized: "Review")) {
                    withAnimation(DS.Motion.standard) { open = nil }
                    Task { await starfish.quoteTakeOut(symbol: symbol, amount: typed, coSigner: coSigner) }
                }
            } else {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            }
        case .signing:
            MoveFootWord(word: String(localized: "Waiting on your co-signer"), ink: DS.textSecondary)
        case .quoting:
            MoveFootWord(word: String(localized: "Reading the fee…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: String(localized: "Hold to take out"), enabled: true) {
                Task { await starfish.sendTakeOut(symbol: symbol) }
            }
        case .proving, .sending:
            MoveFootWord(word: String(localized: "Proving…"), ink: DS.textSecondary)
        case .sent:
            MoveFootWord(word: String(localized: "Done")) {
                if let leave { leave() } else { dismiss() }
            }
        case .failed where starfish.takeOutFits != nil:
            // Max took the fee's room: the most that goes with it, one tap.
            let fits = starfish.takeOutFits ?? 0
            MoveFootWord(word: String(localized: "Take out \(TacitStarfish.amountText(fits, symbol))")) {
                guard let coSigner else { return }
                amount = TacitShieldSheet.maxText(fits)
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    await starfish.quoteTakeOut(symbol: symbol, amount: fits, coSigner: coSigner)
                }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) {
                guard let typed, let coSigner else { return }
                Task { await starfish.quoteTakeOut(symbol: symbol, amount: typed, coSigner: coSigner) }
            }
        }
    }
}
