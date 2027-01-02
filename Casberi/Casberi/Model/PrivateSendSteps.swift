import Foundation
import Observation
import UIKit

/// **THE STEPS A PRIVATE SEND SHOWS.** A private send
/// takes from seconds to a minute: checked, proved or signed on this device,
/// then on its network. Each engine says each step as it happens: Aztec's
/// (`tools/aztec-engine/src/steps.js`: the prover's first command, the
/// node's `sendTx`) and Railgun's, both as one `engineStep` message
/// `{step, kind, sent, reason}`. The screen that started the send draws
/// it: Move's rows (`PrivateStepRows`). Real seconds, never a percentage
/// it cannot know.
///
/// One model for both, so the two private balances read the same (user,
/// 2026-11-09: "i want to make sure we are consistent"). A send's PLAN is
/// its ordered steps: an Aztec send is Checking · Proving · Sent to Aztec, a
/// Railgun move-in Checking · Signing · Sent on Ethereum.
@MainActor
@Observable
final class PrivateSendSteps {
    static let shared = PrivateSendSteps()

    /// Who started the send: Move. The pinned engine also says `app` for an
    /// Aztec app's transaction, which no app can start now (2026-12-06);
    /// that word reads as no kind, and its steps move no run.
    enum Kind: String { case move }

    /// Whose engine proves a send behind its sheet, so only its words reach it.
    /// Whose move a run is. Earn (Aave, Olla) and Tacit go behind their
    /// sheets too: your account's Face ID is drawn over anything.
    /// Tacit is two: Make private (`tacitIn`) and back to public or a send
    /// from Tacit (`tacitOut`), so a failure reopens the right sheet.
    enum Source { case aztec, railgun, privacyPools, poolsSwap, earn, tacitIn, tacitOut, tacitFarm, tacitSwap, tacitJoin, starfishOut, starfishSwap, move }

    /// The engines' step names, as their messages spell them.
    enum Key: String { case checking, proving, signing, sent, screening }

    /// Where the money lands, said by the last step.
    enum Place: Equatable {
        case aztec, ethereum, base

        var sending: String {
            switch self {
            case .aztec: String(localized: "Sending to Aztec")
            case .ethereum: String(localized: "Sending on Ethereum")
            case .base: String(localized: "Sending on Base")
            }
        }

        var sent: String {
            switch self {
            case .aztec: String(localized: "Sent to Aztec")
            case .ethereum: String(localized: "Sent on Ethereum")
            case .base: String(localized: "Sent on Base")
            }
        }
    }

    /// One step: its key, its words while it runs and once it is done.
    struct Step: Equatable {
        let key: Key
        let running: String
        let done: String

        static var checking: Step { Step(key: .checking, running: String(localized: "Checking"), done: String(localized: "Checked")) }
        @MainActor static var proving: Step { Step(key: .proving, running: DeviceWord.proving, done: DeviceWord.proved) }
        static var signing: Step { Step(key: .signing, running: String(localized: "Signing"), done: String(localized: "Signed")) }
        static func sent(_ place: Place) -> Step { Step(key: .sent, running: place.sending, done: place.sent) }
        /// Signing, named for who signs (user: "it didn't say
        /// signs this iphone or cosigner").
        static func signing(onThisPhone: Bool) -> Step {
            onThisPhone
                ? Step(key: .signing, running: String(localized: "Signing on this iPhone"), done: String(localized: "Signed on this iPhone"))
                : Step(key: .signing, running: String(localized: "Your co-signer signs"), done: String(localized: "Your co-signer signed"))
        }
    }

    /// A send's steps, in order. The first is under way from `begin`.
    struct Plan: Equatable {
        let steps: [Step]

        /// It ends on Aztec: its words wear Aztec's ink.
        var isAztec: Bool { steps.last == .sent(.aztec) }

