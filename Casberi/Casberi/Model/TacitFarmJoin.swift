import Foundation

/// **ETH INTO A TACIT FARM, FROM YOUR ACCOUNT (2026-12-08).** Tacit's own zap
/// (`tools/tacit-engine`, `farm/zap.js`), in three steps: Tacit's relay
/// proves your share note while nothing has left; your account sends one
/// transaction to Tacit's router (Face ID, and your co-signer when the
/// account needs both keys), which adds the ETH to the pool, shields the
/// share and settles its proof; the relay then bonds the share to the farm.
/// The quote needs no key; the account opens at the hold.
@MainActor @Observable
final class TacitFarmJoin {
    static let shared = TacitFarmJoin()

    enum Step: Equatable {
        case ready, quoting, opening, proving, signing, sending, bonding, done
        /// Sent, and Tacit has not said it landed: the ETH is a private share
        /// either way, which the next reading shows.
        case away
        case failed(String)
    }

    private(set) var step: Step = .ready {
        didSet { if step != oldValue { Self.follow(step) } }
    }
    /// Closes Move once Tacit starts proving; nil where the page stays.
    var onAway: (() -> Void)?
    /// The farm as its row says it ("TAC · ETH"), for the slip.
    var name: String?
    private(set) var quote: TacitEngineWire.FarmJoinQuote?
    /// The farm and amount the quote is for.
    private(set) var lpAsset: String?
    private(set) var eth = ""
    /// The ETH went in and its share was not bonded: the page offers no
    /// second deposit in its place.
    private(set) var unbonded = false

    /// What the farm's row in Earn held as the deposit began, in dollars.
    private var before: Double = 0
    /// Its row in Earn's table.
    static func row(_ lpAsset: String) -> String { "earn|farm|" + lpAsset }

    private init() {}

    var busy: Bool {
        switch step {
        case .opening, .proving, .signing, .sending, .bonding: true
        default: false
        }
    }

    func reset() {
        guard !busy else { return }
        step = .ready; quote = nil; lpAsset = nil; eth = ""; unbonded = false
    }

    /// What `eth` of ETH buys in the farm whose share is `lpAsset`, priced
    /// against the market (`TacitAccount.farmMarket`).
    func quote(lpAsset: String, eth: String) async {
        guard !busy, let wei = TacitFarmCheck.wei(eth), let from = TacitWalk.account else {
            quote = nil; return
        }
        self.lpAsset = lpAsset; self.eth = eth
        unbonded = false
        step = .quoting
        do {
            let q = try await Self.quoted(lpAsset: lpAsset, wei: wei, from: from)
            guard self.lpAsset == lpAsset, self.eth == eth else { return }
            quote = q
            step = .ready
        } catch {
            quote = nil
            step = .failed(TacitAccount.words(error))
        }
    }

    private static func quoted(lpAsset: String, wei: String, from: String) async throws -> TacitEngineWire.FarmJoinQuote {
        let m = TacitAccount.shared.farmMarket
        return try await TacitEngine.shared.farmJoinQuote(lpAsset: lpAsset, wei: wei, from: from,
                                                          tacEth: m.tacEth, ethUsd: m.ethUsd, btcUsd: m.btcUsd)
    }

