import Foundation
import Observation

/// AN ADDRESS ANY WALLET CAN PAY, INTO STARFISH (2026-12-23; owner: "do 1,
/// 2, 3", of three things Starfish can do that Casberi did not).
///
/// A plain Ethereum address for one token, made from your Starfish keys
/// (Tacit's own deposit box). An exchange or anyone's wallet pays it like any
/// other; Casberi sees the money there with no key, says so, and you finish:
/// proved here, sent by Tacit's relay, which is paid out of what arrived.
/// Your account sends nothing. The payment in is public, as any payment to an
/// Ethereum address; what you do in Starfish after it is not.
///
/// **TACIT'S REWARDS ARE A CHOICE, OFF UNTIL YOU MAKE IT.** Tacit pays
/// Starfish depositors in TAC, but credits nothing to a contract account,
/// which yours is. An address can be tied to your co-signer instead, by its
/// signature, before any money reaches it. That tie is public and permanent,
/// so it trades Private for Yours: such addresses have a range of their own
/// in the engine, and an address given without rewards is never a tied one.
@MainActor
@Observable
final class StarfishReceive {

    static let shared = StarfishReceive()
    private init() {}

    enum Phase: Equatable {
        case idle
        case signing
        case reading
        /// Your co-signer signs that this address's deposits count for it.
        case linking
        case ready(address: String, rewards: Bool)
        /// What reaches Starfish at the least, and the most the relay and
        /// Starfish take, all in the token.
        case finish(arrives: Double, tip: Double, fee: Double)
        case finishing
        case done(Double)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// Which token `phase` is about: another's page never shows it.
    private(set) var symbol = "ETH"
    /// Its page was put away: what it was doing ends, and is not shown.
    @ObservationIgnored private var left = false
    /// What was reviewed, still shown while it is signed and proved.
    struct Quote: Equatable { let arrives: Double, tip: Double, fee: Double }
    private(set) var quoted: Quote?
    /// Too little came: said over the address again, so more can go to it.
    private(set) var short: String?

    /// One address holding money, with the ceilings the page showed.
    private struct Due { let n: Int; let maxTip: String; let maxFee: String; let arrives: Double }
    @ObservationIgnored private var due: [Due] = []

    var isBusy: Bool {
        switch phase {
        case .signing, .reading, .linking, .finishing: true
        default: false
        }
    }

    static let service = "Tacit rewards"
    private static let bindURL = URL(string: "https://tacit-points.onrender.com/starfish/box-bind")!

    /// Handed to the relay in the last half hour: what the address still
    /// holds is on its way, never offered twice. Past that it is offered
    /// again, since a send that landed would have emptied it.
    static func onItsWay(_ m: TacitStarfish.Move) -> Bool {
        m.finishedAt.map { Date.now.timeIntervalSince($0) < 30 * 60 } ?? false
    }

    nonisolated static func rowID(_ symbol: String, _ n: Int, _ coSigner: String) -> String { "paid:\(symbol):\(n):\(coSigner.lowercased())" }

    /// Money waiting to be finished in `symbol`.
    func waiting(_ symbol: String) -> Bool {
        TacitStarfish.shared.moves.contains { $0.kind == .paidIn && $0.symbol == symbol && TacitStarfish.shared.shown($0) }
    }

    // MARK: - The address

