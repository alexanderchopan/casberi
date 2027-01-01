import Foundation
import UIKit

/// Shield's app half: its API, the Safe's sign-in, the
/// moves in and out. What it writes and reads is `ShieldWire.swift`.
extension ShieldBridge {
    // MARK: - Where you stand (public, no sign-in)

    static func eligibility(_ address: String) async -> Eligibility? {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn { return Eligibility(eligible: true, sanctioned: false, score: 25, threshold: 20, maxUSD: 1000, reason: nil, screeningUSD: 100) }
        #endif
        let url = "\(base)/api/attestation/l1-eligibility?address=\(address)"
        let (json, status) = await IngestSupport.requestJSON(url, service: service)
        guard status == 200, let o = json as? [String: Any] else { return nil }
        return Eligibility(eligible: o["eligible"] as? Bool ?? false, sanctioned: o["sanctioned"] as? Bool ?? false,
                           score: (o["passportScore"] as? NSNumber)?.doubleValue ?? 0,
                           threshold: (o["passportThreshold"] as? NSNumber)?.doubleValue ?? 20,
                           maxUSD: (o["passportMaxUsd"] as? NSNumber)?.doubleValue ?? 1000,
                           reason: o["reason"] as? String,
                           screeningUSD: ((o["tiers"] as? [String: Any])?["screeningUsd"] as? NSNumber)?.doubleValue ?? 100)
    }

    // MARK: - Signing in with the Safe

    @MainActor private static var session: (account: String, token: String, until: Date)?

    /// Whether a sign-in for `account` still stands, so none is asked.
    @MainActor static func signedIn(_ account: String) -> Bool {
        guard let s = session else { return false }
        return s.account.lowercased() == account.lowercased() && s.until > .now
    }

    /// A session token for `account`, signing in (Face ID) when there is none.
    /// `coSigner`: `account` is your co-signer, whose own wallet signs the
    /// sign-in through the Signer sheet — the wallet Shield
    /// scored when you linked accounts on its page.
    @MainActor
    static func token(account: String, aztec: String, coSigner: Bool = false) async throws -> String {
        if let s = session, s.account.lowercased() == account.lowercased(), s.until > .now { return s.token }
        guard let (data, http) = await IngestSupport.sendRequest(URLRequest(url: URL(string: "\(base)/api/auth/nonce")!), service: service),
              http.statusCode == 200, let nonce = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !nonce.isEmpty else {
            throw Failure(message: String(localized: "Shield did not answer"))
        }
        let message = siwe(account: EIP55.checksum(account), aztec: aztec, nonce: nonce, now: .now)
        let signature: [UInt8]
        if let key = ShieldKey.address, key.lowercased() == account.lowercased() {
            // Your Shield key signs in on this phone, asking no one.
            do { signature = try ShieldKey.signIn(message) } catch {
                throw Failure(message: String(localized: "This iPhone could not sign in to Shield"))
            }
        } else {
            // Only one key's signature signs in: a Safe's is refused.
            guard coSigner else { throw Failure(message: String(localized: "Shield takes a sign-in from your co-signer, not your account")) }
            let hex = "0x" + Array(message.utf8).map { String(format: "%02x", $0) }.joined()
            signature = try await SignerRequestSheet.signs(String(localized: "Your co-signer signs in to Shield"), method: "personal_sign", params: [hex, account],
                                                           digest: PersonalSign.digest(message), signer: account)
        }
        let body: [String: Any] = [
            "message": message, "signature": "0x" + signature.map { String(format: "%02x", $0) }.joined(),
            "l1LoginMethod": "wallet", "l1WalletProvider": "casberi",
            "l2LoginMethod": "wallet", "l2WalletProvider": "casberi", "l2NetworkVerified": true,
        ]
        let (json, status) = await IngestSupport.requestJSON("\(base)/api/auth/authenticate", method: "POST", body: body, service: service)
        guard status == 200, let token = (json as? [String: Any])?["token"] as? String else {
            let why = ((json as? [String: Any])?["message"] as? String) ?? ((json as? [String: Any])?["error"] as? String)
            let reason = ((json as? [String: Any])?["reason"] as? String) ?? ""
            if linkedElsewhere(reason: reason, why: why) { throw linkedFailure(coSigner: coSigner) }
            throw Failure(message: why.map { String(localized: "Shield refused the sign-in: \($0)") }
                          ?? String(localized: "Shield did not accept your account's signature"))
        }
        session = (account, token, Date.now.addingTimeInterval(20 * 60))
        return token
    }

    // MARK: - Shield's signed limit

