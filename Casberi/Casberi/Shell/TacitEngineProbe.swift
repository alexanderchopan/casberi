#if DEBUG
import Foundation
import Security

/// `-tacitEngineProbe <step>` — drives the Tacit engine headless and NSLogs
/// `tacitEngine| <step> | <ms> | <detail>`. Read-only: nothing is sent.
///
/// A RANDOM key every run, kept nowhere (an empty account): what is measured
/// is the engine, not anyone's money. `-tacitEngineKey <0x…64 hex>` opens
/// that key's account instead.
/// - `identity` Tacit's own test wallet through `TacitIdentity`: the message
///            recovers its address, its signature makes Tacit's key, and a
///            high-s signature is refused
/// - `load`   start the web view, load the bundle, ask what it carries
/// - `open`   open the account on Ethereum and Robinhood
/// - `read`   find its notes on each network and add them up
/// - `chain`  try the Tacit chain's notes with its key: private TAC
/// - `prove`  quote and prove a deposit of 1 TAC, never handed
/// - `resume` a chain scan, then one resumed from where it stopped
/// - `stretch` a chain scan in kept stretches, against one whole scan
/// - `defi`   read Tacit's DeFi pool with its key: private TAC there
/// - `farmed` the open account's farm positions
/// - `starfish` read Starfish with the open key as its root, then time one proof
/// - `starfishmove` TAC from Tacit's first chain into Starfish, walked with
///            nothing sent: the V1 take-out's fee to a box (keyless), the
///            boxes of a random root, the next box read, the relay's tip,
///            Starfish's TAC room, and a completion of that box proved and
///            stopped at its proof, before Starfish or the relay hears of it
/// - `all`    identity, load, open, read, chain, defi
enum TacitEngineProbe {

