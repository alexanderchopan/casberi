import Foundation
import Observation

/// **ONE SEND TO A PAYMENT-APP HANDLE.** USDC on Base from Your
/// account into Peer's escrow, for a buyer to pay the handle in dollars.
///
/// Peer registers the handle and builds the two calls (`PeerSendEngine`);
/// Your account runs them against the chain and signs them with Face ID in
/// one operation (`YourAccountChain.appCalls`, the co-signer too where the
/// account needs both keys). The send is kept as it is handed over, then found
/// in Peer's list of your sales and followed until a buyer has paid (`PeerSends`).
@MainActor @Observable
final class PeerSendMove {

    static let shared = PeerSendMove()

    enum Step: Equatable {
        case idle
        case registering
        case signing
        case waiting
        case paid
        /// Handed over, and not seen on Base: it may still land, so it is
        /// neither sent nor "not sent". The words say to check first.
        case unseen(String)
        case failed(String)
    }

    var app: PeerApp?
    var handle = ""
    private(set) var step: Step = .idle
    private(set) var waits: [PeerApp: Double] = [:]
    /// Base USDC Your account holds, in units, once read.
    private(set) var heldUnits: UInt64?
    private(set) var sent: PeerSends.Sale?

    typealias Op = YourAccountOp

    var inFlight: Bool {
        switch step { case .registering, .signing: true; default: false }
    }

    func reset() {
        step = .idle
        sent = nil
    }

    /// The wait each app usually takes, read once a launch.
    func loadWaits() async {
        guard waits.isEmpty, !DemoMode.isActive else {
            if DemoMode.isActive, waits.isEmpty { waits = Self.demoWaits }
            return
        }
        guard let w = try? await PeerSendEngine.shared.waits() else { return }
        var out: [PeerApp: Double] = [:]
        for (key, value) in w.waits { if let app = PeerApp(rawValue: key) { out[app] = value.seconds } }
        waits = out
    }

    /// Peer's thirty-day medians on 2026-12-01, for the demo, which reaches nothing.
    static let demoWaits: [PeerApp: Double] = [.cashapp: 3278, .paypal: 7900, .revolut: 7843, .venmo: 83217, .wise: 11601, .zelle: 28573]

    func waitWords(_ app: PeerApp) -> String? {
        waits[app].map { PeerSend.waitWords(seconds: $0) }
    }

    func loadHeld() async {
        guard let account = YourAccountKey.address else { return }
        let held = await YourAccountTokens.readShared(account, on: Op.base)
        let usdc = held?.first { $0.token.contract?.lowercased() == PeerSend.baseUSDC }
        heldUnits = usdc.flatMap { UInt64($0.units) } ?? (held == nil ? nil : 0)
    }

