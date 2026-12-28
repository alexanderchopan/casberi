import Foundation

/// The reads and writes behind Round-ups: the calls a send
/// carries to set its change aside, and the move into your private balance.
/// Every list here goes through your account's one simulated path, and a
/// list that does not check out is dropped, never the send.
extension RoundUpsPot {
    typealias Calls = [(to: String, data: String, value: String)]
    typealias Chain = YourAccountChain

    /// The demo's Round-ups: $6.20 of the $10, set aside.
    static let demoPot = "6200000"

    /// Round-ups as drawn: the demo's, or this phone's, with a first move
    /// still between Base and your private balance (`RoundUpsFirstMove`).
    @MainActor static var shown: String {
        YourAccountDemo.isOn ? demoPot : sum(pot, RoundUpsFirstMove.shared.crossing?.output ?? "0")
    }

    /// What is set aside on Aave, as drawn: a first move has left there.
    static var shownPot: String { YourAccountDemo.isOn ? demoPot : pot }

    /// Change counted and not set aside yet, as drawn.
    static var shownOwed: String { YourAccountDemo.isOn ? "0" : owed }

    /// The figure Round-ups counts toward now, for words.
    @MainActor static var shownTarget: String { shownMoveAt(poolMinimum: RoundUpsFirstMove.shownMinimum) }

    /// **The target as a round dollar (user: "i'd rather it say
    /// just $10. 10.06 is wonky").** The move happens at the pool's minimum
    /// ($10.06 today, the ladder's floor plus its fee); the words say the
    /// dollar it rounds to, "$10", everywhere the target is said — the
    /// sentence, Holdings' Round-ups row, Spending, Move's foot. The cents
    /// are the pool's, not a figure anyone chose.
    @MainActor static var targetWords: String {
        wholeDollars.string(from: NSNumber(value: dollars(shownTarget).rounded())) ?? figure(shownTarget)
    }

    /// "$6.20", "$10": Round-ups' figures, cents shown only when there are any.
    static func figure(_ units: String) -> String {
        let usd = dollars(units)
        let whole = (usd * 100).rounded().truncatingRemainder(dividingBy: 100) == 0
        return (whole ? wholeDollars : cents).string(from: NSNumber(value: usd)) ?? "$\(usd)"
    }

    private static func formatter(digits: Int) -> NumberFormatter {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f
    }
    nonisolated(unsafe) private static let wholeDollars = formatter(digits: 0)
    nonisolated(unsafe) private static let cents = formatter(digits: 2)

    /// Base, as your account's network.
    static var homeNetwork: YourAccountOp.Network? { YourAccountOp.networks.first { $0.chainId == home } }

    // MARK: - Setting the change aside

    /// The calls that set `carry` aside with a send on `net`: on Base,
    /// Aave's approve and supply; elsewhere, Across's approve and deposit
    /// with the handler's message. nil when nothing can go with this send —
    /// under Across's minimum, no quote, a fee past its ceiling — and the
    /// change is owed to the next one.
    static func setAside(_ carry: String, on net: YourAccountOp.Network, account: String) async -> Calls? {
        guard !net.isTest, carries(carry, from: net.chainId), let m = market else { return nil }
        if net.chainId == home {
            guard let calls = AaveLend.lend(carry, in: m, account: account), AaveLend.checked(calls, in: m, account: account) else { return nil }
            return calls.map { ($0.to, $0.data, $0.value) }
        }
        guard acrossCarries(from: net.chainId), let message = message(budget: carry, account: account),
              let url = feesURL(from: net.chainId, amount: carry, account: account, message: message),
              let (data, http) = await IngestSupport.sendRequest(URLRequest(url: url), service: "Your account"),
              http.statusCode == 200,
              let fees = Across.fees(try? JSONSerialization.jsonObject(with: data), from: net.chainId), !fees.tooLow else {
            privateLog("roundUps| no carry from %@ | %@", net.name, carry)
            return nil
        }
        let now = Int(Date().timeIntervalSince1970)
        guard let input = PrivateBridge.input(budget: carry, quotedOutput: fees.outputAmount),
              fees.fillDeadline > now, fees.fillDeadline <= now + Across.maxDeadlineSeconds,
              let calls = calls(from: net.chainId, input: input, budget: carry, fees: fees, message: message, account: account) else {
            privateLog("roundUps| carry refused from %@ | %@", net.name, carry)
            return nil
        }
        return calls.map { ($0.to, SafeABI.hex($0.data), $0.value) }
    }

