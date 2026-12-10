import Foundation

/// **A PUBLIC SEND TAKEN AND NOT YET SEEN (improve spec 2026-12-10, items 1
/// and 3).** Your account's send or swap follows itself for two minutes
/// (`YourAccountChain.submit`); one not seen by then is `.pending`, and a
/// bundler that answered "already known" or a nonce clash may still carry
/// it. Before, Move stamped it "Sent" and followed it for two minutes more
/// in a task inside its view, which died with the sheet: it was never told
/// landed or failed, and Home never dropped by it.
///
/// Now each one is kept here by its own id (the user operation's hash) and
/// nonce, as `PrivatePending` keeps a private one, and followed by this
/// store, not a view: for two minutes at once, then at every wallet pass
/// (`WalletIngest.refresh`, foreground and background) until the chain
/// answers. Landed: notified while you are away, Home drops by it
/// (`OwnSendPendingStore`) and reads again. Failed on chain: notified,
/// "nothing moved but the fee". The nonce taken with no receipt: said as
/// "can't tell" on the slip, never as landed (§83), and not notified,
/// since either headline would be a guess. Not seen and the nonce never moved
/// after `PublicPendingRule.givesUp`: nothing moved, and it is said so.
@MainActor
final class PublicPending {
    static let shared = PublicPending()

    struct Op: Codable, Equatable {
        /// The user operation's hash.
        let id: String
        let chainId: Int
        let account: String
        /// Hex of the nonce key.
        let nonceKey: String
        let nonce: UInt64
        let at: Date
        /// A swap or a sweep: its notification says swapped, and Home's only
        /// cost is its fee.
        let swap: Bool
        /// What leaves, with the fee, in dollars (`OwnSendPendingStore`).
        let usd: Double
        let feeOnly: Bool
        /// Home's balance at the tap, when one was read.
        let before: Double?
        /// The slip's run, by its start, while this launch holds it.
        var started: Date?
    }

    typealias Verdict = PublicPendingRule.Verdict

    private static let key = "publicMoney.pending.v1"
    private(set) var ops: [Op]
    private var asking = false

    private init() {
        ops = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([Op].self, from: $0) } ?? []
    }

    /// Kept at the moment Move learns the send is `.pending`, then followed
    /// for two minutes more here, whatever happens to the sheet.
    func add(_ op: Op) {
        ops.removeAll { $0.id == op.id }
        ops.append(op)
        save()
        NSLog("publicPending| kept | %@… | chain %d | $%.2f", String(op.id.prefix(10)), op.chainId, op.usd)
        Task { @MainActor in
            for _ in 0..<24 {
                try? await Task.sleep(for: .seconds(5))
                guard ops.contains(where: { $0.id == op.id }) else { return }
                await ask(op)
            }
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(ops) else {
            NSLog("publicPending| could not encode %d operations", ops.count)
            return
        }
        DefaultsWrite.set(data, forKey: Self.key)
    }

    /// Every operation still out, asked once. The wallet pass runs it.
    func settle() async {
        guard !ops.isEmpty, !DemoMode.isActive, !asking else { return }
        asking = true
        defer { asking = false }
        for op in ops {
            guard !Task.isCancelled else { return }
            await ask(op)
        }
    }

    private func ask(_ op: Op) async {
        guard let net = YourAccountOp.networks.first(where: { $0.chainId == op.chainId }),
              let key = SafeABI.hexBytes(op.nonceKey) else { return }
        let f = await YourAccountChain.followup(id: op.id, nonceKey: key, nonce: op.nonce, account: op.account, on: net)
        let v = PublicPendingRule.verdict(receipt: f.receipt, tx: f.tx, nonceMoved: f.nonceMoved, age: Date().timeIntervalSince(op.at))
        NSLog("publicPending| %@… | receipt %@ | nonce moved %@ | %@", String(op.id.prefix(10)),
              f.receipt.map { $0 ? "success" : "failed" } ?? "-", f.nonceMoved.map { $0 ? "yes" : "no" } ?? "-", String(describing: v))
        conclude(id: op.id, v, network: net.name)
    }

    /// What the chain said, acted on once: the operation leaves the store
    /// first, so the sheet's own follow and this one never both act.
    func conclude(id: String, _ verdict: Verdict, network: String) {
        guard verdict != .waiting, let op = ops.first(where: { $0.id == id }) else { return }
        ops.removeAll { $0.id == id }
        save()
        let steps = PrivateSendSteps.shared
        let place = String(localized: "Your account")
        let note = "public:" + op.id
        switch verdict {
        case .waiting:
            return
        case .landed:
            WalletIngest.readAgainAfterOwnMove(account: op.account)
            OwnSendPendingStore.shared.sent(usd: op.usd, feeOnly: op.feeOnly, before: op.before)
            if let started = op.started { steps.settleUnseen(started: started, ok: true) }
            let kind: NotifyKind = op.swap ? .moveSwappedPublic : .moveSentPublic
            Task { await Notifications.outcome(kind, id: note, place: place, body: String(localized: "On \(network)")) }
        case .failed:
            let words = String(localized: "It reached \(network) and failed: nothing moved but the fee")
            WalletIngest.readAgainAfterOwnMove(account: op.account)
            if let started = op.started { steps.settleUnseen(started: started, ok: false, words: words) }
            Task { await Notifications.outcome(.moveFailed, id: note, place: place, body: words) }
        case .unknown:
            // The nonce moving alone could be a revert: never said as landed.
            let words = String(localized: "Can't tell if it landed · check Transactions before sending again")
            WalletIngest.readAgainAfterOwnMove(account: op.account)
            if let started = op.started { steps.settleUnseen(started: started, ok: nil, words: words) }
            // No notification: "Sent" and "Didn't go through" would each be
            // a guess. The slip and Transactions say it.
        case .dropped:
            let words = String(localized: "Not seen on \(network) in 30 minutes. Nothing moved.")
            if let started = op.started { steps.settleUnseen(started: started, ok: false, words: words) }
            Task { await Notifications.outcome(.moveFailed, id: note, place: place, body: words) }
        }
    }
}