    @MainActor
    static func run(_ raw: String) {
        Task { @MainActor in
            let steps: [String] = raw == "all" || raw == "YES"
                ? ["identity", "load", "open", "read", "chain", "defi"]
                : raw.split(separator: ",").map(String.init)
            var key: [UInt8]?
            for step in steps {
                do {
                    switch step {
                    case "identity":
                        log("identity", 0, identityCheck())
                    case "load":
                        let t = Date()
                        try await TacitEngine.shared.start()
                        let info = try await TacitEngine.shared.info()
                        log("load", ms(t), "pool \(info.pool) networks \(info.chains.map(String.init).joined(separator: ","))")
                    case "open":
                        // The engine's reads ride Tor on iOS, and a cold
                        // launch takes about a minute to connect: wait for it
                        // here, so a slow start is not read as a dead node.
                        if TorRoute.available {
                            let began = Date()
                            TorClient.shared.start()
                            while !TorClient.shared.isConnected, Date().timeIntervalSince(began) < 150 {
                                try? await Task.sleep(for: .milliseconds(500))
                            }
                            log("tor", ms(began), TorClient.shared.isConnected ? "connected" : "NOT connected")
                        }
                        let t = Date()
                        let given = UserDefaults.standard.string(forKey: "tacitEngineKey").flatMap(SafeABI.hexBytes)
                        let fromRoot = given?.count == 32
                        let made = try given.flatMap { $0.count == 32 ? $0 : nil } ?? randomKey()
                        key = made
                        let opened = try await TacitEngine.shared.open(key: made)
                        let places = opened.networks.map { "\($0.chainId) receive \($0.receive) \($0.ms) ms" }.joined(separator: " · ")
                        log("open", ms(t), "\(fromRoot ? "given" : "random") key · address \(opened.address.map { "\($0.prefix(14))… (\($0.count) chars)" } ?? "none") · \(places)")
                    case "starfish":
                        // Run after `open`, which waits for Tor. Nothing is
                        // sent: the proof is made and thrown away. With a key
                        // given, a second launch reads the blocks the first kept.
                        let root = try key ?? randomKey()
                        let t = Date()
                        let r = try await TacitEngine.shared.starfishRead(root: root)
                        log("starfish", ms(t), "\(r.held.map { "\($0.symbol) \($0.units)" }.joined(separator: " · ")) · page \(r.ms) ms")
                        let p = Date()
                        let b = try await TacitEngine.shared.starfishTime(root: root)
                        log("starfish", ms(p), "one proof in \(b.proveMs) ms · \(b.memory / 1_048_576) MB · \(b.bytes) bytes")
                    case "starfishmove":
                        // Run after `open`, which waits for Tor. Step one is
                        // Tacit's own private take-out to the box: its fee for
                        // 1 TAC, keyless. Step two, Finish, is proved and
                        // stopped at its proof; any send is refused at the door.
                        let o = try await TacitEngine.shared.outQuote(units: 100_000_000)
                        let root = try randomKey()
                        let t = Date()
                        let d = try await TacitEngine.shared.starfishMoveDry(root: root)
                        let wei = { (x: String) in TacitEngineWire.eth(x).map { "\($0)" } ?? x }
                        let tac = { (x: String) in TacitEngineWire.tac(x).map { "\($0)" } ?? x }
                        log("starfishmove", ms(t), "V1 out fee \(o.fee) · box \(d.next.n) \(AddressTail.short(d.next.address)) holds \(wei(d.next.held)) TAC, made \(d.next.created) · \(d.used) used · room \(tac(d.room)) TAC · relay \(AddressTail.short(d.relay)) tip \(wei(d.tip)) TAC · fee \(d.fee.map(tac) ?? "none") TAC · scan \(d.scanMs) ms")
                        log("starfishmove", ms(t), "\(d.kind ?? "?") proved in \(d.proveMs) ms · \(d.bytes) of \(d.limit) bytes · refused \(d.refused) · NOT SENT")
                    case "read":
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        for network in TacitNetwork.all {
                            let t = Date()
                            do {
                                let r = try await TacitEngine.shared.read(chainId: network.chainId)
                                let balance = TacitEngineWire.eth(r.balance).map { "\($0)" } ?? r.balance
                                let waiting = TacitEngineWire.eth(r.waiting).map { "\($0)" } ?? r.waiting
                                log("read", ms(t), "\(network.name) · balance \(balance) ETH · waiting \(waiting) ETH · \(r.notes) notes · pool \(r.leaves) entries to block \(r.block) behind \(r.behind) · page \(r.ms) ms")
                            } catch {
                                log("read", ms(t), "\(network.name) FAILED \(describe(error))")
                            }
                        }
                    case "reads":
                        // Both networks at once, as `TacitPocket.networks` reads them.
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        let opened = TacitEngineWire.Opened(address: nil, networks: [])
                        let r = await TacitPocket.networks(opened)
                        log("reads", ms(t), r.map { "\($0.network.name) \($0.reading.map { "\($0.ms) ms" } ?? "FAILED")" }.joined(separator: " · "))
                    case "chain":
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        let r = try await TacitEngine.shared.chain()
                        let worth = TacitEngineWire.tac(r.worth).map { "\($0)" } ?? r.worth
                        log("chain", ms(t), "worth \(worth) TAC · \(r.notes) notes, \(r.spent) spent · \(r.leaves) tried · elsewhere \(r.elsewhere) · tacit1 \(r.tacitAddress.map { "\($0.count) chars, a link reads back \(TacitPayLink.request(from: TacitPayLink.link(to: $0)?.absoluteString ?? "")?.to == $0)" } ?? "none") · page \(r.ms) ms")
                    case "both":
                        // The chain and the DeFi pool at once, as opening
                        // Tacit reads them (`TacitAccount.open`).
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        async let c: String = {
                            do { let r = try await TacitEngine.shared.chain(); return "chain \(r.next) tried in \(r.ms) ms" }
                            catch { return "chain FAILED \(describe(error))" }
                        }()
                        async let d: String = {
                            do { let r = try await TacitEngine.shared.defi(); return "defi whole \(r.whole) errors \(r.errors.joined(separator: ",")) in \(r.ms) ms" }
                            catch { return "defi FAILED \(describe(error))" }
                        }()
                        let (cs, ds) = await (c, d)
                        log("both", ms(t), "\(cs) · \(ds)")
                    case "prove":
                        // A deposit of 1 TAC quoted and proved, never handed:
                        // `shieldHand` is not called, nothing is signed.
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        let q = try await TacitEngine.shared.shieldQuote(units: 100_000_000)
                        let p = try await TacitEngine.shared.shieldProve(units: 100_000_000, fee: q.fee)
                        log("prove", ms(t), "fee \(q.sweepFee) arrives \(q.arrives) · proved in \(p.proveMs) ms · inbox \(p.inbox) · value \(p.value) · index \(p.index)")
                    case "race":
                        // The phone's hang (2026-11-25): Make private asked
                        // while the DeFi read was still going. The slot read
                        // now waits for it; this proves alongside it.
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        async let d = TacitEngine.shared.defi()
                        try await Task.sleep(for: .seconds(2))
                        let q = try await TacitEngine.shared.shieldQuote(units: 100_000_000)
                        let p = try await TacitEngine.shared.shieldProve(units: 100_000_000, fee: q.fee)
                        let proved = ms(t)
                        let r = try await d
                        log("race", proved, "proved in \(p.proveMs) ms · index \(p.index) · defi \(r.ms) ms")
                    case "resume":
                        // A scan, then one resumed from where it stopped:
                        // the second tries only what came after.
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        let first = try await TacitEngine.shared.chain()
                        let t2 = Date()
                        let again = try await TacitEngine.shared.chain(from: first.next, known: first.kept)
                        log("resume", ms(t), "first \(first.next) tried in \(first.ms) ms · resumed from \(first.next) to \(again.next) in \(Int(Date().timeIntervalSince(t2) * 1000)) ms · address \(again.chainAddress.prefix(10))… (\(again.chainAddress.count) chars)")
                    case "stretch":
                        // In stretches (`TacitPocket.chainStretch`), each
                        // handed back, then whole: the same end, notes, worth.
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        var from = 0, known: [TacitEngineWire.KeptNote] = [], stretches = 0
                        var last: TacitEngineWire.ChainReading?
                        while stretches < TacitPocket.chainStretches {
                            let r = try await TacitEngine.shared.chain(from: from, known: known, upTo: TacitPocket.chainStretch)
                            stretches += 1; from = r.next; known = r.kept; last = r
                            log("stretch", ms(t), "\(stretches) to \(r.next) · done \(String(describing: r.done)) · \(r.ms) ms")
                            if r.done ?? true { break }
                        }
                        let whole = try await TacitEngine.shared.chain()
                        let same = last?.next == whole.next && last?.worth == whole.worth && last?.notes == whole.notes
                        log("stretch", ms(t), "\(stretches) stretches to \(from) · whole to \(whole.next) · same \(same)")
                    case "pay":
                        // Send privately, read only: this key's own
                        // chain address decoded as a recipient, a malformed one
                        // refused, and the quote for 1 TAC. Nothing is proved.
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        let mine = try await TacitEngine.shared.chain()
                        try await TacitEngine.shared.payCheck(to: mine.chainAddress)
                        var refused = false
                        do { try await TacitEngine.shared.payCheck(to: "tc1" + String(repeating: "0", count: 40)) } catch { refused = true }
                        let q = try await TacitEngine.shared.payQuote(units: 100_000_000)
                        log("pay", ms(t), "own tc1 accepted · malformed refused \(refused) · isTacitAddress \(TacitOut.isTacitAddress(mine.chainAddress)) · fee \(q.fee) · holders \(q.holders) · most \(q.most ?? "unread")")
                    case "keyless":
                        // The fee a send asks BEFORE its account opens:
                        // no key, the keyless quoter, `most` unread.
                        // Run before `open` (2026-12-10: the "Tacit didn't
                        // answer" a user saw may be this quote failing).
                        let t = Date()
                        let o = try await TacitEngine.shared.outQuote(units: 100_000_000)
                        let p = try await TacitEngine.shared.payQuote(units: 100_000_000)
                        log("keyless", ms(t), "out fee \(o.fee) · most \(o.most ?? "unread") · pay fee \(p.fee) · most \(p.most ?? "unread")")
                    case "out":
                        // Back to public, read only: the notes
                        // scanned, the quote for 1 TAC, the most that can go,
                        // and what the contract owes this key's own address.
                        // A random key holds nothing, so nothing is proved.
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        let q = try await TacitEngine.shared.outQuote(units: 100_000_000)
                        let owed = try await TacitEngine.shared.owed("0x000000000000000000000000000000000000dEaD")
                        log("out", ms(t), "fee \(q.fee) · holders \(q.holders) · most \(q.most ?? "unread") · owed to 0x…dEaD \(owed.wei)")
                    case "defi":
                        guard key != nil else { throw TacitEngineWire.Failure(name: "NotOpen", message: "open first") }
                        let t = Date()
                        let r = try await TacitEngine.shared.defi()
                        let worth = TacitEngineWire.tac(r.worth).map { "\($0)" } ?? r.worth
                        log("defi", ms(t), "worth \(worth) TAC · \(r.notes) notes · \(r.leaves) leaves · whole \(r.whole) · passes \(r.passes) · errors \(r.errors.joined(separator: ",")) · page \(r.ms) ms")
                    case "farmed":
                        // Your farm positions, with the open account's key.
                        let t = Date()
                        let r = try await TacitEngine.shared.farmed()
                        log("farmed", ms(t), "\(r.positions.count) positions · page \(r.ms) ms")
                    case "farms":
                        // Keyless: what Earn reads with no account open.
                        let t = Date()
                        let r = try await TacitEngine.shared.farms()
                        log("farms", ms(t), "\(r.pools.count) pools · " + (TacitFarms.reading(r, at: .now)?.pools ?? []).map { "\($0.pair) \(TacitFarms.dayLine($0) ?? "day unread")" }.joined(separator: ", "))
                    case "join":
                        // Keyless: Earn's farm-join quote (2026-12-08), 0.01 ETH
                        // into each farm with ETH on one side, from an empty
                        // address (nothing is held or sent; `over` says so).
                        let farms = try await TacitEngine.shared.farms()
                        for p in farms.pools where p.pair.contains("cETH") {
                            let t = Date()
                            let q = try await TacitEngine.shared.farmJoinQuote(lpAsset: p.lpAsset, wei: "10000000000000000",
                                                                               from: "0x000000000000000000000000000000000000dEaD")
                            let check = q.plan ? TacitFarmCheck.problem(to: TacitFarmCheck.router, value: q.value ?? "", data: "0xc4294fac00", quoted: q.value) : "no plan"
                            log("join", ms(t), "\(p.pair) · plan \(q.plan) · into \(TacitFarmCheck.amount(q.value).map { "\($0)" } ?? "-") ETH · fee \(TacitFarmCheck.amount(q.fee).map { "\($0)" } ?? "-") · cost \(q.cost.map { String(format: "%.1f", $0) } ?? "-")% · ack \(q.ack ?? "none") · over \(q.over ?? false) · own check \(check ?? "passes")")
                        }
                    case "swap":
                        // Keyless: Swap's private choice quote (2026-12-08), 0.01
                        // ETH into each of TAC, USD, BTC, from an empty address.
                        for to in TacitSwap.tokens {
                            let t = Date()
                            let q = try await TacitEngine.shared.swapQuote(to: to, wei: "10000000000000000",
                                                                           from: "0x000000000000000000000000000000000000dEaD")
                            let check = TacitFarmCheck.problem(to: TacitFarmCheck.router, value: q.value, data: "0xc4294fac00", quoted: q.value)
                            log("swap", ms(t), "\(to) · out \(q.out) · tip \(TacitFarmCheck.amount(q.tip).map { "\($0)" } ?? "-") ETH · fee \(TacitFarmCheck.amount(q.fee).map { "\($0)" } ?? "-") ETH · cost \(q.cost.map { String(format: "%.1f", $0) } ?? "-")% · over \(q.over ?? false) · own check \(check ?? "passes")")
                        }
                    case "swapprove":
                        // After `open` (a random account): the whole private
                        // swap up to the send, 0.001 ETH into TAC, Tacit's
                        // relay proving it and the call checked from a
                        // funded address. Nothing is sent (2026-12-08: the
                        // phone sat at "Tacit is preparing the swap").
                        let t = Date()
                        _ = try await TacitEngine.shared.swapQuote(to: "TAC", wei: "1000000000000000",
                                                                   from: "0x000000000000000000000000000000000000dEaD")
                        log("swapprove", ms(t), "quoted")
                        let p = Date()
                        do {
                            let tx = try await TacitEngine.shared.swapStart()
                            log("swapprove", ms(p), "proved · to \(tx.to) · value \(tx.value)")
                        } catch {
                            log("swapprove", ms(p), "failed · \(error)")
                        }
                        try? await TacitEngine.shared.swapStopped()
                    case "joinprove":
                        // After `open`: a farm deposit up to the send, 0.001 ETH
                        // into TAC · ETH, the relay proving the share. Nothing
                        // is sent; the zap is stopped at its transaction.
                        let farms = try await TacitEngine.shared.farms()
                        guard let p = farms.pools.first(where: { $0.pair.contains("cETH") && $0.pair.contains("TAC") }) else {
                            log("joinprove", 0, "no TAC · ETH farm"); break
                        }
                        let t = Date()
                        let q = try await TacitEngine.shared.farmJoinQuote(lpAsset: p.lpAsset, wei: "1000000000000000",
                                                                           from: "0x000000000000000000000000000000000000dEaD")
                        log("joinprove", ms(t), "quoted · plan \(q.plan)")
                        let s = Date()
                        do {
                            let tx = try await TacitEngine.shared.farmJoinStart()
                            log("joinprove", ms(s), "proved · to \(tx.to) · value \(tx.value)")
                        } catch {
                            log("joinprove", ms(s), "failed · \(error)")
                        }
                        try? await TacitEngine.shared.farmJoinStopped()
                    case "warm":
                        // Keyless: Make private's public Wrap logs, read ahead.
                        let t = Date()
                        let r = try await TacitEngine.shared.warm()
                        log("warm", ms(t), "page \(r.ms) ms")
                    default:
                        log(step, 0, "unknown step")
                    }
                } catch {
                    log(step, 0, "FAILED \(describe(error))")
                    break
                }
            }
            await TacitEngine.shared.close()
            TacitEngine.shared.stop()
            log("done", 0, "")
        }
    }

