import Foundation

/// AN EXISTING TACIT ACCOUNT, READ.
///
/// Casberi makes no Tacit account. It opens one a person already has, with
/// the key that account's own wallet makes by signing Tacit's message
/// (`TacitIdentity`), and reads it: the address, each network's receive
/// address, and what its notes add up to. Nothing here sends.
@MainActor
enum TacitPocket {

    /// One network's reading, with its receive address beside it.
    struct NetworkReading: Equatable {
        let network: TacitNetwork
        let receive: String
        /// nil when the network could not be read; the account still stands.
        let reading: TacitEngineWire.Reading?
        let error: String?
    }

    /// The key of the Tacit account `coSigner` opens: your co-signer's own
    /// wallet signs Tacit's message once, over a pairing of its own that asks
    /// for that one method (`YourAccountSignerLink.signForApp`), and the
    /// answer must recover to the co-signer or nothing is derived.
    ///
    /// ONE signature, where Tacit's site asks twice the first time. Its
    /// second ask guards money sent to a key the wallet cannot make again;
    /// Casberi only reads, so a wallet that signs differently each time shows
    /// an empty account and loses nothing. Anything that SENDS to the account
    /// must ask twice first, as Tacit does.
    ///
    /// The key is returned, never stored: it lives in the engine's page for
    /// as long as the account is open.
    static func signIn(coSigner: String) async throws -> [UInt8] {
        let signature = try await SignerRequestSheet.asking(
            signer: coSigner, title: String(localized: "Your co-signer opens your Tacit account")) { ask in
            try await YourAccountSignerLink.signForApp(
                method: "personal_sign", params: [TacitIdentity.messageHex, coSigner],
                digest: TacitIdentity.digest, signer: coSigner,
                resend: ask.resends, sent: { ask.ask(kept: $0) },
                show: { ask.pair($0); ShieldBridge.openCoSignerWallet(coSigner, onto: $0) })
        }
        return try TacitIdentity.key(fromSignature: signature)
    }

    /// The root of the Starfish account `coSigner` opens, as `signIn` makes
    /// Tacit's key: one signature of Starfish's own message, checked against
    /// the co-signer, never stored.
    static func signInStarfish(coSigner: String) async throws -> [UInt8] {
        let signature = try await SignerRequestSheet.asking(
            signer: coSigner, title: String(localized: "Your co-signer opens your Starfish account")) { ask in
            try await YourAccountSignerLink.signForApp(
                method: "personal_sign", params: [TacitIdentity.starfishMessageHex, coSigner],
                digest: TacitIdentity.starfishDigest, signer: coSigner,
                resend: ask.resends, sent: { ask.ask(kept: $0) },
                show: { ask.pair($0); ShieldBridge.openCoSignerWallet(coSigner, onto: $0) })
        }
        return try TacitIdentity.starfishRoot(fromSignature: signature)
    }

    /// Your co-signer's word that one address's deposits count for it, for
    /// Tacit's rewards (`StarfishReceive.link`): signed as the others are, and
    /// checked against it. It opens nothing and is no key.
    static func signRewards(_ message: String, coSigner: String) async throws -> [UInt8] {
        try await SignerRequestSheet.asking(
            signer: coSigner, title: String(localized: "Your co-signer turns on Tacit's rewards")) { ask in
            try await YourAccountSignerLink.signForApp(
                method: "personal_sign",
                params: ["0x" + Array(message.utf8).map { String(format: "%02x", $0) }.joined(), coSigner],
                digest: TacitIdentity.digest(of: message), signer: coSigner,
                resend: ask.resends, sent: { ask.ask(kept: $0) },
                show: { ask.pair($0); ShieldBridge.openCoSignerWallet(coSigner, onto: $0) })
        }
    }

    /// Opens the account `key` belongs to on every network.
    static func open(key: [UInt8], networks: [TacitNetwork] = TacitNetwork.all) async throws -> TacitEngineWire.Opened {
        let opened = try await TacitEngine.shared.open(key: key, networks: networks)
        guard opened.address != nil else {
            throw TacitEngineWire.Failure(name: "NotOpen", message: "no network opened")
        }
        return opened
    }