    @MainActor
    static func limit(_ direction: Direction, asset: Asset, units: String, account: String, aztec: String,
                      coSigner: Bool = false) async throws -> Limit {
        #if DEBUG && targetEnvironment(simulator)
        if MoneyRehearsal.isOn {
            return Limit(maxAmount: units, nonce: "1", deadline: String(Int(Date.now.timeIntervalSince1970) + 1800), signature: "", aztecSignature: Array(repeating: 1, count: 64))
        }
        #endif
        // **A LIMIT ASKED IS HELD.** Shield reserves the amount for
        // 35 minutes when it signs a limit, so a send out that stopped after
        // it (Face ID let go, a proof that failed) tries again with the limit
        // it has, once, rather than using up the day asking.
        let ask = [direction.rawValue, account, aztec, asset.portal, units].joined(separator: "|").lowercased()
        if direction == .outOfAztec, let held = heldLimit, held.ask == ask {
            heldLimit = nil
            if (Double(held.limit.deadline) ?? 0) > Date.now.timeIntervalSince1970 + 300 { return held.limit }
        }
        let token = try await token(account: account, aztec: aztec, coSigner: coSigner)
        // **AN EXIT NAMES ITS AMOUNT TOO.** Shield's API answered
        // an exit without one "Validation error: amount — required" (measured
        // 2026-11-23); the amount, token and decimals go both ways, and an
        // exit adds the bridge.
        var body: [String: Any] = ["portalAddress": asset.portal, "direction": direction.rawValue,
                                   "amount": units, "tokenSymbol": asset.symbol, "tokenDecimals": asset.decimals]
        if direction == .outOfAztec { body["bridgeAddress"] = asset.bridge }
        let (json, status) = await IngestSupport.$refusalIsAnswer.withValue(true) {
            await IngestSupport.requestJSON("\(base)/api/attestation/passport", method: "POST", body: body,
                                            headers: ["Authorization": "Bearer \(token)"], service: service)
        }
        let o = json as? [String: Any]
        let l1 = o?["l1Signature"] as? String
        let l2 = (o?["l2Signature"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue }
        guard status == 200, let o, direction == .intoAztec ? l1 != nil : (l2?.count == 64 && l2!.allSatisfy { (0...255).contains($0) }) else {
            if status == 401 { session = nil }
            let why = ((json as? [String: Any])?["message"] as? String) ?? ((json as? [String: Any])?["error"] as? String)
            let reason = (o?["reason"] as? String) ?? ""
            NSLog("shieldBridge| no limit | %@ | status %d | %@", direction.rawValue, status, reason)
            guard status != 0 else { throw Failure(message: String(localized: "Shield did not answer")) }
            if linkedElsewhere(reason: reason, why: why) { throw linkedFailure(coSigner: coSigner) }
            // Shield's own "needs_passport" refusal names the score.
            throw Failure(message: reason == "pending_hold"
                            ? String(localized: "An earlier try holds part of your limit. It frees within 35 minutes.")
                            : why ?? String(localized: "Shield did not give a limit for this move"),
                          forScore: reason == "needs_passport",
                          overLimit: limitReasons.contains(reason))
        }
        let limit = Limit(maxAmount: string(o["maxAmount"]), nonce: string(o["nonce"]), deadline: string(o["deadline"]),
                          signature: l1 ?? "", aztecSignature: l2)
        if direction == .outOfAztec { heldLimit = (ask, limit) }
        return limit
    }

    /// **A KEY LINKED TO ANOTHER AZTEC ACCOUNT IS PASSED OVER.**
    /// Shield links an Ethereum signer to the first Aztec account it signs
    /// in for, for good. Your Shield key signed in for the address Aztec
    /// 6.1.0 moved you to, so Shield refuses it for your real one;
    /// another signer's link is its own, as its limit is.
    static func linkedElsewhere(reason: String, why: String?) -> Bool {
        let r = reason.lowercased()
        return r.contains("link") || r.contains("binding") || r.contains("conflict")
            || (why?.lowercased().contains("already linked") ?? false)
    }

    /// Shield's own words name an account nobody can reconnect to, past
    /// where the line is cut; these say what is tied and what moves it.
    static func linkedFailure(coSigner: Bool) -> Failure {
        Failure(message: coSigner
                    ? String(localized: "Shield ties your co-signer to another Aztec account")
                    : String(localized: "Shield ties this iPhone to another Aztec account. Use a co-signer with a score."),
                overLimit: true)
    }

    /// The last limit out Shield signed, until a send uses it.
    @MainActor private static var heldLimit: (ask: String, limit: Limit)?

    private static func string(_ any: Any?) -> String {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return "0"
    }

}

// MARK: - Into Aztec

extension ShieldBridge {
    /// **INTO AZTEC FROM YOUR CO-SIGNER.** Shield scores the
    /// wallet that signs in, and its portal takes a deposit only from that
    /// wallet (`depositToAztecPrivateFor` answers `NotTrustedForwarder` to
    /// anyone but Shield's router, measured 2026-11-07), so when your
    /// co-signer holds the Human Passport score the deposit is the
    /// co-signer's own: Shield's limit signed in by the co-signer; what the
    /// co-signer lacks (the token, and ETH for two sends) moved to it from
    /// your account first, gas for Aztec riding along — one operation, Face
    /// ID, the Signer when your account needs both keys; then the
    /// co-signer's wallet approves the portal (only if it must) and
    /// deposits. The claim on Aztec follows in `settle()` as for any deposit.
    @MainActor
    static func depositFromCoSigner(_ asset: Asset, units: String, coSigner: String, gas: AztecGas.Plan? = nil,
                                    sale: String? = nil, wraps: Bool = false, said: @escaping @MainActor (String) -> Void) async throws -> AztecAccountStore.ShieldDeposit {
        guard !DemoMode.isActive else { throw Failure(message: String(localized: "The demo moves nothing")) }
        guard YourAccountKey.address != nil else { throw Failure(message: String(localized: "There is no account on this iPhone")) }
        // The co-signer's balance, allowance, ETH and the gas price, read
        // while Shield answers and the co-signer signs in.
        async let heldRead = AztecMove.balanceRead(of: asset.ethToken, at: coSigner)
        async let allowedRead = allowance(of: asset.ethToken, owner: coSigner, spender: asset.portal)
        async let gasRead = ethAndPrice(coSigner)
        guard let standing = await eligibility(coSigner), standing.eligible else {
            throw Failure(message: String(localized: "Shield does not take money from your co-signer yet"))
        }
        let aztec = try await AztecEngine.shared.accountAddress()
        said(String(localized: "Your co-signer signs in to Shield…"))
        let limit = try await limit(.intoAztec, asset: asset, units: units, account: coSigner, aztec: aztec, coSigner: true)
        let nonce = UInt64.random(in: 1...UInt64.max)
        guard let plan = try await AztecEngine.shared.call("shieldPlan", [String(nonce)]) as? [String: Any],
              let secretHash = plan["secretHash"] as? String,
              let deposit = depositCalldata(units: units, secretHash: secretHash, limit: limit),
              let amount = word(decimal: units), let portalWord = word(hex: asset.portal) else {
            throw Failure(message: String(localized: "This move could not be written"))
        }
        let approve = "0x095ea7b3" + portalWord + amount
        let net = YourAccountOp.ethereum
        // What the co-signer lacks, from your account, in one operation. A
        // balance that was not read is not zero: it would be sent the whole
        // amount a second time.
        guard let heldUnits = await heldRead, let held = Decimal(string: heldUnits) else {
            throw Failure(message: String(localized: "Ethereum did not answer"))
        }
        let wanted = Decimal(string: units) ?? 0
        let allowed = Decimal(string: await allowedRead) ?? 0
        let ethNeeded = shortOfGas(try await gasRead, units: (allowed < wanted ? 70_000 : 0) + 260_000)
        var calls: [(to: String, data: String, value: String)] = (wraps ? wrapCall(asset, needs: max(0, wanted - held) + (Decimal(string: sale ?? "0") ?? 0)) : nil).map { [$0] } ?? []
        calls += gas?.calls ?? []
        if held < wanted, let short = word(decimal: NSDecimalNumber(decimal: wanted - held).stringValue),
           let to = word(hex: coSigner) {
            calls.append((to: asset.ethToken, data: "0xa9059cbb" + to + short, value: "0"))
        }
        if let ethNeeded { calls.append((to: coSigner, data: "0x", value: ethNeeded)) }
        if !calls.isEmpty {
            said(String(localized: "Confirm with Face ID"))
            gas?.writeDown()
            let sent = try await YourAccountChain.appCalls(calls, on: net,
                reason: String(localized: "Move \(asset.symbol) to your co-signer for Aztec"),
                signer: { SignerRequestSheet.coSigner(owner: $0, chainId: net.chainId) }) { _ in }
            guard case .landed = sent.outcome else {
                throw Failure(message: String(localized: "On its way to your co-signer. Try again once it lands."))
            }
            if let gas, case .landed(let tx?, _) = sent.outcome {
                AztecAccountStore.shared.underwaySent(gas.nonce, transaction: tx)
            }
            if let gas, case .landed(let tx?, _) = sent.outcome,
               let receipt = try? await YourAccountChain.rpc(net, "eth_getTransactionReceipt", [tx]) as? [String: Any] {
                AztecGas.record(gas, transaction: tx, receipt: receipt)
            }
        }
        if allowed < wanted {
            said(String(localized: "Approve in your co-signer's wallet"))
            let tx = try await coSend(["from": coSigner, "to": asset.ethToken, "data": approve, "value": "0x0"], signer: coSigner,
                                      title: String(localized: "Your co-signer lets Shield take \(asset.symbol)"))
            _ = try await mined(tx)
        }
        said(String(localized: "Deposit in your co-signer's wallet"))
        // Written down before it is sent: what lands is found and claimed
        // whatever happens to this screen (`AztecUnderway`).
        AztecAccountStore.shared.addUnderway(.init(nonce: nonce, secretHash: secretHash, symbol: asset.symbol, units: units, at: .now))
        let tx = try await coSend(["from": coSigner, "to": asset.portal, "data": deposit, "value": "0x0"], signer: coSigner,
                                  title: String(localized: "Your co-signer moves \(asset.symbol) into Aztec"))
        AztecAccountStore.shared.underwaySent(nonce, transaction: tx)
        let receipt = try await mined(tx)
        guard let message = message(in: receipt, portal: asset.portal) else {
            throw Failure(message: String(localized: "Sent, but its message to Aztec could not be read yet"))
        }
        let pending = AztecAccountStore.ShieldDeposit(nonce: nonce, symbol: asset.symbol, amountUnits: message.amount,
                                                      transaction: tx, messageHash: message.key,
                                                      leafIndex: message.index, claimed: false, at: .now)
        AztecAccountStore.shared.addShield(pending)
        privateLog("shieldBridge| co-signer deposited | %@ | %@ %@", tx, units, asset.symbol)
        return pending
    }