        /// A private send with a proof: Checking · Proving · Sent.
        @MainActor static func send(_ place: Place) -> Plan { Plan(steps: [.checking, .proving, .sent(place)]) }
        /// A move that is signed, not proved: Checking · Signing · Sent.
        static func signed(_ place: Place) -> Plan { Plan(steps: [.checking, .signing, .sent(place)]) }
        /// A move into Aztec: its signing step names who signs.
        static func signed(_ place: Place, onThisPhone: Bool) -> Plan {
            Plan(steps: [.checking, .signing(onThisPhone: onThisPhone), .sent(place)])
        }
    }

    struct Run: Equatable {
        var kind: Kind
        var plan: Plan
        var started: Date
        /// Whose move it is, once its own code has said so.
        var from: Source?
        /// When each step after the first began, as the engine said it.
        var at: [Key: Date] = [:]
        var ended: Date?
        var ok: Bool?
        /// A failure's own words, from the engine (or the caller).
        var reason: String?
        /// The network took the transaction (a failure after that still reached it).
        var reachedNetwork = false
        /// A swap inside your private balance: it is told as
        /// swapped, never as sent.
        var swap = false
        /// Its own code tells you when it ends (Privacy Pools' send, which
        /// notifies by itself): no second notification here.
        var quiet = false
        /// What the run waits on you for ("Ready to sign · tap"): the
        /// capsule says it in place of the step, and does not spin.
        var waitingOnYou: String?
        /// Max's send `part` of `parts`, one note each (2026-11-27).
        var part: Int?
        var parts: Int?
        /// **TAKEN, NOT YET SEEN (improve spec 2026-12-10, item 1).** A
        /// public send the bundler took that the chain has not shown within
        /// its follow: over, but neither landed nor failed, so never the
        /// stamp. Its line says so ("Not seen yet · checking") until
        /// `PublicPending` settles it (`settleUnseen`).
        var unseen: String?

        var isRunning: Bool { ended == nil }

        /// The furthest step the engine has reached; the first until then.
        var currentIndex: Int {
            plan.steps.indices.last { i in i == 0 || at[plan.steps[i].key] != nil } ?? 0
        }

        /// When step `i` began and ended, as far as the engine has said. A
        /// step the engine passed without a word (no proof seen) has none.
        func span(_ i: Int) -> (start: Date?, end: Date?) {
            let start = i == 0 ? started : at[plan.steps[i].key]
            let later = plan.steps.indices.filter { $0 > i }.compactMap { at[plan.steps[$0].key] }.min()
            return (start, later ?? ended)
        }

        /// Whole seconds from the tap to the end, for "Sent privately · 19 s".
        var total: Int? { ended.map { max(1, Int($0.timeIntervalSince(started).rounded())) } }
    }

    private(set) var run: Run? {
        didSet { Self.announceEnd(from: oldValue, to: run) }
    }

    /// A send that just ended tells you, if you are away from Casberi (`Notifications.outcome`): sent or swapped, or that it did not
    /// go through and whether anything left. Said once, by when it started.
    static func announceEnd(from old: Run?, to new: Run?) {
        guard let old, old.isRunning, let new, !new.isRunning, new.started == old.started,
              !new.quiet,
              // One that may have gone says where to look, as a failure after the
              // hand-off does; one waiting for its block waits for `settleUnseen`.
              let ok = new.ok ?? (new.unseen != nil && new.reason != nil ? false : nil) else { return }
        // A private send is one this device PROVES (Aztec's, Railgun's): a
        // move-in or an Aave loan is signed on Ethereum, and is no private send.
        guard new.plan.steps.contains(where: { $0.key == .proving }) else { return }
        let place = new.plan.isAztec || new.from == .aztec ? "Aztec" : "Railgun"
        let id = "send:\(Int(new.started.timeIntervalSince1970))"
        // The body never repeats the headline: where it went, or where the
        // money is now.
        let sent = new.plan.steps.last?.done ?? String(localized: "Sent")
        let body = !ok ? (new.reachedNetwork ? String(localized: "Open Casberi to see where it is")
                                             : String(localized: "Nothing was sent"))
            : new.swap ? String(localized: "Inside Railgun") : sent
        let kind: NotifyKind = !ok ? .moveFailed : new.swap ? .moveSwapped : .moveSent
        Task { await Notifications.outcome(kind, id: id, place: place, body: body, mark: place) }
    }