    /// The address for `symbol`, or what an earlier one holds, to finish.
    func open(symbol: String, rewards: Bool, coSigner: String) async {
        let starfish = TacitStarfish.shared, me = coSigner.lowercased()
        guard !DemoMode.isActive, !isBusy, let asset = TacitStarfish.assets[symbol] else { return }
        // Tacit's wallet does one thing at a time.
        guard !starfish.depositBusy, !starfish.takeOutBusy, !starfish.combineBusy, !starfish.moveBusy else {
            self.symbol = symbol
            phase = .failed(String(localized: "Starfish is finishing another move. Try again in a minute"))
            return
        }
        // Known to hold money, the page offered no choice about rewards.
        let known = waiting(symbol)
        self.symbol = symbol
        left = false
        due = []
        short = nil
        quoted = nil
        do {
            phase = .signing
            let root = try await starfish.key(coSigner) {}
            phase = .reading
            await starfish.readTerms()
            let state = try await TacitEngine.shared.starfishReceiveState(root: root, asset: asset, rewards: rewards)
            let paid = state.waiting.compactMap { b in Self.token(b.held).map { (box: b, held: $0) } }
                .filter { p in !starfish.moves.contains { $0.id == Self.rowID(symbol, p.box.n, me) && Self.onItsWay($0) } }
            // Finished on another phone, or on its way: no longer waiting.
            for m in starfish.moves where m.kind == .paidIn && m.symbol == symbol && m.coSigner == me && m.ready != nil && !paid.contains(where: { Self.rowID(symbol, $0.box.n, me) == m.id }) {
                starfish.update(m.id) { $0.ready = nil }
            }
            // Found by the keys alone, so a new phone shows them too.
            for p in paid { keep(symbol, p.box.n, p.box.address, me, rewards: p.box.rewards == true, ready: p.held) }
            let boxes = paid.map { Paid(n: $0.box.n, address: $0.box.address, held: $0.held, rewards: $0.box.rewards == true) }
            // One too small to finish is shown for more only as what it is:
            // never a tied address where you chose none, nor the reverse.
            if boxes.isEmpty || !quote(symbol, boxes, tip: state.tip, room: state.room, choice: known ? nil : rewards) {
                if rewards { try await link(state.next.address, coSigner: coSigner) }
                keep(symbol, state.next.n, state.next.address, me, rewards: rewards)
                phase = .ready(address: state.next.address, rewards: rewards)
            }
        } catch is CancellationError {
            phase = .idle
        } catch {
            phase = .failed(Self.words(error))
        }
        settle()
        starfish.stopEngineIfIdle()
    }

    /// The page went while this worked: nothing of it stays to be shown.
    private func settle() {
        guard left else { return }
        phase = .idle
        short = nil
        due = []
    }

    /// Kept before it is shown, so one that is given out is always watched.
    private func keep(_ symbol: String, _ n: Int, _ address: String, _ coSigner: String, rewards: Bool? = nil, ready: Double? = nil) {
        let starfish = TacitStarfish.shared, id = Self.rowID(symbol, n, coSigner)
        let old = starfish.moves.first { $0.id == id }
        starfish.add(.init(id: id, kind: .paidIn, symbol: symbol, amount: ready ?? 0, at: .now, box: address.lowercased(), n: n, ready: ready,
                           finishedAt: old?.finishedAt, rewards: rewards ?? old?.rewards, coSigner: coSigner))
    }

    // MARK: - Rewards

    /// What Tacit's rewards service asks an address to sign, byte for byte.
    nonisolated static func rewardsMessage(box: String, address: String) -> String {
        "Tacit Starfish points\nDeposits from box \(box.lowercased()) count for \(address.lowercased())"
    }

    /// Ties `box` to your co-signer. Refused once the address holds or held
    /// anything, so it comes before the address is shown. Asking again for
    /// the same pair is answered yes.
    private func link(_ box: String, coSigner: String) async throws {
        // Signed once: shown again, it needs no second ask.
        if TacitStarfish.shared.moves.contains(where: { $0.kind == .paidIn && $0.box == box.lowercased() && $0.rewards == true && $0.coSigner == coSigner.lowercased() }) { return }
        phase = .linking
        let signature = try await TacitPocket.signRewards(Self.rewardsMessage(box: box, address: coSigner), coSigner: coSigner)
        phase = .reading
        var request = URLRequest(url: Self.bindURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "box": box.lowercased(), "address": coSigner.lowercased(),
            "signature": "0x" + signature.map { String(format: "%02x", $0) }.joined(),
        ])
        guard let (data, http) = await IngestSupport.sendRequest(request, service: Self.service), http.statusCode == 200,
              (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] == nil else {
            throw TacitEngineWire.Failure(name: "Rewards", message: "the rewards service did not take it")
        }
    }

