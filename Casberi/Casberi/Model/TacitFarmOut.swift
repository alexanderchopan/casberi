import Foundation
import Observation

/// **WITHDRAW FROM A TACIT FARM (user, 2026-11-27: "Yes, skip
/// Join").** Earn's Withdraw, on a farm you are in: the whole position comes
/// out, in Tacit's own three steps (`farm-ops.js`, as Tacit's Earn tab takes
/// them), each signed in the engine with your Tacit key and proved and sent
/// by Tacit's relay:
///
/// 1. **Claim** what the position earned. It lands as wTAC, TAC 1:1. A
///    harvest goes first because an unbond pays out nothing unharvested.
/// 2. **Release** the position's shares as an LP-share note.
/// 3. **Take out** the shares as the pair's two coins, private in Tacit's
///    DeFi pool; the relay's fee comes from the first.
///
/// Nothing is sent from your Casberi account, so there is no Face ID. Each
/// step reads the chain again before it acts, so Try again picks up where the
/// last stopped: a claimed position is not claimed twice, a released one is
/// only taken out. Joining stays on Tacit's site.
@MainActor
@Observable
final class TacitFarmOut {

    static let shared = TacitFarmOut()

    enum Step: Equatable {
        case idle
        case claiming
        case releasing
        case takingOut
        case done
        case failed(String)
    }

    private(set) var step: Step = .idle {
        didSet { Self.followAway(step) }
    }
    /// The farm being left, by its pool's LP-share asset id.
    private(set) var lpAsset: String?
    /// Only what it earned is taken: the position stays in the farm.
    private(set) var earnedOnly = false
    /// What came back: TAC claimed, and the pair's coins by name.
    private(set) var claimedTAC: Double = 0
    private(set) var paid: [String: Double] = [:]
    /// Tacit's relay fee for the take-out, read before you hold: the coin
    /// it comes from and how much; nil until read.
    private(set) var fee: (coin: String, amount: Double)?
    private(set) var feeFor: String?
    /// The same fee as the engine said it: the most the relay takes.
    @ObservationIgnored private var feeUnits: String?
    /// When the steps began, for "Took 2 min 40 s".
    private(set) var startedAt: Date?
    private(set) var tookSeconds: Int?

    /// Reads the fee for leaving `lpAsset` (no key, nothing signed).
    func quote(_ lpAsset: String) async {
        if DemoMode.isActive { fee = ("ETH", 0.0004); feeFor = lpAsset; return }
        guard TacitEngine.shared.isOpen else { return }
        guard let q = try? await TacitEngine.shared.farmQuote(lpAsset: lpAsset),
              let units = TacitEngineWire.number(q.fee) else { return }
        fee = (TacitFarms.coinName(q.ticker), units / pow(10, Double(q.decimals)))
        feeUnits = q.fee
        feeFor = lpAsset
    }

    /// Closes the sheet once the steps start; nil where it stays.
    var onAway: (() -> Void)?
    /// The farm released here whose tokens are not out yet, and the shares it
    /// let go: another try waits for them, as the first did.
    @ObservationIgnored private var toTakeOut: (lpAsset: String, shares: String)?

    private init() {}

    /// Running: Holdings and the sheet say so, and nothing starts it twice.
    var inFlight: Bool {
        switch step {
        case .claiming, .releasing, .takingOut: true
        default: false
        }
    }