    /// **A SEND THAT GOES ON BEHIND ITS SHEET.** Once
    /// every ask is answered a private send (within Aztec, or from Railgun
    /// to someone) needs nobody for a minute or two, so its sheet closes and
    /// the run moves here, where the shell's capsule draws it
    /// (`MoveStepCapsule`). Its own slot: a second move started meanwhile
    /// begins in `run` and cannot overwrite it, and its own engine's words
    /// still reach it (`received`, `mark(_:from:)`).
    private(set) var away: Run? {
        didSet {
            Self.announceEnd(from: oldValue, to: away)
            if oldValue?.isRunning == true, away?.isRunning != true, let awayFrom { sentAway[awayFrom]?.over = .now }
        }
    }
    /// Whose engine is proving the send behind the sheet.
    private(set) var awayFrom: Source?
    /// What the toast says once it lands.
    private(set) var awayLanded: String?
    /// What is moving, when the sheet that closed said so itself.
    private(set) var awaySubject: StepSubject?

    /// The caller starts the clock at its tap, before a cold engine has said anything.
    /// Answers with the run's start, which names it to the endings below.
    @discardableResult
    func begin(_ kind: Kind, plan: Plan, from source: Source? = nil, swap: Bool = false, quiet: Bool = false) -> Date {
        let started = Date.now
        run = Run(kind: kind, plan: plan, started: started, from: source, swap: swap, quiet: quiet)
        return started
    }

    /// Max's send `k` of `n`, from `source`'s send: behind the sheet or in it.
    func setPart(_ k: Int, of n: Int, from source: Source) {
        if source == awayFrom, var behind = away, behind.isRunning {
            behind.part = k; behind.parts = n; away = behind
        } else if inSheet(source), var current = run, current.isRunning {
            current.part = k; current.parts = n; run = current
        }
    }

    /// The run a source last sent behind its sheet: when it was over there,
    /// and when that source's own code said how it ended.
    private struct SentAway { let started: Date; var over: Date?; var told: Date? }
    @ObservationIgnored private var sentAway: [Source: SentAway] = [:]
    /// An engine's "done" and its caller's are seconds apart. One never said
    /// is let go after this, or the source's next run could not end.
    private static let lateBy: TimeInterval = 120

    private enum Slot { case behind, sheet, gone }

    /// Where the run an ending is about stands. Two sends can be out at once,
    /// the first behind its sheet and the second in one, and by source alone
    /// one's end was written on the other. `started` (`begin`'s answer) names
    /// the run. Without it the ending is of the run the source last sent
    /// behind its sheet, until it has said so once: an engine's own "done"
    /// comes first, and that run may be over or put away by now. A run that is
    /// over or put away takes no second ending, and neither does another's.
    private func place(_ source: Source, _ started: Date?) -> Slot {
        let last = sentAway[source]
        let late = last?.over.map { Date.now.timeIntervalSince($0) > Self.lateBy } ?? false
        let untold = last.flatMap { $0.told == nil && !late ? $0.started : nil }
        let named = started ?? untold
        if let untold, named == untold { sentAway[source]?.told = .now }
        if let named {
            if away?.started == named { return .behind }
            return run?.started == named ? .sheet : .gone
        }
        guard let run else { return .gone }
        if let from = run.from { return from == source ? .sheet : .gone }
        guard let told = last?.told ?? last?.over else { return .sheet }
        return run.started > told ? .sheet : .gone
    }