    // MARK: - Finishing

    private struct Paid { let n: Int; let address: String; let held: Double; let rewards: Bool }

    /// False when nothing there can be finished, and none is of the kind
    /// `choice` asks for: a new address is given instead.
    private func quote(_ symbol: String, _ paid: [Paid], tip tipHex: String?, room roomHex: String, choice: Bool?) -> Bool {
        guard let tipHex, let tip = Self.token(tipHex), let tipWei = TacitEngineWire.eth(tipHex).map({ $0 * pow(Decimal(10), 18) }) else {
            phase = .failed(String(localized: "Tacit's relay isn't taking moves right now"))
            return true
        }
        guard let fee = TacitStarfish.shared.terms?.fee[symbol] else {
            phase = .failed(String(localized: "Starfish could not be read"))
            return true
        }
        // Gas can move by the hold: the page shows the most each may take,
        // and past it the engine stops with the money where it is.
        let tipMost = tip * 1.5, feeMost = fee * 1.25
        let maxTip = NSDecimalNumber(decimal: tipWei * Decimal(string: "1.5")!).rounding(accordingToBehavior: Self.whole).stringValue
        let maxFee = String(UInt64((feeMost * 1e8).rounded(.up)))
        // One too small to pay its own way waits for more.
        let worth = paid.filter { $0.held > tipMost + feeMost }
        guard !worth.isEmpty else {
            guard let again = paid.first(where: { choice == nil || $0.rewards == choice }) else { return false }
            short = String(localized: "Too little \(symbol) arrived to pay the fees. Send more to the same address")
            phase = .ready(address: again.address, rewards: again.rewards)
            return true
        }
        let into = worth.reduce(0) { $0 + $1.held }
        if let room = TacitEngineWire.tac(roomHex).map({ NSDecimalNumber(decimal: $0).doubleValue }), into > room {
            phase = .failed(String(localized: "Starfish has room for \(TacitStarfish.amountText(room, symbol)) right now. Your money waits at its address"))
            return true
        }
        due = worth.map { Due(n: $0.n, maxTip: maxTip, maxFee: maxFee, arrives: $0.held - tipMost - feeMost) }
        let count = Double(due.count)
        let q = Quote(arrives: due.reduce(0) { $0 + $1.arrives }, tip: tipMost * count, fee: feeMost * count)
        quoted = q
        phase = .finish(arrives: q.arrives, tip: q.tip, fee: q.fee)
        return true
    }

    private static let whole = NSDecimalNumberHandler(roundingMode: .up, scale: 0, raiseOnExactness: false, raiseOnOverflow: false,
                                                      raiseOnUnderflow: false, raiseOnDivideByZero: false)

    /// Hold: each address proved here and handed to Tacit's relay, which
    /// sends it and is paid from it.
    func finish(symbol: String, coSigner: String) async {
        guard symbol == self.symbol, case .finish(let arrives, let tip, let fee) = phase, !due.isEmpty, let asset = TacitStarfish.assets[symbol] else { return }
        let starfish = TacitStarfish.shared
        var moved = 0.0
        do {
            // The key goes with a trip to the background: asked again.
            let root = try await starfish.key(coSigner) { phase = .signing }
            phase = .finishing
            for d in due {
                let id = Self.rowID(symbol, d.n, coSigner)
                let made = try await TacitEngine.shared.starfishReceiveFinish(root: root, asset: asset, n: d.n, maxTip: d.maxTip, maxFee: d.maxFee)
                // Marked, and its record kept, before it leaves: an app closed
                // part way never offers the same money twice, and can still
                // get back a deposit no block takes.
                starfish.update(id) { $0.finishedAt = .now }
                starfish.add(.init(id: made.id, kind: .add, symbol: symbol, amount: d.arrives, at: .now, reclaim: made.reclaim, from: id))
                // Only a plain no puts it back. No answer at all may still
                // land: `look` reads the address again after a while.
                if (try? await TacitEngine.shared.starfishReceiveSend()) == false {
                    starfish.drop(made.id)
                    starfish.update(id) { $0.finishedAt = nil }
                    throw TacitEngineWire.Failure(name: "RelayNo", message: "the relay did not take it")
                }
                starfish.update(id) { $0.ready = nil }
                moved += d.arrives
            }
            phase = .done(moved)
        } catch is CancellationError {
            phase = moved > 0 ? .done(moved) : .finish(arrives: arrives, tip: tip, fee: fee)
            if moved == 0 { settle(); return }
        } catch {
            // What was handed over stays so; the rest waits at its address.
            phase = moved > 0 ? .done(moved) : .failed(Self.words(error))
        }
        due = []
        settle()
        starfish.stopEngineIfIdle()
    }