    /// Sends `dollars` to the picked handle. Nothing signs until Peer has
    /// registered the handle and the calls run clean against the chain.
    func send(dollars: Decimal) async {
        guard let app, !handle.isEmpty, let units = PeerSend.units(dollars: dollars),
              let account = YourAccountKey.address, !DemoMode.isActive else { return }
        step = .registering
        let typed = handle, shown = app.shown(typed)
        let unseen = String(localized: "Sent, and not yet seen on \(Op.base.name). Check before sending again")
        let followed = YourAccountChain.Followed()
        do {
            let plan = try await PeerSendEngine.shared.prepare(units: units, app: app.rawValue, handle: typed)
            guard PeerSend.planIsOurs(steps: plan.steps, calls: plan.txs.map { (to: $0.to, data: $0.data, value: $0.value) }, units: units) else {
                step = .failed(String(localized: "Peer's send didn't look right, so nothing was signed"))
                return
            }
            step = .signing
            // Nil when Peer did not answer, which is not "no earlier sales".
            let before = (try? await PeerSendEngine.shared.orders(owner: account))?.orders.map(\.depositId)
            let sentOp = try await YourAccountChain.$following.withValue(followed) {
                try await YourAccountChain.appCalls(
                    plan.txs.map { (to: $0.to, data: $0.data, value: $0.value) }, on: Op.base,
                    reason: String(localized: "Send $\(PeerSend.dollarsText(units)) to \(shown) on \(app.name)"),
                    signer: { SignerRequestSheet.coSigner(owner: $0, chainId: Op.base.chainId) }) { s in
                    // Kept before the bundler has it: an answer that is lost, or
                    // an app that is closed, still leaves the send to cancel.
                    guard s == .sending else { return }
                    await MainActor.run {
                        guard let id = followed.id else { return }
                        PeerSends.shared.add(.init(depositId: nil, app: app, handle: typed, units: units, transaction: nil,
                                                   at: .now, stage: .waiting,
                                                   operation: PeerSends.Sale.Operation(id: id, nonceKey: SafeABI.hex(followed.nonceKey),
                                                                                       nonce: followed.nonce),
                                                   before: before))
                    }
                }
            }
            await YourAccountTokens.forgetShared()
            guard let id = followed.id, case .landed(let tx?, _) = sentOp.outcome else {
                step = .unseen(unseen)
                return
            }
            PeerSends.shared.update(id) { $0.transaction = tx }
            sent = PeerSends.shared.sale(transaction: tx)
            step = .waiting
            NSLog("peerSend| sent | %@ | %@", app.rawValue, String(units))
            // Peer's indexer lists the sale a few seconds after it lands.
            for _ in 0..<12 {
                if let list = try? await PeerSendEngine.shared.orders(owner: account) { PeerSends.shared.adopt(list) }
                if PeerSends.shared.sale(transaction: tx)?.depositId != nil { break }
                try? await Task.sleep(for: .seconds(5))
            }
        } catch let failure as PeerSendEngine.Failure {
            step = .failed(Self.words(failure, app: app, shown: shown))
        } catch let failure as YourAccountChain.Failure {
            let words = MoveFailure.words(failure.message, moved: failure.afterSending ? .maybe : .nothing, next: failure.next)
            // Refused for good, or failed on Base: nothing left, so nothing is kept.
            if !failure.afterSending, let id = followed.id { PeerSends.shared.drop(id) }
            step = failure.afterSending ? .unseen(words) : .failed(words)
        } catch {
            step = followed.id == nil ? .failed(error.localizedDescription) : .unseen(unseen)
        }
    }

    private static func words(_ f: PeerSendEngine.Failure, app: PeerApp, shown: String) -> String {
        switch f.name {
        // Cash App is read off its public web page, there only while the
        // account's Web Profile is on (measured 2026-12-01: off, Peer could
        // not find $accountless; on, it could).
        case "PAYEE_NOT_FOUND" where app == .cashapp:
            String(localized: "Cash App can't find \(shown). Yours? Turn on Web Profile in its privacy settings.")
        case "PAYEE_NOT_FOUND": String(localized: "\(app.name) doesn't know \(shown)")
        case "PAYEE_VERIFICATION_REQUIRED": String(localized: "\(app.name) needs a check Casberi can't do yet")
        default: f.message
        }
    }

    /// Where the sends you made stand: read from Peer while one is waiting.
    func follow() async {
        for sale in PeerSends.shared.sales where sale.stage == .waiting {
            guard let id = sale.depositId, let order = try? await PeerSendEngine.shared.order(id) else { continue }
            let stage = PeerSend.stage(state: order.state)
            if stage != sale.stage { PeerSends.shared.set(stage, for: id) }
        }
    }

    /// Cancel: what no buyer holds comes back to Your account.
    func cancel(_ sale: PeerSends.Sale) async -> String? {
        guard let id = sale.depositId else { return String(localized: "Peer hasn't listed this send yet") }
        do {
            let plan = try await PeerSendEngine.shared.cancel(id)
            guard PeerSend.cancelIsOurs(plan.txs.map { (to: $0.to, data: $0.data, value: $0.value) }, depositId: id) else {
                return String(localized: "Peer's cancel didn't look right, so nothing was signed")
            }
            let done = try await YourAccountChain.appCalls(plan.txs.map { (to: $0.to, data: $0.data, value: $0.value) }, on: Op.base,
                                                           reason: String(localized: "Cancel the send to \(sale.app.shown(sale.handle))"),
                                                           signer: { SignerRequestSheet.coSigner(owner: $0, chainId: Op.base.chainId) }) { _ in }
            // Not seen is not cancelled: it stays waiting, and Cancel with it,
            // until Peer says the money came back.
            guard case .landed = done.outcome else {
                return String(localized: "Cancel sent, not yet seen · check before cancelling again")
            }
            PeerSends.shared.set(.cancelled, for: id)
            return nil
        } catch let failure as PeerSendEngine.Failure {
            return Self.words(failure, app: sale.app, shown: sale.app.shown(sale.handle))
        } catch let failure as YourAccountChain.Failure {
            return MoveFailure.words(failure.message, moved: failure.afterSending ? .maybe : .nothing, next: failure.next)
        } catch {
            return error.localizedDescription
        }
    }
}