    /// **INTO AZTEC THROUGH YOUR SHIELD KEY.** No co-signer: the
    /// key on this phone (`ShieldKey`) signs in, Shield's screening tier
    /// gives it up to $100 a day, your account hands it what it lacks (the
    /// token, and ETH for its two sends) in one operation with Face ID, and
    /// the key approves the portal (only if it must) and deposits. What it
    /// already holds counts, so a move that stopped half way is finished by
    /// the next. The claim on Aztec follows in `settle()`.
    @MainActor
    static func depositFromKey(_ asset: Asset, units: String, gas: AztecGas.Plan? = nil,
                               sale: String? = nil, wraps: Bool = false, said: @escaping @MainActor (String) -> Void) async throws -> AztecAccountStore.ShieldDeposit {
        guard !DemoMode.isActive else { throw Failure(message: String(localized: "The demo moves nothing")) }
        guard let account = YourAccountKey.address else { throw Failure(message: String(localized: "There is no account on this iPhone")) }
        guard let key = ShieldKey.address else { throw Failure(message: String(localized: "Private money is not set up on this iPhone")) }
        // What the key holds, lets the portal take, its ETH and today's gas
        // price are read while Shield answers and signs in: none needs
        // another's answer, and the sign-in is the slow part.
        async let heldRead = AztecMove.balanceRead(of: asset.ethToken, at: key)
        async let allowedRead = allowance(of: asset.ethToken, owner: key, spender: asset.portal)
        async let gasRead = ethAndPrice(key)
        guard let standing = await eligibility(key), standing.eligible, !standing.sanctioned else {
            throw Failure(message: String(localized: "Shield does not take money from this iPhone"))
        }
        let aztec = try await AztecEngine.shared.accountAddress()
        said(String(localized: "Signing in to Shield…"))
        let limit = try await limit(.intoAztec, asset: asset, units: units, account: key, aztec: aztec)
        let nonce = UInt64.random(in: 1...UInt64.max)
        guard let plan = try await AztecEngine.shared.call("shieldPlan", [String(nonce)]) as? [String: Any],
              let secretHash = plan["secretHash"] as? String,
              let deposit = depositCalldata(units: units, secretHash: secretHash, limit: limit),
              let amount = word(decimal: units), let portalWord = word(hex: asset.portal) else {
            throw Failure(message: String(localized: "This move could not be written"))
        }
        let approve = "0x095ea7b3" + portalWord + amount
        let net = YourAccountOp.ethereum
        // Not read is not zero, as the co-signer's.
        guard let heldUnits = await heldRead, let held = Decimal(string: heldUnits) else {
            throw Failure(message: String(localized: "Ethereum did not answer"))
        }
        let wanted = Decimal(string: units) ?? 0
        let allowed = Decimal(string: await allowedRead) ?? 0
        let ethNeeded = shortOfGas(try await gasRead, units: Decimal((allowed < wanted ? ShieldKey.approveGas : 0) + ShieldKey.depositGas))
        var calls: [(to: String, data: String, value: String)] = (wraps ? wrapCall(asset, needs: max(0, wanted - held) + (Decimal(string: sale ?? "0") ?? 0)) : nil).map { [$0] } ?? []
        calls += gas?.calls ?? []
        if held < wanted, let short = word(decimal: NSDecimalNumber(decimal: wanted - held).stringValue), let to = word(hex: key) {
            calls.append((to: asset.ethToken, data: "0xa9059cbb" + to + short, value: "0"))
        }
        if let ethNeeded { calls.append((to: key, data: "0x", value: ethNeeded)) }
        if !calls.isEmpty {
            said(String(localized: "Confirm with Face ID"))
            gas?.writeDown()
            let sent = try await YourAccountChain.appCalls(calls, on: net,
                reason: String(localized: "Move \(wraps ? "ETH" : asset.symbol) into Aztec"),
                signer: { SignerRequestSheet.coSigner(owner: $0, chainId: net.chainId) }) { _ in }
            guard case .landed = sent.outcome else {
                throw Failure(message: String(localized: "On its way to your Shield key. Try again once it lands."))
            }
            if let gas, case .landed(let tx?, _) = sent.outcome {
                AztecAccountStore.shared.underwaySent(gas.nonce, transaction: tx)
            }
            if let gas, case .landed(let tx?, _) = sent.outcome,
               let receipt = try? await YourAccountChain.rpc(net, "eth_getTransactionReceipt", [tx]) as? [String: Any] {
                AztecGas.record(gas, transaction: tx, receipt: receipt)
            }
        }
        do {
            if allowed < wanted {
                said(String(localized: "Letting Shield take it…"))
                _ = try await mined(try await ShieldKey.send(to: asset.ethToken, data: approve, gas: ShieldKey.approveGas, account: account))
            }
            said(String(localized: "Moving it into Aztec…"))
            // Written down before it is sent, as the co-signer's is.
            AztecAccountStore.shared.addUnderway(.init(nonce: nonce, secretHash: secretHash, symbol: asset.symbol, units: units, at: .now))
            let tx = try await ShieldKey.send(to: asset.portal, data: deposit, gas: ShieldKey.depositGas, account: account)
            AztecAccountStore.shared.underwaySent(nonce, transaction: tx)
            let receipt = try await mined(tx)
            guard let message = message(in: receipt, portal: asset.portal) else {
                throw Failure(message: String(localized: "Sent, but its message to Aztec could not be read yet"))
            }
            let pending = AztecAccountStore.ShieldDeposit(nonce: nonce, symbol: asset.symbol, amountUnits: message.amount,
                                                          transaction: tx, messageHash: message.key,
                                                          leafIndex: message.index, claimed: false, at: .now)
            AztecAccountStore.shared.addShield(pending)
            privateLog("shieldBridge| key deposited | %@ | %@ %@", tx, units, asset.symbol)
            return pending
        } catch ShieldKey.Failure.refused(let why) {
            privateLog("shieldBridge| key refused | %@", why)
            throw Failure(message: String(localized: "Shield key couldn't send. Try again: it keeps its funds."))
        }
    }

