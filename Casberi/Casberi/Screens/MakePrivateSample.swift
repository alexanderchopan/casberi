#if DEBUG
import SwiftUI

/// `-makePrivateSample aztec|pools|railgun|starfish|tacit[:fail|:long|:refused]` with
/// `-openMove YES` and the demo: Make private's receipt, its hold and all that
/// follows (`MakePrivateMoment`), on made-up money with nothing sent. The real
/// ones need real money to end. `:fail` stops it part way, `:long`
/// is an amount wider than the receipt, `:refused` is turned down, and a
/// number (`pools:60`) is the amount in place of 120.
struct MakePrivateSample: View {
    let raw: String
    @Environment(ShellChrome.self) private var chrome
    @State private var phase: MakePrivateMoment.Phase = .rest
    @State private var proven = false

    private var fails: Bool { raw.hasSuffix(":fail") }
    private var lead: String {
        if raw.hasSuffix(":long") { return "123456.01234567" }
        return raw.components(separatedBy: ":").dropFirst().first { Double($0) != nil } ?? "120"
    }
    private var place: PrivatePlaces.Place {
        PrivatePlaces.Place(rawValue: raw.components(separatedBy: ":").first ?? "") ?? .aztec
    }

    private var steps: [MoveDeckStep] {
        let busy = phase == .working
        return [
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: place.name) {},
            MoveDeckStep(id: "token", word: String(localized: "Token"), answered: true, value: "USDC · Ethereum",
                         mark: MoveRowMark(token: "USDC", network: MoveSentence.networkMark(chainId: 1))) {},
            MoveDeckStep(id: "amount", word: String(localized: "Amount"), answered: true, value: "\(lead) USDC",
                         cover: MovePrivateCover(from: false, to: true, working: busy && !proven, proven: proven),
                         slip: .tokens(lead, "USDC", price: 1)) {},
        ]
    }

    var body: some View {
        MoveReceiptDeck(title: MakePrivateChat.title, inTray: true, backDisabled: phase == .working, paper: true,
                        stamp: phase.over ? String(localized: "Sent") : nil, back: { chrome.moveTray = false },
                        moment: MakePrivateMoment(place: place, symbol: "USDC", steps: steps, phase: phase,
                                                  sender: "0x23cd9a7f1d2b4c6e8f0a1b2c3d4e5f6a7b8ce07a",
                                                  stopped: phase.over && raw.hasSuffix(":refused") ? String(localized: "Not approved") : nil,
                                                  held: { phase == .inside ? 1487 : 1367 }), lines: {
            MoveReceiptSteps(steps: steps, disabled: phase != .rest)
        }, content: {
            MoveDeckScroll {
                MoveDeckFacts(facts: [
                    .init(name: String(localized: "Ready"), value: PrivatePlaces.takesTime(place, symbol: "USDC")),
                    .init(name: String(localized: "Fee"), value: "$0.60"),
                ])
            }
        }, word: {
            switch phase {
            case .rest: MoveHoldWord(word: MakePrivateMoment.holdWord, hides: true) { go() }
            case .working: MoveFootWord(word: String(localized: "Sending…"), ink: DS.textSecondary)
            case .sent, .inside: MoveFootWord(word: String(localized: "Done")) {
                if MoveGrow.shared.close(chrome) { DSHaptic.card() } else { chrome.moveTray = false }
            }
            }
        })
        .onAppear { chrome.moveTall = true; MoveGrow.shared.sampled() }
    }

    private func go() {
        phase = .working
        Task { @MainActor in
            NSLog("makePrivateSample| %@ | working", raw)
            try? await Task.sleep(for: .seconds(4))
            if fails { phase = .rest; NSLog("makePrivateSample| %@ | failed", raw); return }
            proven = true
            phase = .sent
            NSLog("makePrivateSample| %@ | sent", raw)
            if raw.hasSuffix(":refused") { return }
            try? await Task.sleep(for: .seconds(6))
            phase = .inside
            NSLog("makePrivateSample| %@ | inside", raw)
        }
    }
}
#endif