    /// Tacit's own test wallet (`tests/identity-message.test.mjs`): its
    /// address, its signature over the message and the key that makes,
    /// computed with ethers 6 on 2026-11-24.
    private static func identityCheck() -> String {
        let address = "0x2c7536e3605d9c16a7a3d7b1898e529396a65c23"
        let signature = SafeABI.hexBytes("0x39be0db0be35278658a49b95b2291961de3c1ec8ada6ab675fd6af8377d4fd8a726dfaeb9b9cc7c878aa529c16242d84a19ad83d8069866a71a748bcdc8f53ba1c") ?? []
        let want = "f05bf1d9bb3fbe2766822069f56d6abeb47b00ea07c25e9357189dc8dc036f92"
        let recovered = EcRecover.address(digest: TacitIdentity.digest, signature: signature) ?? "none"
        let key = (try? TacitIdentity.key(fromSignature: signature)).map { $0.map { String(format: "%02x", $0) }.joined() } ?? "none"
        // The same signature in its high form: (r, n - s, the other v).
        var high = signature
        if high.count == 65 {
            let n: [UInt8] = [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfe,
                              0xba, 0xae, 0xdc, 0xe6, 0xaf, 0x48, 0xa0, 0x3b, 0xbf, 0xd2, 0x5e, 0x8c, 0xd0, 0x36, 0x41, 0x41]
            var borrow = 0
            for i in stride(from: 31, through: 0, by: -1) {
                let d = Int(n[i]) - Int(high[32 + i]) - borrow
                high[32 + i] = UInt8((d + 256) % 256); borrow = d < 0 ? 1 : 0
            }
            high[64] = high[64] == 27 ? 28 : 27
        }
        let refused: Bool
        do { _ = try TacitIdentity.key(fromSignature: high); refused = false } catch { refused = true }
        let ok = recovered == address && key == want && refused
        return "\(ok ? "ok" : "MISMATCH") · recovers \(recovered == address) · key \(key == want) · high-s refused \(refused)"
    }

    private static func randomKey() throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw TacitEngineWire.Failure(name: "NoRandom", message: "no random bytes")
        }
        return bytes
    }

    private static func describe(_ error: Error) -> String {
        if let failure = error as? TacitEngineWire.Failure { return "\(failure.name): \(failure.message)" }
        return "\(error)"
    }

    private static func ms(_ since: Date) -> Int { Int(Date().timeIntervalSince(since) * 1000) }

    private static func log(_ step: String, _ ms: Int, _ detail: String) {
        NSLog("tacitEngine| %@ | %d | %@", step, ms, detail)
    }
}
#endif