    /// ETH the Shield key lacks for its sends, wei, or nil: as the co-signer's.
    /// **PLAIN ETH GOES IN TOO (user: "Yes, wrap ETH").** Shield
    /// takes WETH only, so when ETH is the pick, all your account hands over
    /// (the move, and gas bought with it) is wrapped first in the same
    /// operation (WETH's own `deposit()`): ETH in, as much WETH out, no fee
    /// but gas. WETH you hold is never spent for an ETH pick.
    static func wrapCall(_ asset: Asset, needs: Decimal) -> (to: String, data: String, value: String)? {
        guard asset.symbol == "WETH", needs > 0 else { return nil }
        var short = needs, rounded = Decimal()
        NSDecimalRound(&rounded, &short, 0, .up)
        return (to: asset.ethToken, data: wrapSelector, value: NSDecimalNumber(decimal: rounded).stringValue)
    }

    /// WETH's `deposit()`.
    static let wrapSelector = "0xd0e30db0"

    /// An address's ETH and today's gas price, wei, asked at once.
    private static func ethAndPrice(_ address: String) async throws -> (balance: Decimal, price: Decimal) {
        let net = YourAccountOp.ethereum
        async let priceRead: String? = (try? await YourAccountChain.rpc(net, "eth_gasPrice", [])) as? String
        let balanceHex = try await YourAccountChain.rpc(net, "eth_getBalance", [address, "latest"]) as? String
        guard let balanceHex, let priceHex = await priceRead,
              let balance = Decimal(string: decimal(hex: String(balanceHex.dropFirst(2))) ?? ""),
              let price = Decimal(string: decimal(hex: String(priceHex.dropFirst(2))) ?? "") else {
            throw Failure(message: String(localized: "Ethereum did not answer"))
        }
        return (balance, price)
    }