    /// Whether the sheet's run may be `source`'s: it is, or never said whose.
    private func inSheet(_ source: Source) -> Bool { run?.from == nil || run?.from == source }

    /// Whether the capsule is saying how `source`'s own send failed.
    func saysFailure(of source: Source) -> Bool { awayFrom == source && away?.reason != nil }

    /// The caller of `finishAway` or `failAway` has said how it ended.
    private func toldAway() {
        guard let awayFrom, sentAway[awayFrom]?.told == nil else { return }
        sentAway[awayFrom]?.told = .now
    }

    /// `source`'s send ended well: behind the sheet if it went there.
    func finish(from source: Source, started: Date? = nil) {
        #if DEBUG && targetEnvironment(simulator)
        PhoneTests.rehearsed(nil)
        #endif
        switch place(source, started) {
        case .behind: finishAway()
        case .sheet: finish()
        case .gone: break
        }
    }

    /// `source`'s send failed: behind the sheet if it went there.
    /// `complete`: the reason already says whether money moved (Railgun's
    /// and Privacy Pools' own sentences). `nothingMoved`: the caller knows
    /// nothing did, whatever step was reached (`MoveFailure`).
    func fail(_ reason: String, from source: Source, started: Date? = nil, complete: Bool = false, nothingMoved: Bool = false, next: String? = nil) {
        #if DEBUG && targetEnvironment(simulator)
        PhoneTests.rehearsed(reason)
        #endif
        switch place(source, started) {
        case .behind: failAway(reason, complete: complete, nothingMoved: nothingMoved, next: next)
        case .sheet: fail(reason, complete: complete, nothingMoved: nothingMoved, next: next)
        case .gone: break
        }
    }

    /// Move's running send leaves its sheet. One at a time: false while
    /// another is still going behind its own.
    @discardableResult
    func sendAway(from source: Source, landed: String, subject: StepSubject? = nil) -> Bool {
        guard var current = run, current.kind == .move, current.isRunning else { return false }
        current.from = source
        guard away?.isRunning != true else {
            // Its next ending is this one's, in the sheet.
            if sentAway[source]?.over != nil { sentAway[source] = nil }
            run = current
            return false
        }
        sentAway[source] = SentAway(started: current.started)
        away = current
        awayFrom = source
        awayLanded = landed
        awaySubject = subject
        run = nil
        return true
    }

    /// Its sheet is open again: the rows there draw it, running or failed.
    /// Never over another send that is still going in the sheet.
    func bringBack() {
        guard let current = away, run?.isRunning != true else { return }
        run = current
        away = nil
        awayFrom = nil
    }

    /// The send behind the sheet failed in the caller's own code.
    func failAway(_ reason: String, complete: Bool = false, nothingMoved: Bool = false, next: String? = nil) {
        #if DEBUG && targetEnvironment(simulator)
        PhoneTests.rehearsed(reason)
        #endif
        toldAway()
        guard var current = away, current.isRunning else { return }
        current.ended = .now
        current.ok = false
        current.reason = complete ? reason
            : MoveFailure.words(reason, reachedNetwork: current.reachedNetwork, nothingMoved: nothingMoved, swap: current.swap, next: next)
        away = Self.unsettled(current)
    }

    /// A failure behind its sheet that may have gone ends as taken and not
    /// seen: headed "Not sent" with Try again under it, it asked for the same
    /// money twice.
    private static func unsettled(_ failed: Run) -> Run {
        guard failed.ok == false, let reason = failed.reason, MoveFailure.mayHaveGone(reason) else { return failed }
        var current = failed
        current.ok = nil
        current.reachedNetwork = true
        current.unseen = reason
        return current
    }

    /// The send behind the sheet came back good and the engine never said so.
    func finishAway() {
        #if DEBUG && targetEnvironment(simulator)
        PhoneTests.rehearsed(nil)
        #endif
        toldAway()
        guard var current = away, current.isRunning else { return }
        current.ended = .now
        current.ok = true
        current.reachedNetwork = true
        away = current
    }

