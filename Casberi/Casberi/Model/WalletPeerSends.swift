import Foundation
import SwiftData

/// **A SEND TO A PAYMENT-APP HANDLE, AS ONE ROW IN ACTIVITY.**
/// Each send this phone made (`PeerSends`) is one Wallet thing,
/// `wallet:peer:<id>`, worded by Activity's one rule: the name is who
/// (`@alexanderchopan`, `$accountless`), the line is the app and where it
/// stands ("Venmo · Waiting for a buyer", then "Paid"), the right is the
/// money, and the lead is the app's own mark.
///
/// The send's Base transaction is the row's alone: its deposit into Peer's
/// escrow, the permission it gave the escrow and the EntryPoint leg every
/// Your-account transaction carries land as no rows of their own
/// (`coveredContent`, `coversApproval`, and a prune of any already landed),
/// as Across' crossing owns its legs and a labelled seat its
/// transaction.
@MainActor
enum WalletPeerSends {

    static let refPrefix = "wallet:peer:"
    static let base = "https://basescan.org/tx/"

    /// How many waiting sends a pass asks Peer about.
    static let askPerPass = 4

    /// Explorer links of the sends' transactions: the legs `WalletIngest`
    /// must not land and `WalletRowSupersede.prune` removes.
    static func coveredContent() -> Set<String> {
        Set(PeerSends.shared.sales.compactMap { $0.transaction.map { base + $0.lowercased() } }
            + PeerSends.shared.sales.compactMap { $0.transaction.map { base + $0 } })
    }

    /// The permission a send gave Peer's escrow is part of the send.
    nonisolated static func coversApproval(txHash: String) -> Bool {
        PeerSends.storedTransactions().contains(txHash.lowercased())
    }

    /// Asks Peer where the waiting sends stand, then writes every send's row.
    @discardableResult
    static func sync(context: ModelContext, sample: Bool = false) async -> Int {
        if !sample, !YourAccountDemo.isOn { await see() }
        let sales = PeerSends.shared.sales.filter { $0.transaction != nil }
        guard !sales.isEmpty, sample || !YourAccountDemo.isOn else { return 0 }
        for sale in sales.filter({ !sample && $0.stage == .waiting && $0.depositId != nil }).prefix(askPerPass) {
            guard let id = sale.depositId, let order = try? await PeerSendEngine.shared.order(id) else { continue }
            let stage = PeerSend.stage(state: order.state)
            if stage != sale.stage { PeerSends.shared.set(stage, for: id) }
        }
        // A send listed before Peer's indexer had it: found now by its owner.
        if !sample, PeerSends.shared.sales.contains(where: { $0.depositId == nil && $0.transaction != nil }),
           let account = YourAccountKey.address,
           let listed = try? await PeerSendEngine.shared.orders(owner: account) {
            PeerSends.shared.adopt(listed)
        }
        var added = 0
        for sale in PeerSends.shared.sales {
            guard let tx = sale.transaction else { continue }
            let ref = refPrefix + sale.id
            let thing = existing(ref, context) ?? {
                let t = Thing(kind: .transaction, title: title(sale), content: base + tx + "#peer",
                              source: "Wallet", capturedAt: sale.at, sourceRef: ref)
                t.walletAddress = YourAccountKey.address
                context.insert(t)
                added += 1
                return t
            }()
            let title = title(sale)
            let amount = "$" + PeerSend.dollarsText(sale.units)
            if thing.title != title { thing.title = title }
            if thing.transferDirection != "sent" { thing.transferDirection = "sent" }
            if thing.transferAmount != amount { thing.transferAmount = amount }
            if thing.transferVenue != sale.app.name { thing.transferVenue = sale.app.name }
            let who = sale.app.shown(sale.handle)
            if thing.transferCounterparty != who { thing.transferCounterparty = who }
            let tags = ["Peer", sale.stage.rawValue]
            if thing.tags != tags { thing.tags = tags }
        }
        prune(context)
        _ = context.saveHonestly()
        return added
    }