    /// ETH (wei, decimal) an address needs for `units` of gas beyond what it
    /// holds, with room for the price to move (twice today's); nil when it
    /// holds enough.
    private static func shortOfGas(_ facts: (balance: Decimal, price: Decimal), units: Decimal) -> String? {
        let need = units * facts.price * 2
        guard facts.balance < need else { return nil }
        var rounded = Decimal(), short = need - facts.balance
        NSDecimalRound(&rounded, &short, 0, .up)
        return NSDecimalNumber(decimal: rounded).stringValue
    }

    /// One send by the co-signer's own wallet, through the Signer sheet.
    @MainActor
    private static func coSend(_ tx: [String: String], signer: String, title: String) async throws -> String {
        try await SignerRequestSheet.sends(title, tx: tx, signer: signer)
    }

    /// `owner`'s ERC-20 allowance to `spender`, base units, or "0".
    static func allowance(of token: String, owner: String, spender: String) async -> String {
        guard let o = word(hex: owner), let s = word(hex: spender),
              let answer = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_call",
                                                           [["to": token, "data": "0xdd62ed3e" + o + s], "latest"]) as? String
        else { return "0" }
        return decimal(hex: String(answer.dropFirst(2))) ?? "0"
    }

    /// The receipt of `tx` once Ethereum has it (ten minutes at most).
    private static func mined(_ tx: String) async throws -> [String: Any] {
        for _ in 0..<150 {
            if let r = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_getTransactionReceipt", [tx]) as? [String: Any] {
                guard (r["status"] as? String) == "0x1" else { throw Failure(message: String(localized: "It failed on Ethereum")) }
                return r
            }
            try await Task.sleep(for: .seconds(4))
        }
        throw Failure(message: String(localized: "Sent; Aztec will see it once Ethereum shows it"))
    }

    /// Whether `d`'s claim already landed, asked of Aztec; it is then arrived.
    @MainActor
    private static func foundClaimed(_ d: AztecAccountStore.ShieldDeposit) async -> Bool {
        guard let spent = try? await AztecEngine.shared.call("shieldClaimed", [d.symbol, String(d.nonce), d.messageHash]) as? [String: Any],
              spent["claimed"] as? Bool == true else { return false }
        privateLog("aztecEngine| shield | already claimed | %@", d.transaction)
        AztecAccountStore.shared.markShieldClaimed(d.nonce)
        land(d, at: d.at)
        return true
    }

    /// Every waiting deposit whose claim already landed, asked by a reading
    /// that sees the balance risen before it calls that a payment.
    @MainActor
    static func findClaimed() async {
        for d in AztecAccountStore.shared.snapshot.shield ?? [] where !d.claimed { _ = await foundClaimed(d) }
    }

    /// Claims every Shield deposit Aztec has carried, privately, to your account.
    /// Asked only through `AztecArrivals.settle()`: one pass at a time.
    @MainActor
    static func settle() async {
        for d in AztecAccountStore.shared.snapshot.shield ?? [] where !d.claimed {
            guard let ready = try? await AztecEngine.shared.call("messageReady", [d.messageHash]) as? [String: Any],
                  ready["ready"] as? Bool == true else { continue }
            // **ALREADY CLAIMED IS ARRIVED (user, 2026-12-02: "i
            // have 8 usdc coming to aztec but it never arrives").** A claim
            // that landed while Casberi was put away never answered, so the
            // deposit stayed "On its way" and every later claim failed. The
            // chain is asked first; unread, the claim is tried as before.
            if await foundClaimed(d) {
                await AztecAccountStore.shared.refresh()
                continue
            }
            do {
                // The claim mints a waiting gas deposit and pays from it.
                let out = try await AztecEngine.shared.call("shieldClaim", [d.symbol, d.amountUnits, String(d.nonce), d.leafIndex, AztecGas.unminted]) as? [String: Any]
                AztecGas.spent(by: out)
                AztecAccountStore.shared.markShieldClaimed(d.nonce)
                // Told when you are away from Casberi.
                let arrived = String(localized: "\(AztecAccountStore.figure(d)) from Ethereum")
                Task { await Notifications.outcome(.moveArrived, id: "aztec:\(d.nonce)", place: "Aztec",
                                                   body: arrived, mark: "Aztec") }
                land(d, at: .now)
                await AztecAccountStore.shared.refresh()
            } catch {
                privateLog("aztecEngine| shield | claim waits: %@", error.localizedDescription)
            }
        }
    }

    /// It arrived: one Activity row by the deposit's transaction, Etherscan
    /// its door.
    @MainActor
    private static func land(_ d: AztecAccountStore.ShieldDeposit, at date: Date) {
        guard let context = SharedStore.live?.mainContext else { return }
        PrivateActivity.land(hash: d.transaction,
                             title: PrivateMoney.activityTitle(figure: AztecAccountStore.figure(d), to: "Aztec"),
                             chainId: PrivacyNetwork.ethereum.chainId, at: date, context: context)
    }
}

// MARK: - Out of Aztec