    /// `source`'s send was taken and not seen on chain in time: its run
    /// ends, not landed and not failed, saying `words` (item 1 of the
    /// improve spec, 2026-12-10). No stamp and no notification: those wait
    /// for `settleUnseen`.
    func unseen(_ words: String, from source: Source, started: Date? = nil) {
        func ended(_ run: Run) -> Run {
            var current = run
            current.ended = .now
            current.ok = nil
            current.reachedNetwork = true
            current.unseen = words
            return current
        }
        switch place(source, started) {
        case .behind: if let behind = away, behind.isRunning { away = ended(behind) }
        case .sheet: if let current = run, current.isRunning { run = ended(current) }
        case .gone: break
        }
    }

    /// A run left unseen, settled: landed (`ok` true, the stamp), failed
    /// (`reason`), or still unknown (new `words`). Matched by its start,
    /// behind the sheet or in it; a run put away meanwhile stays away.
    func settleUnseen(started: Date, ok: Bool?, words: String? = nil) {
        func settled(_ run: Run) -> Run {
            var current = run
            current.ok = ok
            current.unseen = ok == nil ? (words ?? current.unseen) : nil
            if ok == false { current.reason = words }
            return current
        }
        if let behind = away, behind.started == started, behind.unseen != nil { away = settled(behind) }
        else if let current = run, current.started == started, current.unseen != nil { run = settled(current) }
    }

    /// The toast has said it landed, or a failure was opened.
    func clearAway() {
        away = nil
        awayFrom = nil
        awayLanded = nil
        awaySubject = nil
    }

    /// One `engineStep` message from Aztec's engine, for the plan of the
    /// send that asked it.
    func received(_ body: [String: Any], plan: Plan) {
        guard let step = body["step"] as? String, let kind = Kind(rawValue: body["kind"] as? String ?? "") else { return }
        // The engine's words about a send behind its sheet go to it there,
        // and only its own engine's.
        if let behind = away, awayFrom == .aztec, behind.kind == kind, behind.isRunning {
            if step != "checking" { away = Self.unsettled(Self.advanced(behind, step: step, body: body)) }
            return
        }
        if step == "checking" {
            // The caller's own tap already started this run; anything else is a new send.
            if let run, run.kind == kind, run.isRunning { return }
            run = Run(kind: kind, plan: plan, started: .now)
            return
        }
        guard let current = run, current.kind == kind, current.isRunning else { return }
        run = Self.advanced(current, step: step, body: body)
    }

