import SwiftUI

/// SEND A STUCK STARFISH MOVE THROUGH ETHEREUM (2026-12-21). From the waiting
/// row under Tacit, once Starfish's leader has not landed a take-out or send
/// for two hours, or never took it. Your account queues the same proven spend
/// on Ethereum with an escrow for whoever lands it; an hour later Starfish's
/// blocks must take it (`TacitStarfish.force`).
struct StarfishForceSheet: View {
    let id: String
    @Bindable var starfish = TacitStarfish.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    var leave: (() -> Void)? = nil

    /// The move as the page opened: it leaves the list if it lands meanwhile.
    @State private var move: TacitStarfish.Move?

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Send through Ethereum"), inTray: true, backDisabled: starfish.forceBusy,
                        paper: true, back: close, lines: {
            MoveReceiptSteps(steps: steps, disabled: starfish.forceBusy)
        }, content: {
            MoveDeckScroll { receipt }
        }, word: { foot })
        .onAppear {
            chrome.moveTall = true
            move = starfish.moves.first { $0.id == id }
        }
        .task {
            #if DEBUG
            if DemoMode.isActive || starfish.shows { starfish.sampleForce(); return }
            #endif
            if let m = starfish.moves.first(where: { $0.id == id }) { await starfish.quoteForce(m) }
        }
        .onDisappear { starfish.endForce() }
    }

    private func close() {
        withAnimation(DS.Motion.standard) {
            if let moveBack { moveBack() } else if let leave { leave() } else { dismiss() }
        }
    }

    private var steps: [MoveDeckStep] {
        guard let move else { return [] }
        return [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true, value: "Starfish", glyph: "lock.fill", fixed: true) {},
            // Combining never leaves Starfish.
            move.kind != .takeOut
                ? MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: move.to ?? "Starfish", glyph: "lock.fill", fixed: true) {}
                : MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: String(localized: "Your public account"),
                               fixed: true, face: YourAccountDemo.shownAddress) {},
            MoveDeckStep(id: "amount", word: move.kind == .combine ? String(localized: "Fee") : String(localized: "Amount"), answered: true,
                         value: TacitStarfish.amountText(move.amount, move.symbol), mark: MoveRowMark(token: move.symbol), fixed: true) {},
        ]
    }

    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MoveDeckFacts(title: String(localized: "This send"), facts: facts)
            if case .failed(let why) = starfish.forcing {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            DSFootnote("Ethereum will show that your public account sent this")
        }
    }

    private var facts: [MoveDeckFacts.Fact] {
        var out: [MoveDeckFacts.Fact] = []
        if case .quoted(let escrow, let network) = starfish.forcing {
            out.append(.init(name: String(localized: "Gas"), value: String(localized: "About \(TacitStarfish.amountText(network, "ETH"))"), lead: .symbol("fuelpump.fill")))
            out.append(.init(name: String(localized: "Starfish's fee"), value: TacitStarfish.amountText(escrow, "ETH"), lead: .symbol("dollarsign")))
        }
        out.append(.init(name: String(localized: "Arrives"), value: String(localized: "In an hour or more"), lead: .symbol("clock.fill")))
        return out
    }

    @ViewBuilder private var foot: some View {
        switch starfish.forcing {
        case .idle:
            MoveFootWord(word: String(localized: "Review")) {
                if let move { Task { await starfish.quoteForce(move) } }
            }
        case .reading:
            MoveFootWord(word: String(localized: "Reading the fee…"), ink: DS.textSecondary)
        case .quoted:
            MoveHoldWord(word: String(localized: "Hold to send"), enabled: !DemoMode.isActive && !starfish.shows) {
                if let move { Task { await starfish.force(move) } }
            }
        case .sending:
            MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
        case .sent:
            MoveFootWord(word: String(localized: "Done")) { close() }
        case .failed:
            if let move, starfish.canForce(move) {
                MoveFootWord(word: String(localized: "Try again")) { Task { await starfish.quoteForce(move) } }
            } else {
                MoveFootWord(word: String(localized: "Done")) { close() }
            }
        }
    }
}
