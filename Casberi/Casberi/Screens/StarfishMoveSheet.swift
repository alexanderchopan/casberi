import SwiftUI

/// MOVE TAC FROM TACIT INTO STARFISH (2026-12-17; Tacit opened the move to
/// everyone that day, and the user keeps their TAC on Tacit's first chain
/// "until we can build it into casberi").
///
/// Tacit's own move, in two steps. First your TAC leaves Tacit's first
/// chain by Tacit's ordinary private send, to a deposit box of your Starfish
/// keys: Tacit's own Send page, its To named Starfish. Then, once the box
/// holds it, Finish: proved here and handed to Tacit's relay, which pays the
/// gas from the box. Your account sends nothing on Ethereum for either.
struct StarfishMoveSheet: View {
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    private var coSigner: String? { YourAccountFacts.coSigners.first }

    var body: some View {
        Group {
            if case .box(let address, let least) = starfish.moving {
                // Step one is Tacit's own send, to the box, named Starfish.
                TacitOutSheet(leave: close, elseTo: address, elseName: "Starfish", atLeast: least)
            } else {
                MoveReceiptDeck(title: String(localized: "Move to Starfish"), inTray: true, backDisabled: starfish.moveBusy,
                                paper: true, back: close, lines: {
                    MoveReceiptSteps(steps: steps, disabled: starfish.moveBusy)
                }, content: {
                    MoveDeckScroll { receipt }
                }, word: { foot })
            }
        }
        .onAppear { chrome.moveTall = true }
        .onDisappear { starfish.endMove() }
        #if DEBUG
        .task {
            // `-starfishMoveSample finish|short|box`: the page drawn, nothing sent.
            guard DemoMode.isActive, let how = UserDefaults.standard.string(forKey: "starfishMoveSample") else { return }
            starfish.sampleMove(how)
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
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Tacit", glyph: "lock.fill", fixed: true) {},
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: "Starfish", glyph: "lock.fill", fixed: true) {},
            MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true, value: "TAC · Ethereum",
                         mark: MoveRowMark(token: "TAC"), fixed: true) {},
        ]
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            switch starfish.moving {
            case .finish(let moves, let tip, let fee):
                MoveDeckFacts(facts: [
                    .init(name: String(localized: "At least"), value: TacitStarfish.amountText(moves, "TAC"), lead: .token("TAC")),
                    .init(name: String(localized: "Tacit's relay"), value: String(localized: "Up to \(TacitStarfish.amountText(tip, "TAC"))"), lead: .symbol("bolt.fill")),
                    .init(name: String(localized: "Fee"), value: TacitStarfish.amountText(fee, "TAC"), lead: .symbol("dollarsign")),
                    .init(name: String(localized: "Arrives"), value: starfish.arrives, lead: .symbol("clock.fill")),
                ])
            case .done(let moved):
                MoveDeckFacts(facts: [
                    .init(name: String(localized: "You get"), value: TacitStarfish.amountText(moved, "TAC"), lead: .token("TAC")),
                    .init(name: String(localized: "Arrives"), value: starfish.arrives, lead: .symbol("clock.fill")),
                ])
            default:
                MoveDeckFacts(facts: [
                    .init(name: String(localized: "First"), value: String(localized: "Tacit sends it over"), lead: .symbol("1.circle")),
                    .init(name: String(localized: "Then"), value: String(localized: "You finish it here"), lead: .symbol("2.circle")),
                ])
            }
            if case .short(_, let needs) = starfish.moving {
                Text("Deposit \(TacitStarfish.amountText(needs, "TAC")) to finish").dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if case .failed(let why) = starfish.moving {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func review() {
        guard let coSigner else { return }
        Task {
            if starfish.readyBox != nil { await starfish.quoteFinish(coSigner: coSigner) }
            else { await starfish.prepareMove(coSigner: coSigner) }
        }
    }

    @ViewBuilder private var foot: some View {
        switch starfish.moving {
        case .idle, .box:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if coSigner == nil {
                MoveFootWord(word: String(localized: "Needs your co-signer"), ink: DS.textSecondary)
            } else {
                MoveFootWord(word: starfish.readyBox != nil ? String(localized: "Review") : String(localized: "Start")) { review() }
            }
        case .signing:
            MoveFootWord(word: starfish.holdsKey ? String(localized: "Reading…") : String(localized: "Waiting for your co-signer"), ink: DS.textSecondary)
        case .reading:
            MoveFootWord(word: String(localized: "Reading…"), ink: DS.textSecondary)
        case .finish:
            MoveHoldWord(word: String(localized: "Hold to finish"), enabled: !DemoMode.isActive) {
                if let coSigner { Task { await starfish.finishMove(coSigner: coSigner) } }
            }
        case .finishing:
            MoveFootWord(word: String(localized: "Preparing…"), ink: DS.textSecondary)
        case .done:
            MoveFootWord(word: String(localized: "Done")) { close() }
        case .short:
            MoveFootWord(word: String(localized: "Add TAC")) { starfish.addToBox() }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { review() }
        }
    }
}