extension ShieldBridge {
    /// Moves `units` of `asset` out of your Aztec account to your Safe: Shield's
    /// signed limit for this Aztec account (signing in with the Safe), then the
    /// bridge's exit, proved on this iPhone, which burns the tokens and leaves
    /// a message for Shield's portal. `finish` withdraws it on Ethereum once
    /// Aztec's proof is there.
    @MainActor
    static func exit(_ asset: Asset, units: String, to recipient: String, usd: Double? = nil,
                     saidLinked: Bool = false, unlocked: @MainActor () -> Void = {}) async throws -> AztecAccountStore.ShieldExit {
        guard !DemoMode.isActive else { throw Failure(message: String(localized: "The demo moves nothing")) }
        guard let account = YourAccountKey.address else { throw Failure(message: String(localized: "There is no account on this iPhone")) }
        guard let standing = await eligibility(account) else { throw Failure(message: String(localized: "Shield did not answer")) }
        // **OUT AS IN, BY YOUR CO-SIGNER (user: "it says shield
        // needs a human passport score of 20 and mine is 0" — the deposit had
        // gone in by the co-signer).** When your account is not
        // eligible and your co-signer is, the co-signer signs in to Shield for
        // the exit's limit. The exit itself is proved here and pays only the
        // address in the sentence.
        // Always by your co-signer: your account's own sign-in
        // is refused, whatever Shield's screening tier says of it.
        guard !standing.sanctioned else { throw Failure(message: String(localized: "Shield will not move money for this account")) }
        // **THIS IPHONE FIRST, OUT AS IN (user: "Yes, build it").**
        // Up to what your Shield key has left of Shield's $100 a day out, the
        // key signs in, no co-signer; past it, your co-signer and its score.
        let aztec = try await AztecEngine.shared.accountAddress()
        let limit: Limit
        let byCoSigner: Bool
        if let key = await exitKey(usd: usd) {
            do {
                limit = try await Self.limit(.outOfAztec, asset: asset, units: units, account: key, aztec: aztec)
                byCoSigner = false
            } catch let refused as Failure where refused.overLimit {
                // This phone counts only what it saw go out; Shield counts
                // every limit it signed. Past that, or when Shield has linked
                // the key to another Aztec account, your co-signer's
                // limit is its own; with none, Shield's reason stands.
                guard let coSigner = try? await exitCoSigner(account, threshold: standing.threshold) else { throw refused }
                limit = try await Self.limit(.outOfAztec, asset: asset, units: units, account: coSigner, aztec: aztec, coSigner: true)
                byCoSigner = true
            }
        } else {
            let coSigner = try await exitCoSigner(account, threshold: standing.threshold)
            limit = try await Self.limit(.outOfAztec, asset: asset, units: units, account: coSigner, aztec: aztec, coSigner: true)
            byCoSigner = true
        }
        guard let max = Decimal(string: limit.maxAmount), let want = Decimal(string: units), want <= max else {
            let most = Decimal(string: limit.maxAmount).map { PrivateMoney.figure(NSDecimalNumber(decimal: $0).stringValue, decimals: asset.decimals, symbol: asset.symbol) }
            throw Failure(message: most.map { String(localized: "Shield allows up to \($0) at a time") } ?? String(localized: "Shield did not give a limit for this move"))
        }
        let passport: [String: Any] = ["maxAmount": limit.maxAmount, "nonce": limit.nonce, "deadline": limit.deadline,
                                       "signature": limit.aztecSignature ?? []]
        guard let json = try? JSONSerialization.data(withJSONObject: passport), let text = String(data: json, encoding: .utf8) else {
            throw Failure(message: String(localized: "This move could not be written"))
        }
        // Any Ethereum address may be paid; the portal
        // pays exactly this one.
        guard recipient.count == 42, recipient.lowercased().hasPrefix("0x"), recipient.dropFirst(2).allSatisfy(\.isHexDigit) else {
            throw Failure(message: String(localized: "That isn't an Ethereum address"))
        }
        // Claimed by a one-time address when it pays anyone but your account
        // and your private ETH covers the claim (item 51); else Send said it
        // is claimed from your account.
        let unlinked = await claimsUnlinked(recipient)
        // Linked only where Send said so before it went (`saidLinked`).
        if !unlinked, !saidLinked, recipient.lowercased() != YourAccountKey.address?.lowercased() {
            throw Failure(message: String(localized: "Not enough private ETH to claim it unlinked"))
        }
        try await PrivateRootKey.unlock(reason: String(localized: "Send \(asset.symbol) out of Aztec"))
        try await AztecCoSign.approve(String(localized: "Send \(PrivateMoney.figure(units, decimals: asset.decimals, symbol: asset.symbol)) from Aztec to \(recipient)"))
        // Every ask is answered: the caller may let its sheet go (2026-11-27).
        await unlocked()
        // Kept the moment Aztec takes it (`exitSent`), not when the answer
        // comes back: Casberi may be closed while the block is awaited.
        exitUnlinked = unlinked
        guard let out = try await AztecEngine.shared.call("shieldExit", [asset.symbol, units, recipient, text, AztecGas.unminted]) as? [String: Any],
              let transaction = out["tx"] as? String, let message = out["message"] as? String else {
            throw Failure(message: String(localized: "Aztec did not take this move"))
        }
        heldLimit = nil
        AztecGas.spent(by: out)
        if !byCoSigner, let usd { ShieldKey.noteMovedOut(usd) }
        let exit = AztecAccountStore.ShieldExit(symbol: asset.symbol, amountUnits: units, recipient: recipient, transaction: transaction,
                                                message: message, outbox: out["outbox"] as? String, withdrawal: nil, at: .now,
                                                unlinked: unlinked)
        AztecAccountStore.shared.addExit(exit)
        await AztecAccountStore.shared.refresh()
        return exit
    }