    // MARK: - The move into your private balance

    /// The move: Round-ups withdrawn from Aave on Base, then the Across
    /// deposit into the private pool on Ethereum, the note proved now.
    struct Move {
        let calls: Calls
        /// The deposit it makes; nil for an account's first move, which
        /// crosses to Ethereum and is finished there (`RoundUpsFirstMove`).
        let ride: PrivateOnEthereum.Ride?
        var first: RoundUpsFirst.Crossing? = nil
        /// What leaves Round-ups' count.
        let moved: String
    }

    /// The account's aUSDC on Base, interest included; nil unread.
    static func aBalance(_ account: String) async -> String? {
        guard let m = market, let net = homeNetwork, let data = AaveLend.lentCall(account: account),
              let bytes = SafeABI.hexBytes(data),
              let answer = try? await Chain.ethCall(net, to: m.aToken, data: bytes), answer.count > 2 else { return nil }
        return AaveLend.decimal(hex: answer)
    }

    /// The move, written for Base. Round-ups is first held to what is there
    /// (`healed`); anything unread or refused throws, and nothing moves.
    /// `adding` is this send's carry, paid from the account's own dollars
    /// beside what Aave gives back; `leaving` is what the send itself takes
    /// of those dollars.
    /// `crossing` is change that just left another network: in the pot, not
    /// on Base yet, so it is never taken out of what you lent there.
    static func move(account: String, adding: String = "0", leaving: String = "0", crossing: String = "0") async throws -> Move {
        let open = await MainActor.run { PrivateMove.available && PrivateOnEthereum.owner != nil }
        guard open, let m = market, let base = homeNetwork else { throw PrivateOnEthereum.Failure.noPool }
        guard let held = await aBalance(account) else {
            throw Chain.Failure(message: String(localized: "Could not read Round-ups on Base"))
        }
        // What is there now moves; a carry still on its way across stays in
        // the pot after the move (`after`), and arrives into Round-ups.
        let kept = healed(pot: YourAccountOp.difference(pot, crossing), aBalance: held)
        guard let w = withdrawal(pot: kept, aBalance: held),
              let out = AaveLend.takeBack(w.amount, all: w.all, in: m, account: account),
              AaveLend.checked(out, in: m, account: account) else { throw PrivateOnEthereum.Failure.noPool }
        let total = sum(w.amount, adding)
        // An account Privacy Pools does not know yet crosses plain and is
        // registered with its deposit. Unread is never "not registered".
        guard let known = await RoundUpsFirstMove.shared.isRegistered(account) else {
            throw Chain.Failure(message: String(localized: "\(YourAccountOp.ethereum.name) did not answer"))
        }
        if !known {
            let half = try await RoundUpsFirstMove.cross(total, account: account)
            return Move(calls: out.map { ($0.to, $0.data, $0.value) } + half.calls, ride: nil, first: half.crossing, moved: sum(kept, adding))
        }
        var ride = try await PrivateBridge.ride(budget: total, from: base, account: account, maxFeeBps: maxFeeBps)
        if let spends = ride.spends, let spare = await Chain.balance(base, YourAccountOp.dollar(on: base), of: account),
           RoundUps.dollarShort(spends: spends, leaving: leaving, held: sum(spare, w.amount)) != nil {
            let least = await MainActor.run { PrivateMoneyStore.shared.roundUpsMinimum.flatMap(PrivateBridge.least) }
            guard let less = feeInside(total: total, spends: spends, least: least) else {
                throw Chain.Failure(message: String(localized: "There was no USDC left on Base for Across's fee"))
            }
            privateLog("roundUps| fee inside | %@ of %@", less, total)
            ride = try await PrivateBridge.ride(budget: less, from: base, account: account, maxFeeBps: maxFeeBps)
        }
        return Move(calls: out.map { ($0.to, $0.data, $0.value) } + ride.calls, ride: ride, moved: sum(kept, adding))
    }