    /// Asks Base about the sends it had not shown when they were made: one that
    /// landed takes its transaction, and with it a row and Cancel; one that
    /// failed there, or that no bundler kept, moved nothing and goes. Anything
    /// else is asked again.
    private static func see() async {
        guard let account = YourAccountKey.address else { return }
        for sale in PeerSends.shared.sales.filter({ $0.transaction == nil && $0.operation != nil }).prefix(askPerPass) {
            guard let op = sale.operation, let key = SafeABI.hexBytes(op.nonceKey) else { continue }
            let now = await YourAccountChain.followup(id: op.id, nonceKey: key, nonce: op.nonce, account: account, on: YourAccountOp.base)
            switch PublicPendingRule.verdict(receipt: now.receipt, tx: now.tx, nonceMoved: now.nonceMoved, age: Date().timeIntervalSince(sale.at)) {
            case .landed(let tx?): PeerSends.shared.update(op.id) { $0.transaction = tx }
            case .failed, .dropped: PeerSends.shared.drop(op.id)
            case .landed, .unknown, .waiting: continue
            }
        }
    }

    /// **A SEND NO BUYER TAKES WAITS FOREVER (user, 2026-12-08: "will these
    /// eventually be cleared? If not, how do I remove them").** Peer keeps
    /// the deposit in its escrow until a buyer pays or you withdraw it, so
    /// the row's sheet offers Cancel: the send still waiting and listed.
    static func waitingSale(_ thing: Thing) -> PeerSends.Sale? {
        guard let ref = thing.sourceRef, ref.hasPrefix(refPrefix) else { return nil }
        return PeerSends.shared.sales.first {
            refPrefix + $0.id == ref && $0.stage == .waiting && $0.depositId != nil
        }
    }

    /// Withdraws the send from Peer's escrow and rewrites its row
    /// ("Cancelled", out of Under way). The failure's words, or nil.
    static func cancel(_ thing: Thing, context: ModelContext) async -> String? {
        guard let sale = waitingSale(thing) else { return String(localized: "This send is no longer waiting") }
        if let failure = await PeerSendMove.shared.cancel(sale) { return failure }
        await sync(context: context)
        return nil
    }

    /// "@alexanderchopan — Venmo · Waiting for a buyer": the seam is the
    /// line, so the name stays who and the line says the rest.
    static func title(_ sale: PeerSends.Sale) -> String {
        "\(sale.app.shown(sale.handle)) — \(sale.app.name) · \(stageWords(sale.stage))"
    }

    static func stageWords(_ stage: PeerSend.Stage) -> String {
        switch stage {
        case .waiting: String(localized: "Waiting for a buyer")
        case .paid: String(localized: "Paid")
        case .cancelled: String(localized: "Cancelled")
        }
    }

    /// The sends' own transactions' other rows, landed before a send was
    /// known: its permission and its legs.
    private static func prune(_ context: ModelContext) {
        let txs = Set(PeerSends.shared.sales.compactMap { $0.transaction?.lowercased() })
        guard let first = PeerSends.shared.sales.map(\.at).min(), !txs.isEmpty else { return }
        let since = first.addingTimeInterval(-86_400)
        let d = FetchDescriptor<Thing>(predicate: #Predicate { $0.source == "Wallet" && $0.capturedAt >= since })
        guard let rows = try? context.fetch(d) else { return }
        let doomed = rows.filter { row in
            guard row.isLive, let ref = row.sourceRef, !ref.hasPrefix(refPrefix) else { return false }
            let lowered = ref.lowercased() + " " + row.content.lowercased()
            return txs.contains { lowered.contains($0) }
        }
        guard !doomed.isEmpty else { return }
        SpotlightIndex.remove(ids: doomed.map(\.id))
        for row in doomed { context.delete(row) }
        NSLog("walletPeerSends| folded %d rows into their sends", doomed.count)
    }

    private static func existing(_ ref: String, _ context: ModelContext) -> Thing? {
        var d = FetchDescriptor<Thing>(predicate: #Predicate { $0.sourceRef == ref })
        d.fetchLimit = 1
        return try? context.fetch(d).first
    }
}
