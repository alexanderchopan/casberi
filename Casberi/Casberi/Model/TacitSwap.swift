import Foundation

/// **ETH INTO PRIVATE TAC, USD OR BTC, FROM YOUR ACCOUNT (2026-12-08).**
/// Swap's private choice: Tacit's own one-hop swap (`dapp/swap/private.js`,
/// through `tools/tacit-engine`). Tacit's relay proves the swap while nothing
/// has left; your account sends one transaction to Tacit's router (Face ID,
/// and your co-signer when the account needs both keys), which wraps the ETH
/// and settles the swap, the relay's tip in it; what it bought lands in your
/// Tacit account, private. The quote needs no key; the account opens at the
/// hold (prd §2008).
@MainActor @Observable
final class TacitSwap {
    static let shared = TacitSwap()

    /// What the private choice buys, as Swap names it.
    static let tokens = ["TAC", "USD", "BTC"]

    enum Step: Equatable {
        case ready, quoting, opening, proving, signing, sending, done
        /// Sent, and not yet seen landed: the next reading shows it.
        case away
        case failed(String)
    }

    private(set) var step: Step = .ready
    private(set) var quote: TacitEngineWire.SwapQuote?
    /// The token and amount the quote is for.
    private(set) var to: String?
    private(set) var eth = ""

    private init() {}

    var busy: Bool {
        switch step {
        case .opening, .proving, .signing, .sending: true
        default: false
        }
    }

    func reset() {
        guard !busy else { return }
        step = .ready; quote = nil; to = nil; eth = ""
    }

    func quote(to: String, eth: String) async {
        guard !busy, Self.tokens.contains(to), let wei = TacitFarmCheck.wei(eth), let from = YourAccountKey.address else {
            quote = nil; return
        }
        self.to = to; self.eth = eth
        step = .quoting
        do {
            let q = try await Self.quoted(to: to, wei: wei, from: from)
            guard self.to == to, self.eth == eth else { return }
            quote = q
            step = .ready
        } catch {
            guard self.to == to, self.eth == eth else { return }
            quote = nil
            step = .failed(TacitAccount.words(error))
        }
    }

    private static func quoted(to: String, wei: String, from: String) async throws -> TacitEngineWire.SwapQuote {
        let m = TacitAccount.shared.farmMarket
        return try await TacitEngine.shared.swapQuote(to: to, wei: wei, from: from,
                                                      tacEth: m.tacEth, ethUsd: m.ethUsd, btcUsd: m.btcUsd)
    }

    /// The whole of it, once you have seen the quote. Nothing leaves your
    /// account until the swap is proved, checked as a call, and its
    /// transaction is the one quoted: Tacit's router, no more ETH than shown.
    func swap(coSigner: String) async {
        guard case .ready = step, to != nil, let shown = quote,
              TacitFarmCheck.wei(eth) != nil, YourAccountKey.address != nil else { return }
        TacitAccount.shared.ownMoveStarted()
        defer { Task { await TacitAccount.shared.readAfterMove() } }
        if !TacitEngine.shared.isOpen {
            step = .opening
            await TacitAccount.shared.open(coSigner: coSigner, forMove: true)
            for _ in 0..<360 where !TacitEngine.shared.isOpen && TacitAccount.shared.isBusy {
                try? await Task.sleep(for: .milliseconds(500))
            }
            guard TacitEngine.shared.isOpen else { step = .failed(String(localized: "Your Tacit account didn't open. Try again")); return }
        }
        do {
            step = .proving
            let tx = try await TacitEngine.shared.swapStart()
            // The quote's value is the ETH and the tip; the router may ask
            // nothing more.
            if let problem = TacitFarmCheck.problem(to: tx.to, value: tx.value, data: tx.data, quoted: shown.value) {
                try? await TacitEngine.shared.swapStopped()
                step = .failed(problem); return
            }
            step = .signing
            let sent = try await YourAccountChain.lendCalls([(tx.to, tx.data, tx.value)], on: YourAccountOp.ethereum,
                                                            reason: String(localized: "Swap privately on Tacit")) { s in
                if case .sending = s { await MainActor.run { self.step = .sending } }
            }
            // Taken and not yet seen: the proof stays spent, never released
            // for another swap to reuse.
            guard case .landed(let hash?, _) = sent.outcome else { step = .away; return }
            try? await TacitEngine.shared.swapSent(hash: hash)
            step = .done
        } catch {
            try? await TacitEngine.shared.swapStopped()
            step = .failed(TacitAccount.words(error))
        }
    }
}