    /// The shared run's three steps (`PrivateStepRows`), in Tacit's words.
    static var plan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [
            PrivateSendSteps.Step(key: .checking, running: String(localized: "Claiming what it earned"), done: String(localized: "Claimed what it earned")),
            PrivateSendSteps.Step(key: .signing, running: String(localized: "Releasing your shares"), done: String(localized: "Released your shares")),
            PrivateSendSteps.Step(key: .sent, running: String(localized: "Withdrawing your tokens"), done: String(localized: "Withdrew your tokens")),
        ])
    }

    /// Claiming alone is the first of them, and the only one.
    static var claimPlan: PrivateSendSteps.Plan {
        PrivateSendSteps.Plan(steps: [
            PrivateSendSteps.Step(key: .checking, running: String(localized: "Claiming what it earned"), done: String(localized: "Claimed what it earned")),
        ])
    }

    /// **BEHIND ITS SHEET (as Tacit's other moves):** the steps
    /// ask nobody anything, so once they start the sheet may close and the
    /// capsule hears the rest from here.
    private static func followAway(_ step: Step) {
        let steps = PrivateSendSteps.shared
        guard steps.awayFrom == .tacitFarm else { return }
        switch step {
        case .releasing: steps.mark(.signing, from: .tacitFarm)
        case .takingOut: steps.mark(.sent, from: .tacitFarm)
        case .done: steps.finish(from: .tacitFarm)
        case .failed(let why): steps.fail(why, from: .tacitFarm)
        default: break
        }
    }

    /// **CLAIM WHAT IT EARNED, AND STAY IN.** Tacit's first step alone: the
    /// farm pays what the position earned as wTAC, private in Tacit, and the
    /// position keeps earning.
    func claim(_ lpAsset: String) async {
        guard !inFlight, TacitEngine.shared.isOpen, !DemoMode.isActive else { return }
        TacitAccount.shared.ownMoveStarted()
        self.lpAsset = lpAsset
        earnedOnly = true
        claimedTAC = 0
        paid = [:]
        startedAt = .now
        tookSeconds = nil
        do {
            step = .claiming
            let claimed = try await TacitEngine.shared.farmClaim(lpAsset: lpAsset)
            guard claimed.position else { throw Stop.nothingThere }
            claimedTAC = TacitEngineWire.number(claimed.claimed).map { $0 / TacitFarms.unit } ?? 0
            privateLog("tacitFarm| claimed %.4f TAC, staying in", claimedTAC)
            guard claimedTAC > 0 else { throw Stop.nothingEarned }
            tookSeconds = startedAt.map { Int(Date().timeIntervalSince($0)) }
            step = .done
            notifyDone()
        } catch let stop as Stop {
            step = .failed(stop.words)
            notifyFailed(stop.words)
        } catch {
            let words = Self.words(error)
            step = .failed(words)
            notifyFailed(words)
        }
        if let coSigner = YourAccountFacts.coSigners.first {
            await TacitAccount.shared.readDefiAndFarms(coSigner: coSigner)
        }
    }

    /// Leaves the farm `lpAsset` names: claim, release, take out.
    func leave(_ lpAsset: String) async {
        guard !inFlight, TacitEngine.shared.isOpen, !DemoMode.isActive else { return }
        TacitAccount.shared.ownMoveStarted()
        self.lpAsset = lpAsset
        earnedOnly = false
        claimedTAC = 0
        paid = [:]
        startedAt = .now
        tookSeconds = nil
        // The fee on the page as this began; a later look may read another.
        let shown = feeFor == lpAsset ? feeUnits : nil
        do {
            step = .claiming
            let claimed = try await TacitEngine.shared.farmClaim(lpAsset: lpAsset)
            claimedTAC = TacitEngineWire.number(claimed.claimed).map { $0 / TacitFarms.unit } ?? 0
            privateLog("tacitFarm| claimed %.4f TAC, position %@", claimedTAC, claimed.position ? "yes" : "no")
            step = .releasing
            let released = try await TacitEngine.shared.farmRelease(lpAsset: lpAsset)
            privateLog("tacitFarm| released, position %@", released.position ? "yes" : "no")
            if released.position { toTakeOut = (lpAsset, released.shares) }
            step = .takingOut
            let freed = toTakeOut?.lpAsset == lpAsset ? toTakeOut?.shares : nil
            let out = try await TacitEngine.shared.farmTakeOut(lpAsset: lpAsset, shares: freed, fee: shown)
            privateLog("tacitFarm| took out %d coins, found %@", out.out.count, out.found ? "yes" : "no")
            if !out.found {
                // Released here and not in Tacit's pool yet: still to come
                // out, never said to be out. Otherwise the farm was already left.
                if freed != nil { throw TacitEngineWire.Failure(name: "TakeOut", message: "the released shares are not read yet") }
                throw Stop.nothingThere
            }
            toTakeOut = nil
            for h in out.out { if let a = h.amount { paid[TacitFarms.coinName(h.ticker), default: 0] += a } }
            tookSeconds = startedAt.map { Int(Date().timeIntervalSince($0)) }
            step = .done
            notifyDone()
        } catch let stop as Stop {
            step = .failed(stop.words)
            notifyFailed(stop.words)
        } catch {
            let words = Self.words(error)
            // The new fee is what another try is held to, so it is read first.
            if (error as? TacitEngineWire.Failure)?.name == "FeeRose" { await quote(lpAsset) }
            step = .failed(words)
            notifyFailed(words)
        }
        // What the farm paid back, and the position gone, at once.
        if let coSigner = YourAccountFacts.coSigners.first {
            await TacitAccount.shared.readDefiAndFarms(coSigner: coSigner)
        }
    }

    /// The relay's refusals in plain words; anything else as the engine says it.
    static func words(_ error: Error) -> String {
        guard let f = error as? TacitEngineWire.Failure else { return TacitAccount.words(error) }
        switch f.name {
        case "RelayBusy": return String(localized: "Tacit is busy")
        case "Claim", "Release", "TakeOut": return String(localized: "Tacit didn't finish")
        case "FeeRose": return TacitAccount.actWords(error)
        default: return TacitAccount.words(error)
        }
    }

    enum Stop: Error {
        case nothingThere
        case nothingEarned

        var words: String {
            switch self {
            case .nothingThere: return String(localized: "You're not in this farm anymore")
            case .nothingEarned: return String(localized: "Nothing to claim yet")
            }
        }
    }

    /// The coins that came back, as one line: "0.12 ETH, 240 TAC and 3.4
    /// wTAC". What it earned is wTAC, said as wTAC (user: "if it is wTac we
    /// need to say it").
    var paidWords: String {
        var coins = paid
        if claimedTAC > 0 { coins["wTAC", default: 0] += claimedTAC }
        return ListFormatter.localizedString(byJoining: coins.sorted { $0.key < $1.key }
            .map { "\(TacitAccountRows.amount($0.value)) \($0.key)" })
    }

    private func notifyDone() {
        let body = earnedOnly ? String(localized: "Claimed from the farm: \(paidWords)")
            : paidWords.isEmpty ? String(localized: "Out of the farm") : String(localized: "Out of the farm: \(paidWords)")
        Task { await Notifications.outcome(.readyToUse, id: "tacit:farm:\(Int(Date().timeIntervalSince1970))", place: TacitAccount.name,
                                           body: body, mark: TacitAccount.name) }
    }

    private func notifyFailed(_ words: String) {
        Task { await Notifications.outcome(.moveFailed, id: "tacit:farmfail:\(Int(Date().timeIntervalSince1970))",
                                           place: TacitAccount.name, body: words, mark: TacitAccount.name) }
    }

    /// Done read and closed: the next open starts fresh.
    func finish() {
        guard !inFlight else { return }
        step = .idle
        lpAsset = nil
        earnedOnly = false
        claimedTAC = 0
        paid = [:]
    }

    #if DEBUG
    /// `-tacitFarmSample done|failed`: a finished withdrawal drawn on a
    /// simulator, where no co-signer opens the account. Nothing is sent.
    func sample(_ how: String, lpAsset: String) {
        self.lpAsset = lpAsset
        if how == "failed" {
            step = .failed(Self.words(TacitEngineWire.Failure(name: "RelayBusy", message: "")))
        } else {
            claimedTAC = 3.42
            paid = ["ETH": 0.0512, "TAC": 99.1]
            tookSeconds = 160
            step = .done
        }
    }
    #endif
}