    /// The whole of it, once you have seen the quote and acknowledged what it
    /// gives up. Nothing leaves your account until the share is proved and
    /// its transaction checks out against the quote.
    /// The slip's three steps (`MoveSlip`), in Tacit's words.
    static var plan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [
            PrivateSendSteps.Step(key: .proving, running: String(localized: "Tacit is checking your share"), done: String(localized: "Tacit checked your share")),
            .signing,
            PrivateSendSteps.Step(key: .sent, running: String(localized: "Depositing in the farm"), done: String(localized: "In the farm")),
        ])
    }

    /// **A SLIP, AS EVERY MOVE (user, 2026-12-08):** once Tacit is proving,
    /// nothing asks you but Face ID; the page goes behind.
    private static func follow(_ step: Step) {
        let steps = PrivateSendSteps.shared
        switch step {
        case .proving:
            let account = TacitAccount.shared
            shared.before = account.reading?.farmed?.first { $0.lpAsset == shared.lpAsset && $0.loose != true }
                .flatMap { account.farmUSD($0) } ?? 0
            steps.forget(.move)
            steps.begin(.move, plan: plan, quiet: true)
            if let onAway = shared.onAway, steps.sendAway(from: .tacitJoin, landed: String(localized: "In Tacit's farm")) {
                onAway()
            }
        case .signing: steps.mark(.signing, from: .tacitJoin)
        case .sending, .bonding: steps.mark(.sent, from: .tacitJoin)
        case .done:
            if let lp = shared.lpAsset {
                EarnLanding.shared.paid(into: row(lp), before: shared.before, added: (Double(shared.eth) ?? 0) * TacitAccount.shared.farmMarket.ethUsd)
            }
            steps.finish(from: .tacitJoin)
        // Not seen in the farm: never said to be in it.
        case .away: steps.unseen(String(localized: "Sent. It shows once Tacit sees it"), from: .tacitJoin)
        case .failed(let why): steps.fail(why, from: .tacitJoin)
        default: break
        }
    }

    func join(coSigner: String) async {
        guard !TacitWalk.on, case .ready = step, let lpAsset, let shown = quote, shown.plan,
              let wei = TacitFarmCheck.wei(eth), let from = YourAccountKey.address else { return }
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
        var landed = false
        do {
            // Opening clears the engine's quote: asked again, and held to the
            // one you saw (the start checks the pool against it once more).
            let again = try await Self.quoted(lpAsset: lpAsset, wei: wei, from: from)
            guard again.plan, let a = TacitFarmCheck.amount(again.value), let b = TacitFarmCheck.amount(shown.value),
                  a <= b + b / TacitFarmCheck.slack else {
                step = .failed(String(localized: "The pool moved since the quote. Check the new figures")); quote = again; return
            }
            step = .proving
            let tx = try await TacitEngine.shared.farmJoinStart()
            if let problem = TacitFarmCheck.problem(to: tx.to, value: tx.value, data: tx.data, quoted: shown.value) {
                try? await TacitEngine.shared.farmJoinStopped()
                step = .failed(problem); return
            }
            step = .signing
            let sent = try await YourAccountChain.lendCalls([(tx.to, tx.data, tx.value)], on: YourAccountOp.ethereum,
                                                            reason: String(localized: "Farm on Tacit")) { s in
                if case .sending = s { await MainActor.run { self.step = .sending } }
            }
            guard case .landed(let hash?, _) = sent.outcome else {
                // Taken and not yet seen, or no hash: Tacit's zap cannot follow
                // it, and the share is yours either way.
                try? await TacitEngine.shared.farmJoinStopped()
                step = .away; return
            }
            landed = true
            try await TacitEngine.shared.farmJoinSent(hash: hash)
            step = .bonding
            try await follow()
        } catch {
            // Tacit's page stopped with the ETH already in: the next reading
            // shows the share, so this is no failure to try again.
            if landed { step = .away; return }
            try? await TacitEngine.shared.farmJoinStopped()
            step = .failed(TacitAccount.words(error))
        }
    }

    /// The zap's steps after the send, every 5 s, for at most 35 minutes
    /// (Tacit follows a bond for half an hour).
    private func follow() async throws {
        for _ in 0..<420 {
            let s = try await TacitEngine.shared.farmJoinStatus()
            if s.done != nil { step = .done; return }
            if let error = s.error {
                // Only asked of once the transaction landed, so whatever
                // stopped, the ETH has gone in.
                unbonded = true
                step = .failed(s.share == true
                    ? String(localized: "Your ETH is a private share, not yet bonded. Try later")
                    : error)
                return
            }
            try await Task.sleep(for: followWait(5))
        }
        step = .away
    }
}
