import SwiftUI

/// **SEND TO A PAYMENT-APP HANDLE, drawn inside Move as Tacit's
/// own Send is.** To is the handle on its app, picked in Send's To;
/// From is USDC on Base, fixed; Amount is dollars on Move's keys. Ready is
/// the receipt's facts (They get, Fee, Arrives, Through); after the hold,
/// Status is one word that turns into the next.
struct PeerSendSheet: View {
    @Bindable var move = PeerSendMove.shared
    let app: PeerApp
    let handle: String
    var leave: () -> Void
    /// Done: Send again, empty.
    var finished: (() -> Void)? = nil
    /// An amount already typed: Ready at once (DEBUG's `-peerSendTo
    /// "pick:<id>:<handle>|<amount>"`, so the page is seen on a simulator).
    var draft: String? = nil

    @State private var amount = ""
    @State private var open: Open? = .amount
    /// $ | USDC: one dollar is one USDC, so the switch
    /// changes only how the figure is said.
    @State private var inDollars = true
    private enum Open { case amount }

    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome

    private var dollars: Decimal? { Decimal(string: amount.replacingOccurrences(of: ",", with: ".")) }
    private var units: UInt64? { dollars.flatMap { PeerSend.units(dollars: $0) } }
    private var shown: String { app.shown(handle) }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Send"), inTray: true, backDisabled: move.inFlight, paper: open == nil && !amount.isEmpty,
                        stamp: move.step == .paid ? String(localized: "Paid") : nil, back: {
            withAnimation(DS.Motion.standard) { moveBack?() ?? leave() }
        }, lines: {
            MoveReceiptSteps(steps: steps, disabled: sending)
            if let word = statusWord { MoveStatusLine(word: word.0, ink: word.1) }
        }, content: {
            Group {
                if open == .amount, !sending {
                    MoveDeckKeys {
                        // Nothing held: no share to take, so no key lights or acts
                        // (the empty figure matched the empty amount and lit all three).
                        MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                            let text = shareText(p)
                            return .share(p, on: !text.isEmpty && amount == text) { amount = text; withAnimation(DS.Motion.standard) { open = nil } }
                        }, disabled: (move.heldUnits ?? 0) == 0)
                        MoveKeypad(text: $amount, places: 2, keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: open)
        .animation(DS.Motion.standard, value: move.step)
        .task { await move.loadWaits() }
        .task { await move.loadHeld() }
        .onAppear {
            move.app = app
            move.handle = handle
            move.reset()
            if let draft, !draft.isEmpty { amount = draft; open = nil }
        }
    }

    private var sending: Bool {
        switch move.step { case .idle, .failed: false; default: true }
    }

    // MARK: - The lines

    /// **THE PAD'S TWO SIDES, AS EVERY SIBLING SEND DRAWS THEM
    /// (2026-12-05 walk):** From is the one token it can leave as, USDC on
    /// Base (its mark's badge), fixed; To is the handle on its app.
    private var steps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "USDC",
                         mark: MoveRowMark(token: "USDC", network: MoveSentence.networkMark(YourAccountOp.base)), fixed: true) {},
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true,
                         value: shown, mark: MoveRowMark(brand: app.name)) { leave() },
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: !amount.isEmpty,
                         value: amount.isEmpty ? (open == .amount ? nil : String(localized: "Choose")) : (inDollars ? "$\(amount)" : "\(amount) USDC"),
                         accessory: AnyView(MoveUnitSwitch(symbol: "USDC", dollars: inDollars) { on in
                             withAnimation(DS.Motion.standard) { inDollars = on }
                         }),
                         fieldNote: overNote,
                         slip: .init(lead: "\(amount) USDC", sub: dollars.flatMap { Double("\($0)") }.map { MoveSentence.money($0) })) { toggle() },
        ]
    }

    private func toggle() {
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) { open = open == .amount ? nil : .amount }
    }

    /// "$12 more than you have", in the attention ink, under the open amount.
    private var overNote: (text: String, ink: Color)? {
        guard let units, let held = move.heldUnits, units > held else { return nil }
        return (String(localized: "$\(PeerSend.dollarsText(units - held)) more than you have"), DS.attentionInk)
    }

    private func shareText(_ percent: Int) -> String {
        guard let held = move.heldUnits, held > 0 else { return "" }
        return PeerSend.dollarsText(held * UInt64(percent) / 100)
    }

    // MARK: - The receipt

    /// Ready's facts: what they get, the fee, the app's wait
    /// as a plain fact, and who carries it.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(facts: [
                .init(name: String(localized: "They get"),
                      value: units.map { String(localized: "$\(PeerSend.dollarsText($0)) on \(app.name)") }, lead: .brand(app.name)),
                .init(name: String(localized: "Fee"), value: String(localized: "Network fee only"), lead: .symbol("dollarsign")),
                .init(name: String(localized: "Arrives"), value: move.waitWords(app) ?? String(localized: "When a buyer pays"), lead: .symbol("clock.fill")),
                .init(name: String(localized: "Through"), value: "Peer", lead: .brand("Peer")),
            ])
            if let why = trouble {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if move.step == .paid || move.step == .waiting, let sale = move.sent {
                Text(verbatim: move.step == .paid ? String(localized: "\(shown) was paid") :
                        String(localized: "Waiting for a buyer to pay \(shown). It's in Activity."))
                    .dsText(.body20).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .onAppear { if sale.stage == .waiting { chrome.rain(sources: ["Wallet"]) } }
            }
        }
    }

    /// Why it did not go, or that it was not seen to.
    private var trouble: String? {
        switch move.step {
        case .failed(let why), .unseen(let why): why
        default: nil
        }
    }

    // MARK: - Status

    /// One word that turns into the next: Asking Venmo,
    /// Signing, Waiting for a buyer, Paid.
    private var statusWord: (String, Color)? {
        switch move.step {
        case .idle: nil
        case .registering: (String(localized: "Asking \(app.name)"), DS.textPrimary)
        case .signing: (String(localized: "Signing"), DS.textPrimary)
        case .waiting: (String(localized: "Waiting for a buyer"), DS.textPrimary)
        case .unseen: (String(localized: "Sent, not yet seen"), DS.attentionInk)
        case .paid: (String(localized: "Paid"), DS.confirmInk)
        case .failed: (String(localized: "Not sent"), DS.attentionInk)
        }
    }

    // MARK: - The foot

    /// Done ends the send and leaves Send empty, ready for the next one
    /// (user, 2026-12-01: "an empty send screen would be good"); never back
    /// on the handle just paid, which read as if it had failed.
    private func done() {
        move.reset()
        if let finished { finished() } else { leave() }
    }

    @ViewBuilder private var foot: some View {
        switch move.step {
        case .idle:
            // The demo reads every step to Ready; only the hold is held back.
            if units == nil {
                MoveFootWord(word: String(localized: "Type an amount"), ink: DS.textSecondary)
            } else if overNote != nil {
                MoveFootWord(word: String(localized: "More than you have"), ink: DS.attentionInk)
            } else if open == .amount {
                MoveFootWord(word: String(localized: "Next")) { toggle() }
            } else if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else {
                MoveHoldWord(word: String(localized: "Hold to send"), enabled: true) {
                    guard let dollars else { return }
                    Task { await move.send(dollars: dollars) }
                }
            }
        case .registering:
            MoveFootWord(word: String(localized: "Asking \(app.name)…"), ink: DS.textSecondary)
        case .signing:
            MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
        case .waiting, .paid, .unseen:
            MoveFootWord(word: String(localized: "Done")) { done() }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { move.reset() }
        }
    }
}
