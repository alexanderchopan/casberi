import Foundation

/// **ETH INTO PRIVATE TAC, USD OR BTC, FROM YOUR ACCOUNT (2026-12-08).**
/// Swap's private choice: Tacit's own one-hop swap (`dapp/swap/private.js`,
/// through `tools/tacit-engine`). Tacit's relay proves the swap while nothing
/// has left; your account sends one transaction to Tacit's router (Face ID,
/// and your co-signer when the account needs both keys), which wraps the ETH
/// and settles the swap, the relay's tip in it; what it bought lands in your
/// Tacit account, private. The quote needs no key; the account opens at the
/// hold.
/// **A WALK OF TACIT'S PAGES ON THE DEMO (DEBUG, `-tacitWalk YES`, user,
/// 2026-12-08: "do a walk of each of these tacit tests on the sim"):** Swap's
/// Tacit place, Earn's farm deposit and Receive's Request show on the demo,
/// quoted live from a funded address; Hold stays off, so nothing can be sent.
enum TacitWalk {
    static var on: Bool {
        #if DEBUG
        DemoMode.isActive && UserDefaults.standard.bool(forKey: "tacitWalk")
        #else
        false
        #endif
    }
    /// Who a walk's quote is from: an address that holds ETH, never anyone's account.
    static let from = "0x000000000000000000000000000000000000dEaD"
    static var account: String? { YourAccountKey.address ?? (on ? from : nil) }
}

/// **TACIT'S FIRST POOL TAKES NOTHING NEW FROM CASBERI.** Tacit's own app
/// stopped putting new money there, with no reason given, so nothing here
/// offers to: not the swap from ETH, not making TAC private, not ETH sent to
/// the pool. What is there is still sent, taken out and moved to Starfish, and
/// a move already begun still finishes. Farms stay, as they do on Tacit's
/// page. The code stays, rehearsed nightly, for the day it opens again.
enum TacitFirstPool {
    static let takesDeposits = false

    /// Whether `address` is the pool's own, while it takes nothing new: a send
    /// made there before is not offered again.
    @MainActor static func isShut(_ address: String) -> Bool {
        guard !takesDeposits, let pool = TacitAccount.shared.reading?.receive, !pool.isEmpty else { return false }
        return pool.caseInsensitiveCompare(address) == .orderedSame
    }
}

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

    private(set) var step: Step = .ready {
        didSet { if step != oldValue { Self.follow(step) } }
    }
    private(set) var quote: TacitEngineWire.SwapQuote?
    /// Closes Move once Tacit starts proving; nil where the page stays.
    var onAway: (() -> Void)?
    /// The token and amount the quote is for.
    private(set) var to: String?
    private(set) var eth = ""

    private init() {}

    /// The slip's three steps (`MoveSlip`), in Tacit's words.
    static var plan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [
            PrivateSendSteps.Step(key: .proving, running: String(localized: "Tacit is preparing the swap"), done: String(localized: "Tacit prepared the swap")),
            .signing,
            PrivateSendSteps.Step(key: .sent, running: String(localized: "Swapping on Ethereum"), done: String(localized: "Swapped on Ethereum")),
        ])
    }

    /// The slip's run this swap began: a quote that fails has none, and must
    /// not end another move's.
    private static var begun = Date.distantPast

    /// **A SLIP, AS EVERY MOVE (user, 2026-12-08: "shouldn't this be a slip
    /// toast"):** once Tacit is proving, nothing asks you but Face ID, so
    /// the page goes behind and the slip prints the rest.
    private static func follow(_ step: Step) {
        let steps = PrivateSendSteps.shared
        switch step {
        case .proving:
            steps.forget(.move)
            begun = steps.begin(.move, plan: plan, from: .tacitSwap, swap: true, quiet: true)
            if let onAway = shared.onAway, steps.sendAway(from: .tacitSwap, landed: String(localized: "Swapped on Tacit")) {
                onAway()
            }
        case .signing: steps.mark(.signing, from: .tacitSwap)
        case .sending: steps.mark(.sent, from: .tacitSwap)
        case .done: steps.finish(from: .tacitSwap, started: begun)
        // Taken and not seen: never stamped swapped before the chain says so.
        case .away: steps.unseen(String(localized: "Not seen yet · checking"), from: .tacitSwap, started: begun)
        case .failed(let why): steps.fail(why, from: .tacitSwap, started: begun)
        default: break
        }
    }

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
        guard !busy, Self.tokens.contains(to), let wei = TacitFarmCheck.wei(eth), let from = TacitWalk.account else {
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
            step = .failed(TacitAccount.actWords(error))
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
        guard !TacitWalk.on, case .ready = step, to != nil, let shown = quote,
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
        let followed = YourAccountChain.Followed()
        // Taken and not yet seen: the proof stays spent, never released for
        // another swap to reuse, and the chain is asked until it answers.
        func away() {
            step = .away
            guard let id = followed.id, let account = YourAccountKey.address else { return }
            PublicPending.shared.add(.init(id: id, chainId: YourAccountOp.ethereum.chainId, account: account,
                                           nonceKey: SafeABI.hex(followed.nonceKey), nonce: followed.nonce, at: Date(),
                                           swap: true, usd: 0, feeOnly: true, before: nil, started: Self.begun))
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
            let sent = try await YourAccountChain.$following.withValue(followed) {
                try await YourAccountChain.lendCalls([(tx.to, tx.data, tx.value)], on: YourAccountOp.ethereum,
                                                     reason: String(localized: "Swap privately on Tacit")) { s in
                    if case .sending = s { await MainActor.run { self.step = .sending } }
                }
            }
            guard case .landed(let hash?, _) = sent.outcome else { away(); return }
            try? await TacitEngine.shared.swapSent(hash: hash)
            step = .done
        } catch let error where followed.id != nil && (error as? YourAccountChain.Failure)?.afterSending != false {
            // Stopped past the hand-off, and no final refusal: one bundler may
            // have taken it.
            away()
        } catch {
            try? await TacitEngine.shared.swapStopped()
            step = .failed(TacitAccount.actWords(error))
        }
    }
}