    /// One address asked after with no key (`TacitStarfish.watch`): true
    /// once it holds a payment, and you are told the first time.
    func look(_ m: TacitStarfish.Move) async -> Bool {
        guard !Self.onItsWay(m), let asset = TacitStarfish.assets[m.symbol], let address = m.box,
              let b = try? await TacitEngine.shared.starfishReceiveBox(asset: asset, address: address),
              let held = Self.token(b.held) else { return false }
        let starfish = TacitStarfish.shared
        // It may have been finished, or handed over, while this was read.
        guard let now = starfish.moves.first(where: { $0.id == m.id }), !Self.onItsWay(now), phase != .finishing else { return false }
        guard b.ready else {
            // Finished on another phone, or taken while the app was closed.
            if now.ready != nil { starfish.update(m.id) { $0.ready = nil } }
            return false
        }
        // Nothing was ever completed there, so a finish handed over long ago
        // never landed: its row goes, and the money is offered again.
        if now.finishedAt != nil, b.created == false {
            for old in starfish.moves where old.kind == .add && old.from == m.id { starfish.drop(old.id) }
        }
        let told = now.ready != nil
        starfish.update(m.id) { $0.ready = held; $0.finishedAt = nil }
        if told { return true }
        await Notifications.outcome(.moveSent, id: "starfish:\(m.id):\(Int(Date().timeIntervalSince1970))", place: "Starfish",
                                    body: String(localized: "\(TacitStarfish.amountText(held, m.symbol)) arrived. Finish adding it to Starfish"),
                                    mark: TacitAccount.name)
        return true
    }

    /// The page put away, or another token picked.
    func close() {
        if isBusy { left = true; return }
        phase = .idle
        short = nil
        due = []
        TacitStarfish.shared.stopEngineIfIdle()
    }

    func forget() {
        phase = .idle
        short = nil
        due = []
    }

    // MARK: - Words

    /// A token's base units (1e-18, 0x-hex) as an amount.
    private static func token(_ hex: String?) -> Double? {
        hex.flatMap(TacitEngineWire.eth).map { NSDecimalNumber(decimal: $0).doubleValue }
    }

    static func words(_ error: Error) -> String {
        if let f = error as? TacitEngineWire.Failure {
            switch f.name {
            case "RelayMore": return String(localized: "The relay's fee went up. Review it again")
            case "RelayNo": return String(localized: "Tacit's relay didn't take it. Your money is still at its address")
            case "BoxEmpty": return String(localized: "Nothing is waiting there now")
            case "Rewards": return String(localized: "Tacit's rewards didn't answer. Try again, or turn rewards off")
            default: break
            }
            if f.message.contains("more than this page pays") { return String(localized: "Starfish's fee went up. Review it again") }
        }
        return TacitStarfish.depositWords(error)
    }

    #if DEBUG
    /// `-starfishReceiveSample address|rewards|finish`: the page drawn on the
    /// demo, no address anyone could pay, nothing sent.
    func sample(_ how: String) {
        let address = "0x0000000000000000000000000000000000005f15"
        quoted = how == "finish" ? Quote(arrives: 0.0494, tip: 0.0002, fee: 0.0004) : nil
        phase = how == "finish" ? .finish(arrives: 0.0494, tip: 0.0002, fee: 0.0004) : .ready(address: address, rewards: how == "rewards")
    }
    #endif
}