    /// Whether the exit now being sent is claimed unlinked, for `exitSent`.
    @MainActor private static var exitUnlinked = false

    /// **AZTEC TOOK THE EXIT (2026-12-15).** The tokens are burnt from here
    /// on and only this record can claim them on Ethereum, so it is kept
    /// now. The engine's page can be ended by iOS while the block is awaited.
    @MainActor
    static func exitSent(_ body: [String: Any]) {
        guard let tx = body["tx"] as? String, let message = body["message"] as? String, let symbol = body["symbol"] as? String,
              let units = body["units"] as? String, let recipient = body["recipient"] as? String else { return }
        AztecAccountStore.shared.addExit(.init(symbol: symbol, amountUnits: units, recipient: recipient, transaction: tx, message: message,
                                               outbox: body["outbox"] as? String, withdrawal: nil, at: .now, unlinked: exitUnlinked, unseen: true))
        privateLog("shieldBridge| exit kept | %@", tx)
    }

    /// Your co-signer, when Shield takes a send out by it; its score when not.
    @MainActor
    private static func exitCoSigner(_ account: String, threshold: Double) async throws -> String {
        let found = try? await YourAccountChain.knownSigners(YourAccountOp.ethereum, account).first
        let theirs: Eligibility? = if let found { await eligibility(found) } else { nil }
        guard let coSigner = found, let theirs, theirs.eligible, !theirs.sanctioned else {
            throw Failure(message: String(localized: "Co-signer's score is \(Int(theirs?.score ?? 0)). Over $100 a day needs \(Int(theirs?.threshold ?? threshold))."),
                          forScore: true)
        }
        return coSigner
    }

    /// Your Shield key, when a send out of `usd` fits what it has left of
    /// Shield's day out and Shield still takes it; nil otherwise,
    /// or while the amount is unpriced.
    @MainActor
    static func exitKey(usd: Double?) async -> String? {
        guard let usd, let key = ShieldKey.address, let mine = await eligibility(key), mine.eligible, !mine.sanctioned,
              usd <= max(0, mine.screeningUSD - ShieldKey.movedOutToday()) else { return nil }
        return key
    }

    /// Where an exit stands on Ethereum.
    enum ExitState: Equatable {
        /// Aztec's proof of its epoch is not on Ethereum yet.
        case waiting
        /// Ready: the portal's withdraw calldata.
        case ready(calldata: String)
        /// Someone already withdrew it (to the same recipient: nothing else can).
        case done
    }

    @MainActor
    static func state(of exit: AztecAccountStore.ShieldExit) async -> ExitState {
        guard let w = try? await AztecEngine.shared.call("exitWitness", [exit.transaction, exit.message]) as? [String: Any],
              let epoch = w["epoch"] as? String, let checkpoints = w["checkpoints"] as? String,
              let leaf = w["leaf"] as? String, let path = w["path"] as? [String] else {
            // Taken by Aztec and in no block half an hour on: if Aztec says
            // it was dropped or undone, nothing left the account.
            if exit.unseen == true, Date().timeIntervalSince(exit.at) > 1800,
               let gone = try? await AztecEngine.shared.call("txGone", [exit.transaction]) as? [String: Any], gone["gone"] as? Bool == true {
                privateLog("shieldBridge| exit dropped by Aztec | %@", exit.transaction)
                AztecAccountStore.shared.dropExit(exit.transaction)
            }
            return .waiting
        }
        if let outbox = exit.outbox {
            // Proven on Ethereum yet? (Aztec's node can know the witness first.)
            guard let e = word(decimal: epoch), let n = word(decimal: checkpoints),
                  let root = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_call",
                                                             [["to": outbox, "data": rootDataSelector + e + n], "latest"]) as? String,
                  let rootWord = word(hex: root), rootWord != String(repeating: "0", count: 64) else { return .waiting }
            // Already withdrawn? The outbox keys a message by 2^depth + its index.
            if let leafID = leafID(leaf: leaf, depth: path.count), let id = word(decimal: leafID),
               let used = try? await YourAccountChain.rpc(YourAccountOp.ethereum, "eth_call",
                                                          [["to": outbox, "data": consumedSelector + e + id], "latest"]) as? String,
               decimal(hex: String(used.dropFirst(2))) == "1" {
                return .done
            }
        }
        guard let data = withdrawCalldata(recipient: exit.recipient, units: exit.amountUnits, epoch: epoch,
                                          checkpoints: checkpoints, leaf: leaf, path: path) else { return .waiting }
        return .ready(calldata: data)
    }

    /// Withdraws one ready exit on Ethereum from your Safe (simulated, Face ID).
    @MainActor
    static func finish(_ exit: AztecAccountStore.ShieldExit, stage: @escaping @Sendable (YourAccountChain.Stage) async -> Void) async throws {
        guard let asset = assets.first(where: { $0.symbol == exit.symbol }) else { return }
        switch await state(of: exit) {
        case .waiting:
            throw Failure(message: String(localized: "Aztec is still carrying it to Ethereum"))
        case .done:
            AztecAccountStore.shared.markExitWithdrawn(exit.transaction, withdrawal: "consumed")
        case .ready(let calldata) where exit.unlinked == true:
            try await finishUnlinked(exit, portal: asset.portal, calldata: calldata)
        case .ready(let calldata):
            let sent = try await YourAccountChain.privateCalls(
                [(to: asset.portal, data: calldata, value: "0")], on: YourAccountOp.ethereum,
                reason: String(localized: "Claim \(asset.symbol) moved out of Aztec"), stage: stage)
            if case .landed(let transaction, _) = sent.outcome {
                AztecAccountStore.shared.markExitWithdrawn(exit.transaction, withdrawal: transaction ?? "landed")
            }
        }
    }

}

