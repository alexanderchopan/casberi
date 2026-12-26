import SwiftUI

/// AN ADDRESS FOR STARFISH THAT ANY WALLET CAN PAY (2026-12-23; the model and
/// what it trades: `StarfishReceive`).
///
/// Pick the token, get its address, give it to an exchange or a person. Once
/// it is paid, a row under Tacit and a notification lead back here, where the
/// same page says what arrives and Hold finishes it.
///
/// The Tide Pool's addresses are here too, picked as a pool.
///
/// Tacit's rewards are a switch, off, with what it costs beside it: the
/// address is tied to your co-signer where anyone can read it.
struct StarfishReceiveSheet: View {
    @State var symbol: String
    @Bindable var receive = StarfishReceive.shared
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    @State private var choosing = false
    @State private var rewards = false

    /// Another token's work is never shown as this one's.
    private var phase: StarfishReceive.Phase {
        receive.symbol == symbol ? receive.phase : receive.isBusy ? .reading : .idle
    }
    /// Reviewed, and on until it is done: its figures stay while it proves.
    private var finishing: StarfishReceive.Quote? {
        switch phase {
        case .finish, .finishing, .signing: receive.symbol == symbol ? receive.quoted : nil
        default: nil
        }
    }
    private var pool: TacitTide.Pool? { TacitTide.pool(named: symbol) }
    /// What may be sent there: a pool takes either side of its pair.
    private var pays: String {
        pool?.name.split(separator: "/").first.map { String(localized: "ETH or \(String($0))") } ?? symbol
    }
    private var unit: String { StarfishReceive.unit(symbol) }
    private var arrives: String { pool == nil ? starfish.arrives : String(localized: "Usually within the hour") }
    private var coSigner: String? { YourAccountFacts.coSigners.first }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Receive"), inTray: true, backDisabled: receive.isBusy,
                        paper: !choosing, back: close, lines: {
            MoveReceiptSteps(steps: steps, disabled: receive.isBusy)
        }, content: {
            if choosing, !receive.isBusy {
                MoveDeckScroll { MoveTokenGrid(places: [tokens]) }.padding(.horizontal, MovePad.inset)
            } else {
                MoveDeckScroll { receipt }
            }
        }, word: { foot })
        .animation(DS.Motion.standard, value: choosing)
        .onAppear { chrome.moveTall = true }
        .onDisappear { receive.close() }
        .task { await starfish.readTerms() }
        // The address on show belongs to the choice it was made with.
        .onChange(of: symbol) { receive.close() }
        #if DEBUG
        .task {
            guard DemoMode.isActive, let how = UserDefaults.standard.string(forKey: "starfishReceiveSample") else { return }
            receive.sample(how, symbol)
        }
        #endif
    }

    private func close() {
        withAnimation(DS.Motion.standard) {
            if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
        }
    }

    private var steps: [MoveDeckStep] {
        [
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: pool.map { "\($0.name) · Tide Pool" } ?? "Starfish", glyph: "lock.fill", fixed: true) {},
            MoveDeckStep(id: "token", word: String(localized: "Token"), on: choosing, answered: true,
                         value: "\(pays) · Ethereum", mark: MoveRowMark(token: unit)) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { choosing.toggle() }
            },
        ]
    }

    private var tokens: MoveTokenPlace {
        MoveTokenPlace(id: "starfish", choices: (TacitStarfish.order + TacitTide.pools.map(\.name)).map { s in
            MoveTokenChoice(id: "starfish|in|" + s, symbol: s, network: "Ethereum",
                            line: TacitTide.pool(named: s) == nil ? String(localized: "An address of its own") : "Tide Pool", picked: s == symbol) {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) {
                    symbol = s
                    choosing = false
                }
            }
        })
    }

    // MARK: - The receipt

    /// Under this the relay and Starfish would take all of it (the engine
    /// calls less than the first figure nothing at all).
    private var least: Double {
        if pool != nil { return receive.poolLeast ?? 0.005 }
        let floors: [String: Double] = ["ETH": 0.002, "TAC": 2, "DAI": 3, "wstETH": 0.002]
        let floor = floors[symbol] ?? 0
        return max(floor, (starfish.terms?.fee[symbol] ?? 0) * 1.7) * 1.1
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            if let q = finishing { finishFacts(q) } else {
                switch phase {
                case .ready(let address, let earns):
                    MoveDeckFacts(title: String(localized: "Your \(symbol) address"), facts: [
                        .init(name: String(localized: "Address"), value: AddressTail.short(address), lead: .token(symbol)),
                        .init(name: String(localized: "Send at least"), value: TacitStarfish.amountText(least, unit), lead: .symbol("arrow.down")),
                    ] + (earns ? [.init(name: String(localized: "Earns"), value: String(localized: "Tacit's rewards, for your co-signer"), lead: .symbol("leaf.fill"))] : []))
                    VStack(alignment: .leading, spacing: 0) {
                        if !DemoMode.isActive {
                            DSCopyRow(value: address, label: "Copy address", sensitive: false)
                            ShareLink(item: address) {
                                DSDoorRowLabel(icon: "square.and.arrow.up", title: Text("Share address"))
                            }
                            .buttonStyle(RowPress())
                            DSDoorRow(icon: "arrow.up.right", title: Text("Pay it from your account")) { payIt(address) }
                        }
                        DSFootnote("Send only \(pays), on Ethereum. Anything else may be lost.")
                    }
                case .done(let moved):
                    MoveDeckFacts(title: String(localized: "This move"), facts: [
                        .init(name: String(localized: "At least"), value: TacitStarfish.amountText(moved, unit), lead: .token(symbol)),
                        .init(name: String(localized: "Arrives"), value: arrives, lead: .symbol("clock.fill")),
                    ])
                default:
                    MoveDeckFacts(title: String(localized: "How it works"), facts: [
                        .init(name: String(localized: "First"), value: String(localized: "Pay from any wallet"), lead: .symbol("1.circle")),
                        .init(name: String(localized: "Then"), value: String(localized: "You finish adding it here"), lead: .symbol("2.circle")),
                        .init(name: String(localized: "Public"), value: String(localized: "The payment in"), lead: .symbol("eye")),
                    ])
                    if pool == nil, !receive.waiting(symbol) {
                        DSToggleRow(title: Text("Earn Tacit's rewards"),
                                    detail: Text("Anyone can see it's your co-signer's. Claim TAC at tacit.finance."),
                                    isOn: $rewards)
                            .disabled(receive.isBusy)
                    }
                }
            }
            if receive.symbol == symbol, let short = receive.short {
                Text(verbatim: short).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .failed(let why) = phase {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func finishFacts(_ q: StarfishReceive.Quote) -> some View {
        MoveDeckFacts(title: String(localized: "This move"), facts: [
            .init(name: String(localized: "At least"), value: TacitStarfish.amountText(q.arrives, unit), lead: .token(symbol)),
            .init(name: String(localized: "Tacit's relay"), value: String(localized: "Up to \(TacitStarfish.amountText(q.tip, unit))"), lead: .symbol("bolt.fill")),
            .init(name: String(localized: "Fee"), value: String(localized: "Up to \(TacitStarfish.amountText(q.fee, unit))"), lead: .symbol("dollarsign")),
            .init(name: String(localized: "Arrives"), value: arrives, lead: .symbol("clock.fill")),
        ])
    }

    /// Your own account pays it: Move's Send, filled, yours to confirm.
    private func payIt(_ address: String) {
        chrome.moveDraft = MoveSentence.starfishDraft(to: address, symbol: unit)
        withAnimation(DS.Motion.standard) {
            chrome.moveAsk = "send"
            chrome.moveStarfishReceive = nil
        }
    }

    private func open() {
        guard let coSigner else { return }
        let symbol = symbol, rewards = pool == nil && rewards
        Task { await receive.open(symbol: symbol, rewards: rewards, coSigner: coSigner) }
    }

    // MARK: - The foot

    @ViewBuilder private var foot: some View {
        switch phase {
        case .idle:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if coSigner == nil {
                MoveFootWord(word: String(localized: "Needs your co-signer"), ink: DS.textSecondary)
            } else {
                MoveFootWord(word: receive.waiting(symbol) ? String(localized: "Review") : String(localized: "Get the address")) { open() }
            }
        case .signing:
            MoveFootWord(word: starfish.holdsKey ? String(localized: "Reading…") : String(localized: "Waiting on your co-signer"), ink: DS.textSecondary)
        case .linking:
            MoveFootWord(word: String(localized: "Waiting on your co-signer"), ink: DS.textSecondary)
        case .reading:
            MoveFootWord(word: String(localized: "Reading…"), ink: DS.textSecondary)
        case .finish:
            MoveHoldWord(word: String(localized: "Hold to finish"), enabled: !DemoMode.isActive) {
                if let coSigner { Task { await receive.finish(symbol: symbol, coSigner: coSigner) } }
            }
        case .finishing:
            MoveFootWord(word: String(localized: "Proving…"), ink: DS.textSecondary)
        case .ready, .done:
            MoveFootWord(word: String(localized: "Done")) { close() }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { open() }
        }
    }
}