    /// One step's word applied to a run: a step reached, or its end.
    static func advanced(_ run: Run, step: String, body: [String: Any]) -> Run {
        var current = run
        switch step {
        case "done", "failed":
            current.ended = .now
            current.ok = step == "done"
            if body["sent"] as? Bool == true { current.reachedNetwork = true }
            // An engine's failure says whether money moved too (`MoveFailure`).
            if step == "failed" {
                current.reason = (body["reason"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    .map { MoveFailure.words($0, reachedNetwork: current.reachedNetwork, nothingMoved: false, swap: current.swap) }
            }
        default:
            guard let key = Key(rawValue: step), current.plan.steps.contains(where: { $0.key == key }) else { return run }
            current.at[key] = current.at[key] ?? .now
            if key == .sent { current.reachedNetwork = true }
        }
        return current
    }

    /// A step reached, said by the caller (a send its own Swift drives, like
    /// a Shield deposit signed by Your account) or by an engine that names
    /// itself. An engine's word goes to its send behind the sheet while one
    /// is going; a caller's is always about the sheet's own run, never the
    /// one behind it.
    func mark(_ key: Key, from source: Source? = nil) {
        if let source, source == awayFrom, let behind = away, behind.isRunning {
            away = Self.advanced(behind, step: key.rawValue, body: [:])
            return
        }
        if let source, !inSheet(source) { return }
        guard let current = run, current.isRunning, key != .checking else { return }
        run = Self.advanced(current, step: key.rawValue, body: [:])
    }

    /// The run waits on you, or no longer does: behind its sheet or in it.
    func waitOnYou(_ words: String?, from source: Source) {
        if source == awayFrom, var behind = away, behind.isRunning { behind.waitingOnYou = words; away = behind }
        else if inSheet(source), var current = run, current.isRunning { current.waitingOnYou = words; run = current }
    }

    /// The caller's own success, of the sheet's own run.
    func finish() {
        guard let current = run, current.isRunning else { return }
        run = Self.advanced(current, step: "done", body: [:])
    }

    /// The caller is starting a new send: a finished run of its kind goes.
    func forget(_ kind: Kind) {
        if run?.kind == kind, run?.isRunning == false { run = nil }
    }

    /// The caller's own failure (Face ID refused, a check before the engine).
    func fail(_ reason: String, complete: Bool = false, nothingMoved: Bool = false, next: String? = nil) {
        guard var current = run, current.isRunning else { return }
        current.ended = .now
        current.ok = false
        current.reason = complete ? reason
            : MoveFailure.words(reason, reachedNetwork: current.reachedNetwork, nothingMoved: nothingMoved, swap: current.swap, next: next)
        run = current
    }

    /// The person put a failure away.
    func clear() { run = nil }

    /// A sheet that draws its own failure line draws the run's, which says
    /// whether money moved; its own words when no run carries one.
    func shown(_ why: String) -> String {
        if let run, run.ok == false, let reason = run.reason { return reason }
        if let away, away.ok != true, let reason = away.reason { return reason }
        return why
    }

    /// **A SEND THAT SAID SENT, THEN REVERTED ON ETHEREUM (0xBow website-v2
    /// #125).** `source`'s finished run, behind the sheet or in it, turns to
    /// a failure with `reason`; a run already put away stays away.
    func reverted(_ reason: String, from source: Source) {
        if source == awayFrom, var behind = away, behind.ended != nil, behind.ok == true {
            behind.ok = false; behind.reason = reason; away = behind
        } else if inSheet(source), var current = run, current.kind == .move, current.ended != nil, current.ok == true {
            current.ok = false; current.reason = reason; run = current
        }
    }
}

/// Who a send behind its sheet is to, how much, and whose mark it wears:
/// the card is the Activity row the send is about to become.
struct StepSubject: Equatable {
    /// The other side, or the pair when the money stays yours.
    var name: String
    /// The money, signed as Activity signs it; nil where none is known.
    var amount: String? = nil
    /// An app's or a place's mark, by its catalogue name (a squircle).
    var brand: String? = nil
    /// A network's bundled mark (a circle).
    var network: String? = nil
    /// That network, by name.
    var networkName: String? = nil
}

/// **THIS DEVICE, BY NAME.** "Preparing on this iPhone" is wrong on
/// an iPad and a Mac, and "your phone" is wrong on both too. Whole strings,
/// never a phrase pieced together, so every language reads right.
enum DeviceWord {
    enum Kind { case phone, pad, mac }

    @MainActor static var kind: Kind {
        if ProcessInfo.processInfo.isMacCatalystApp || ProcessInfo.processInfo.isiOSAppOnMac { return .mac }
        return UIDevice.current.userInterfaceIdiom == .pad ? .pad : .phone
    }

    @MainActor static var proving: String {
        switch kind {
        case .phone: String(localized: "Preparing on this iPhone")
        case .pad: String(localized: "Preparing on this iPad")
        case .mac: String(localized: "Preparing on this Mac")
        }
    }

    @MainActor static var proved: String {
        switch kind {
        case .phone: String(localized: "Prepared on this iPhone")
        case .pad: String(localized: "Prepared on this iPad")
        case .mac: String(localized: "Prepared on this Mac")
        }
    }
}