    /// Each network's private ETH, side by side: each is its own wallet in
    /// the page, and every one waits on the network, not on the page. A
    /// network that does not answer is reported, not thrown.
    static func networks(_ opened: TacitEngineWire.Opened, networks: [TacitNetwork] = TacitNetwork.all) async -> [NetworkReading] {
        await withTaskGroup(of: (Int, NetworkReading).self) { group in
            for (i, network) in networks.enumerated() {
                let receive = opened.networks.first { $0.chainId == network.chainId }?.receive ?? ""
                group.addTask { @MainActor in
                    do {
                        let reading = try await TacitEngine.shared.read(chainId: network.chainId)
                        return (i, NetworkReading(network: network, receive: receive, reading: reading, error: nil))
                    } catch {
                        return (i, NetworkReading(network: network, receive: receive, reading: nil, error: describe(error)))
                    }
                }
            }
            var out: [(Int, NetworkReading)] = []
            for await r in group { out.append(r) }
            return out.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// The Tacit chain, from where the last scan stopped (`TacitChainScan`);
    /// what it found is kept for the next. nil when it could not be read.
    /// Notes a stretch tries: about ten seconds' worth on a phone through
    /// Tor. The cap only stops a leader that never says it is done.
    static let chainStretch = 2_000
    static let chainStretches = 200

    static func chain(coSigner: String) async -> TacitEngineWire.ChainReading? {
        var kept = TacitChainScan.load(coSigner)
        do {
            // **IN STRETCHES, EACH KEPT (user, 2026-12-01: "my tacit balance
            // isn't showing up and i disconnected and reconnected").** A scan
            // from the start is thousands of notes through Tor, minutes on a
            // phone; read whole, iOS ending it part way lost all of it, and
            // the next open began again from nothing.
            for _ in 0..<Self.chainStretches {
                let read = try await TacitEngine.shared.chain(from: kept?.next ?? 0, known: kept?.notes ?? [],
                                                              upTo: Self.chainStretch)
                kept = .init(next: read.next, notes: read.kept)
                TacitChainScan.save(kept!, for: coSigner)
                if read.done ?? true { return read }
            }
            NSLog("tacitEngine| chain | stopped at %d stretches", Self.chainStretches)
            return nil
        } catch {
            NSLog("tacitEngine| chain | FAILED %@", describe(error))
            return nil
        }
    }

    /// More outputs than this at the address is not a person's TAC: not read.
    static let bitcoinMostOutputs = 300

    /// **TAC ON BITCOIN, READ ONLY.** Tacit's first home is Bitcoin, and the
    /// same key holds TAC there at its own Bitcoin address. This asks a
    /// public explorer what that address holds and each output's
    /// transaction, and the engine opens them with the key. A note counts
    /// only when Tacit's set of live notes, checked against the pool on
    /// Ethereum, holds it at the commitment the key opens, so neither the
    /// explorer nor Tacit's server can add to the figure; either can still
    /// leave a note out. Nothing is signed: no bitcoin and no note can move.
    /// The explorer learns the address is being looked at, through Tor.
    /// nil when it could not be read whole.
    static func bitcoinSide() async -> BitcoinSide? {
        do {
            let address = try await TacitEngine.shared.bitcoinAddress()
            for host in BitcoinBridge.hosts {
                guard let utxos = await IngestSupport.getJSON("\(host)/address/\(address)/utxo") as? [[String: Any]] else { continue }
                guard utxos.count <= bitcoinMostOutputs else { NSLog("tacitEngine| bitcoin | %d outputs, not read", utxos.count); return nil }
                if utxos.isEmpty { return BitcoinSide(tac: 0, btc: 0, tokens: []) }
                guard let txText = await transactions(Set(utxos.compactMap { $0["txid"] as? String }), host: host),
                      let u = try? JSONSerialization.data(withJSONObject: utxos), let utxoText = String(data: u, encoding: .utf8) else { return nil }
                let read = try await TacitEngine.shared.bitcoinTac(utxos: utxoText, txs: txText)
                NSLog("tacitEngine| bitcoin | %d notes counted, %d not in Tacit's set, %d unread, %d other tokens, %d unnamed, attested %@",
                      read.notes, read.unverifiedNotes, read.unread, read.others.count, read.unnamed, read.attested ? "yes" : "no")
                // The bitcoin is the explorer's own figure and needs no set.
                let btc = TacitEngineWire.eth(read.sats).map { NSDecimalNumber(decimal: $0 * pow(Decimal(10), 10)).doubleValue } ?? 0
                guard read.attested, let tac = TacitEngineWire.tac(read.units).map({ NSDecimalNumber(decimal: $0).doubleValue }) else { return nil }
                var tokens: [TacitAccount.BitcoinToken] = []
                if !read.others.isEmpty, let made = await transactions(Set(read.others.map(\.etchTxid)), host: host),
                   let names = try? await TacitEngine.shared.bitcoinTokenNames(read.others, txs: made) {
                    for o in read.others {
                        guard let name = names.first(where: { $0.asset == o.asset }), let wei = TacitEngineWire.eth(o.units) else { continue }
                        let amount = NSDecimalNumber(decimal: wei * pow(Decimal(10), 18 - name.decimals)).doubleValue
                        if amount > 0 { tokens.append(.init(name: name.ticker, amount: amount)) }
                    }
                }
                return BitcoinSide(tac: tac, btc: btc, tokens: tokens)
            }
            return nil
        } catch {
            NSLog("tacitEngine| bitcoin | FAILED %@", describe(error))
            return nil
        }
    }

    /// What the key holds on Bitcoin, read and never moved: TAC, the bitcoin
    /// at its address, and any other Tacit token whose name Bitcoin gives.
    struct BitcoinSide { let tac: Double; let btc: Double; let tokens: [TacitAccount.BitcoinToken] }

    /// The explorer's JSON for each transaction, as one JSON array's text;
    /// nil when any is missing, so nothing is read from part of them.
    private static func transactions(_ ids: Set<String>, host: String) async -> String? {
        var txs: [Any] = []
        for id in ids {
            guard let tx = await IngestSupport.getJSON("\(host)/tx/\(id)") as? [String: Any] else { return nil }
            txs.append(tx)
        }
        guard let t = try? JSONSerialization.data(withJSONObject: txs) else { return nil }
        return String(data: t, encoding: .utf8)
    }

    /// Tacit's DeFi pool, where a chain deposit the chain does not take goes
    /// back to. A read that stopped part way is not a reading; `cbtc` is the
    /// pool's Bitcoin, read off Bitcoin explorers the engine does not reach,
    /// and its error says nothing about TAC.
    static func defi() async -> TacitEngineWire.DefiReading? {
        do {
            let read = try await TacitEngine.shared.defi()
            if read.whole, read.errors.allSatisfy({ $0 == "cbtc" }) { return read }
            NSLog("tacitEngine| defi | partial, errors %@", read.errors.joined(separator: ","))
            return nil
        } catch {
            NSLog("tacitEngine| defi | FAILED %@", describe(error))
            return nil
        }
    }

    /// Tacit's farms, priced from their own pools; nil when the
    /// farm program did not answer.
    static func farms() async -> TacitFarms.Reading? {
        do {
            let read = try await TacitEngine.shared.farms()
            NSLog("tacitEngine| farms | %d pools, %d ms", read.pools.count, read.ms)
            return TacitFarms.reading(read, at: .now)
        } catch {
            NSLog("tacitEngine| farms | FAILED %@", describe(error))
            return nil
        }
    }

    /// The open account's farm positions; nil when they could not be read.
    static func farmed() async -> [TacitFarms.Position]? {
        do {
            let read = try await TacitEngine.shared.farmed()
            NSLog("tacitEngine| farmed | %d positions, %d ms", read.positions.count, read.ms)
            return read.positions.compactMap(TacitFarms.position)
        } catch {
            NSLog("tacitEngine| farmed | FAILED %@", describe(error))
            return nil
        }
    }

    private static func describe(_ error: Error) -> String {
        (error as? TacitEngineWire.Failure).map { "\($0.name): \($0.message)" } ?? "\(error)"
    }

    // MARK: - Public TAC

    /// TAC, Tacit's token on Ethereum (18 decimals): `ADDR.tac` in Tacit's
    /// own deployments file, its symbol and decimals read on 2026-11-24.
    static let tacToken = "0xA1313eb9f3A445606D9583bcAc3ebeB56a858279"

    /// The TAC `wallet` holds in public: what Tacit's own page calls Public
    /// (the connected wallet's balance, `readPublicTac`). One `balanceOf` at
    /// the Ethereum node the engine already reads, through the same funnel.
    /// nil when the node did not answer.
    static func publicTAC(of wallet: String) async -> Double? {
        let hex = wallet.lowercased().dropFirst(wallet.hasPrefix("0x") || wallet.hasPrefix("0X") ? 2 : 0)
        guard hex.count == 40, hex.allSatisfy(\.isHexDigit),
              let url = URL(string: TacitNetwork.ethereum.yours.rpcUrl) else { return nil }
        let call: [String: Any] = ["to": tacToken, "data": "0x70a08231" + String(repeating: "0", count: 24) + hex]
        let body: [String: Any] = ["jsonrpc": "2.0", "id": 1, "method": "eth_call", "params": [call, "latest"]]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 30
        guard let (data, http) = await IngestSupport.sendRequest(request, service: TacitEngine.service(for: url)),
              http.statusCode == 200,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = object["result"] as? String, result.count == 66,
              let amount = TacitEngineWire.eth(result) else { return nil }
        return NSDecimalNumber(decimal: amount).doubleValue
    }
}