/// The sends to handles you made, kept on this phone so Activity can say
/// "$20 to @alex on Venmo". The handle never leaves it
/// except to Peer.
@MainActor @Observable
final class PeerSends {
    static let shared = PeerSends()

    struct Sale: Codable, Equatable, Identifiable {
        var depositId: String?
        let app: PeerApp
        let handle: String
        let units: UInt64
        /// Nil until it is seen on Base.
        var transaction: String?
        let at: Date
        var stage: PeerSend.Stage
        /// The operation that carried it, asked about while `transaction` is nil.
        var operation: Operation? = nil
        /// Peer's sales for the account as listed just before it went; nil if unread.
        var before: [String]? = nil
        /// The transaction first: it never changes once known, where a
        /// deposit id may be adopted later, and the row's ref is this id.
        var id: String { transaction?.lowercased() ?? depositId ?? "\(at.timeIntervalSince1970)" }
        struct Operation: Codable, Equatable { let id: String; let nonceKey: String; let nonce: UInt64 }
        var title: String { String(localized: "$\(PeerSend.dollarsText(units)) to \(app.shown(handle)) on \(app.name)") }
    }

    static let key = "peerSends.v1"
    private(set) var sales: [Sale] = []

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let list = try? JSONDecoder().decode([Sale].self, from: data) { sales = list }
    }

    func add(_ sale: Sale) {
        sales.insert(sale, at: 0)
        save()
    }

    /// The send carried by operation `id`.
    func update(_ id: String, _ change: (inout Sale) -> Void) {
        guard let i = sales.firstIndex(where: { $0.operation?.id == id }) else { return }
        change(&sales[i])
        save()
    }

    /// Only for an operation the bundler refused for good, or Base reverted.
    func drop(_ id: String) {
        sales.removeAll { $0.operation?.id == id }
        save()
    }

    func set(_ stage: PeerSend.Stage, for depositId: String) {
        guard let i = sales.firstIndex(where: { $0.depositId == depositId }) else { return }
        sales[i].stage = stage
        save()
    }

    /// Peer's list of this account's sales: each send that went before the
    /// indexer listed it takes the one it became (`PeerSend.became`), oldest first.
    func adopt(_ list: PeerSendEngine.Orders) {
        let listed = list.orders.map { PeerSend.Listed(id: $0.depositId, total: $0.total, updatedAt: $0.updatedAt) }
        var changed = false
        for i in sales.indices.reversed() where sales[i].depositId == nil && sales[i].transaction != nil {
            guard let id = PeerSend.became(listed, units: sales[i].units, at: sales[i].at, before: sales[i].before,
                                           held: Set(sales.compactMap(\.depositId))) else { continue }
            sales[i].depositId = id
            changed = true
        }
        if changed { save() }
    }

    /// The sends' transactions as kept, for a reader off the main actor.
    nonisolated static func storedTransactions() -> Set<String> {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([Sale].self, from: data) else { return [] }
        return Set(list.compactMap { $0.transaction?.lowercased() })
    }

    #if DEBUG
    /// The sample sends, replacing whatever was kept (`-peerSendSample`).
    func replaceAll(_ list: [Sale]) { sales = list; save() }
    #endif

    func sale(transaction: String) -> Sale? {
        sales.first { $0.transaction?.lowercased() == transaction.lowercased() }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(sales) { DefaultsWrite.set(data, forKey: Self.key) }
    }
}