// MARK: - The unlinked claim (2026-12-11, item 51)

extension ShieldBridge {
    /// **CLAIMED BY A ONE-TIME ADDRESS.** Releasing a payment out of Aztec on
    /// Ethereum shows two addresses: where it goes, and who paid the fee to
    /// release it. Paid to anyone but your account, the fee is a one-time
    /// address's, its gas a relayed withdrawal of your private ETH (as a
    /// Railgun send from a fresh sender), so nothing on Ethereum
    /// points to your account.
    @MainActor
    static func claimsUnlinked(_ recipient: String) async -> Bool {
        guard recipient.lowercased() != YourAccountKey.address?.lowercased() else { return false }
        return await RailgunPocket.privateGasCovers(gas: FreshTx.aztecClaimGas)
    }

    /// The claim itself: the one-time address funded if short, the portal's
    /// withdraw sent from it, and what is left of its gas taken back into
    /// Railgun once it lands. Never your account: with no private ETH it
    /// throws, and the row stays to claim again.
    @MainActor
    static func finishUnlinked(_ exit: AztecAccountStore.ShieldExit, portal: String, calldata: String) async throws {
        guard let network = PrivacyNetwork.forChain(FreshTx.railgunChain), let ethPool = network.yieldPool(for: PrivateMove.eth) else {
            throw Failure(message: String(localized: "Ethereum did not answer"))
        }
        // One already sent is waited for, not paid for again; half an hour
        // unseen, it is sent anew (the portal pays an exit once).
        if let last = claimSent[exit.transaction], Date().timeIntervalSince(last.at) < 1800 {
            return try await claimLanded(exit, hash: last.hash, on: network, seconds: 60)
        }
        let sender = try await RailgunPocket.senderAddress()
        let fees = try await PrivateRPC.fees(network)
        let estimate = Int(try await PrivateRPC.decimal(network, "eth_estimateGas",
                                                        [["from": sender.address, "to": portal, "data": calldata, "value": "0x0"]])) ?? 0
        guard estimate > 0, estimate <= FreshTx.aztecClaimGas else {
            throw Failure(message: String(localized: "This claim could not be checked"))
        }
        try await PrivateRootKey.unlock(reason: String(localized: "Claim \(exit.symbol) moved out of Aztec"))
        let need = Decimal(FreshTx.aztecClaimGas) * Decimal(fees.maxFee)
        let held = Decimal(string: try await PrivateRPC.decimal(network, "eth_getBalance", [sender.address, "latest"])) ?? 0
        if held < need {
            let short = need - held
            let fee = Decimal(string: await PrivateMove.relayerFee(ethPool, network: network) ?? "") ?? 0
            let spendable = Decimal(string: PrivateMoneyStore.shared.spendable(chainId: network.chainId, symbol: "ETH")) ?? 0
            guard fee > 0, spendable >= short + fee else {
                throw Failure(message: String(localized: "Not enough private ETH to claim it unlinked"))
            }
            let tx = try await PrivateOnEthereum.send(token: PrivateMove.eth, amount: PrivateMoney.plain(short), to: sender.address,
                                                      reason: String(localized: "Claim \(exit.symbol) moved out of Aztec"),
                                                      gasQuote: PrivateMoney.plain(fee))
            privateLog("aztecClaim| gas | %@ | %@ wei | %@", YourAccount.short(sender.address), PrivateMoney.plain(short), tx)
            guard try await FreshSigner.landed(tx, on: network) else {
                throw Failure(message: String(localized: "Its gas is on its way: claim again in a minute"))
            }
        }
        let hash: String
        do {
            hash = try await FreshSigner.send(to: portal, data: calldata, value: "0x0", index: sender.index, root: sender.root,
                                              from: sender.address, network: network, gas: FreshTx.aztecClaimGas,
                                              tip: fees.tip, maxFee: fees.maxFee) { sent, _ in
                // Sent: the next one takes a new address, whatever this one does.
                RailgunPocket.senderUsed(sender)
                // Kept before the node answers: one that never does may have
                // it, and a claim asked again would pay for a second.
                claimSent[exit.transaction] = (hash: sent, at: .now)
            }
        } catch FreshSigner.Failure.refused(let why) {
            // The node would not take it, so it is not out.
            claimSent[exit.transaction] = nil
            throw FreshSigner.Failure.refused(why)
        }
        privateLog("aztecClaim| sent | %@ | from %@ to %@", hash, YourAccount.short(sender.address), YourAccount.short(exit.recipient))
        // What is left of its gas goes back once the claim has landed, never
        // while it is pending (the sweep sends from the same address).
        Task.detached {
            guard (try? await FreshSigner.landed(hash, on: network, seconds: 600)) == true else { return }
            await RailgunPocket.sweepLeftovers()
        }
        try await claimLanded(exit, hash: hash, on: network, seconds: 240)
    }

    /// The claims sent since launch, by exit.
    @MainActor private static var claimSent: [String: (hash: String, at: Date)] = [:]

    /// Claimed is said once Ethereum has it, never when it is sent: a claim no
    /// block takes would leave its exit nowhere to claim it from. Unseen, the
    /// row stays, and `state(of:)` finds it once it lands.
    @MainActor
    private static func claimLanded(_ exit: AztecAccountStore.ShieldExit, hash: String, on network: PrivacyNetwork, seconds: Int) async throws {
        do {
            guard try await FreshSigner.landed(hash, on: network, seconds: seconds) else { return }
        } catch FreshSigner.Failure.reverted {
            claimSent[exit.transaction] = nil
            throw Failure(message: String(localized: "It failed on Ethereum"))
        }
        AztecAccountStore.shared.markExitWithdrawn(exit.transaction, withdrawal: hash)
    }
}