    /// **A PAYMENT NEVER WAITS ON ROUND-UPS (owner, 2026-12-22, a $1 send
    /// still on "Checking" minutes after Face ID).** The move's proof queues
    /// behind whatever Privacy Pools is reading (its sync ran 66 s that
    /// launch), and nothing bounded it. Past `wait` the send goes without
    /// it: the change stays owed and the next send tries again.
    static let wait: TimeInterval = 10

    static func moveInTime(account: String, adding: String, leaving: String) async throws -> Move {
        let made: Result<Move, Error> = await Chain.deadline(wait) {
            do { return .success(try await move(account: account, adding: adding, leaving: leaving)) } catch { return .failure(error) }
        } late: {
            .failure(Chain.Failure(message: String(localized: "\("Privacy Pools") did not answer")))
        }
        return try made.get()
    }

    /// Why a move threw, in words.
    /// No full stop: the lines it stands in end their own sentences.
    @MainActor static func why(_ error: Error) -> String {
        var words = (error as? Chain.Failure)?.message ?? PrivateMove.words(error, network: .ethereum)
        while words.hasSuffix(".") { words.removeLast() }
        return words
    }

    // MARK: - One operation at a time on Base

    /// Payments going out on Base now, a move being followed, and one past
    /// its proof and on its way. A move and a payment sent together would
    /// take the same nonce, and one of them would fail.
    @MainActor static var paying = 0
    @MainActor static var moving = false
    @MainActor static var sending = false

    /// A payment's wait for a move already on its way: `wait` at most.
    @MainActor static func letMoveLand() async {
        let from = Date()
        while sending, Date().timeIntervalSince(from) < wait { try? await Task.sleep(for: .milliseconds(300)) }
    }

    /// The most a move takes to be written: opening Privacy Pools and the
    /// proof are about a minute from cold.
    static let writes: TimeInterval = 180

    /// The change a send on Base just set aside, seen on Aave before it is
    /// withdrawn: a node can be a block behind. The aToken rounds by a unit.
    private static func seen(_ units: String, account: String) async {
        for _ in 0..<5 {
            if let there = await aBalance(account), YourAccountOp.atMost(units, sum(there, "10")) { return }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    /// The move as its own operation on Base, after a send has landed,
    /// under that send's Face ID (the caller sets
    /// `YourAccountKey.ahead` to the tap's `FaceIDAhead.again()`).
    /// Simulated first; refused, it throws and Round-ups stays.
    static func moveAlone(account: String, crossing: String, reason: String) async throws -> (sent: Chain.Sent, move: Move, followed: Chain.Followed) {
        guard let base = homeNetwork else { throw PrivateOnEthereum.Failure.noPool }
        // **A CO-SIGNER REQUIRED ON BASE SIGNS THERE TOO.** This operation is
        // this phone's alone, so where every send needs the co-signer it is
        // not tried: the move rides the next send on Base, which asks both.
        // Read off the threshold: the spend limit this asked
        // before is deleted, and since the co-signer became a switch it missed a co-signer required
        // with no allowance.
        if ((try? await Chain.knownThreshold(base, account)) ?? 1) >= 2 {
            throw Chain.Failure(message: waitsForBase)
        }
        await seen(difference(pot, crossing), account: account)
        let made: Result<Move, Error> = await Chain.deadline(writes) {
            do { return .success(try await move(account: account, leaving: gasRoom, crossing: crossing)) } catch { return .failure(error) }
        } late: {
            .failure(Chain.Failure(message: String(localized: "\("Privacy Pools") did not answer")))
        }
        let mv = try made.get()
        // A payment tapped while this was proving goes first.
        while await MainActor.run(body: { if paying == 0 { sending = true }; return !sending }) {
            try await Task.sleep(for: .milliseconds(300))
        }
        defer { Task { @MainActor in sending = false } }
        let followed = Chain.Followed()
        let sent = try await Chain.$following.withValue(followed) {
            try await Chain.privateCalls(mv.calls, on: base, reason: reason, stage: { _ in })
        }
        return (sent, mv, followed)
    }
}
