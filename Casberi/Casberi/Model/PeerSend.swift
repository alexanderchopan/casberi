import Foundation

/// SEND TO A PAYMENT-APP HANDLE, ITS WORDS AND RULES.
///
/// Foundation only, so `scripts/peer-send-selftest.sh` holds it without the
/// app. The engine is `PeerSendEngine`; the page is Send's.
enum PeerApp: String, CaseIterable, Codable, Hashable, Sendable {
    // A–Z, the order the To row draws them.
    case cashapp, paypal, revolut, venmo, wise, zelle

    var name: String {
        switch self {
        case .cashapp: "Cash App"
        case .paypal: "PayPal"
        case .revolut: "Revolut"
        case .venmo: "Venmo"
        case .wise: "Wise"
        case .zelle: "Zelle"
        }
    }

    /// What the chip asks for once the app is picked first.
    var askFor: String {
        switch self {
        case .cashapp: String(localized: "Cashtag")
        case .paypal: String(localized: "PayPal.Me username")
        case .revolut: String(localized: "Revtag")
        case .venmo: String(localized: "Venmo username")
        case .wise: String(localized: "Wisetag")
        case .zelle: String(localized: "Zelle email or phone")
        }
    }

    /// The handle as it is shown: Cash App with its $, Venmo, Revolut and
    /// Wise with an @, PayPal and Zelle as typed.
    func shown(_ handle: String) -> String {
        let bare = PeerSend.bare(handle, for: self)
        switch self {
        case .cashapp: return "$" + bare
        case .venmo, .revolut, .wise: return "@" + bare
        case .paypal, .zelle: return bare
        }
    }
}

enum PeerSend {
    /// Who carries a send to a payment app: a name, never translated.
    static let through = "Peer"

    /// Send offers payment apps. One switch, so the row and the
    /// rows can be taken out together.
    static let offered = true

    /// The apps a typed handle could belong to. `$` is Cash
    /// App's alone; `@` is Venmo's, Revolut's or Wise's, each asked; a
    /// paypal.me link is PayPal's; an email or a ten-digit US number is
    /// Zelle's. Anything else is not a handle: it stays a name or an address.
    static func apps(forTyped typed: String) -> [PeerApp] {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 2 else { return [] }
        if t.hasPrefix("$") { return validBody(t.dropFirst()) ? [.cashapp] : [] }
        if t.hasPrefix("@") { return validBody(t.dropFirst()) ? [.revolut, .venmo, .wise] : [] }
        let lower = t.lowercased()
        if lower.hasPrefix("paypal.me/") || lower.hasPrefix("https://paypal.me/") || lower.hasPrefix("www.paypal.me/") {
            return validBody(Substring(bare(t, for: .paypal))) ? [.paypal] : []
        }
        if isEmail(t) || isUSPhone(t) { return [.zelle] }
        return []
    }

    /// The handle without its app's sign or link, as Peer keeps it.
    static func bare(_ handle: String, for app: PeerApp) -> String {
        var h = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        switch app {
        case .cashapp: while h.hasPrefix("$") { h.removeFirst() }
        case .venmo, .revolut, .wise: while h.hasPrefix("@") { h.removeFirst() }
        case .paypal:
            for prefix in ["https://", "http://", "www."] where h.lowercased().hasPrefix(prefix) { h.removeFirst(prefix.count) }
            if h.lowercased().hasPrefix("paypal.me/") { h.removeFirst("paypal.me/".count) }
            while h.hasSuffix("/") { h.removeLast() }
        case .zelle: h = h.lowercased()
        }
        return h
    }

    /// Letters, digits, `-`, `_` and `.`, two to thirty of them.
    static func validBody(_ s: Substring) -> Bool {
        guard (2...30).contains(s.count) else { return false }
        return s.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == ".") }
    }

    static func isEmail(_ s: String) -> Bool {
        let parts = s.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, parts[1].contains("."),
              !parts[1].hasPrefix("."), !parts[1].hasSuffix(".") else { return false }
        return !s.contains(" ")
    }

    static func isUSPhone(_ s: String) -> Bool {
        let digits = s.filter(\.isNumber)
        let allowed = s.allSatisfy { $0.isNumber || " ()-+.".contains($0) }
        return allowed && (digits.count == 10 || (digits.count == 11 && digits.hasPrefix("1")))
    }

    /// The wait as a fact: Peer's median for that app over
    /// thirty days, rounded up, never a countdown.
    static func waitWords(seconds: Double) -> String {
        guard seconds > 0 else { return String(localized: "When a buyer pays") }
        let hours = seconds / 3600
        if hours <= 1 { return String(localized: "Usually within an hour") }
        if hours <= 12 { return String(localized: "Usually within \(Int(hours.rounded(.up))) hours") }
        if hours <= 30 { return String(localized: "Usually within a day") }
        return String(localized: "Usually within \(Int((hours / 24).rounded(.up))) days")
    }

    /// Dollars to Base USDC's six-decimal units.
    static func units(dollars: Decimal) -> UInt64? {
        guard dollars > 0 else { return nil }
        var scaled = dollars * 1_000_000
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .down)
        return UInt64(exactly: NSDecimalNumber(decimal: rounded).uint64Value).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Base USDC, and Peer's escrow on Base (read off the SDK's built calls,
    /// 2026-12-01): the only two contracts a send to a handle may touch.
    static let baseUSDC = "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"
    static let escrow = "0x777777779d229cdf3110e9de47943791c26300ef"

    /// "20" or "20.50": units as dollars, no sign.
    static func dollarsText(_ units: UInt64) -> String {
        let cents = (units + 5_000) / 10_000
        return cents % 100 == 0 ? String(cents / 100) : String(format: "%d.%02d", cents / 100, cents % 100)
    }

    /// The engine's two calls are what a send to Peer is: approve Base USDC
    /// to Peer's escrow for exactly this amount, then that escrow's deposit,
    /// no ETH in either. Anything else is not signed.
    static func planIsOurs(steps: [String], calls: [(to: String, data: String, value: String)], units: UInt64) -> Bool {
        guard steps == ["approve", "createDeposit"], calls.count == 2 else { return false }
        let approve = calls[0], deposit = calls[1]
        guard approve.to.lowercased() == baseUSDC, approve.value == "0", deposit.value == "0",
              deposit.to.lowercased() == escrow, deposit.data.lowercased().hasPrefix("0x") else { return false }
        let data = approve.data.lowercased().dropFirst(2)
        guard data.hasPrefix("095ea7b3"), data.count >= 8 + 128 else { return false }
        let spender = "0x" + data.dropFirst(8 + 24).prefix(40)
        let word = data.dropFirst(8 + 64).prefix(64)
        guard word.dropLast(16).allSatisfy({ $0 == "0" }), let amount = UInt64(word.suffix(16), radix: 16) else { return false }
        return spender == escrow && amount == units && depositTermsOk(deposit.data, units: units)
    }

    /// The deposit itself, read in Swift (Fable review 2026-12-19): the
    /// engine writes it, so the call must be the escrow's `createDeposit`
    /// (0xab3532c8, the selector its deployed code answers, read 2026-12-19)
    /// of Base USDC for exactly this amount. Its tuple is dynamic: word 0
    /// points at it, and token and amount are its first two words. The
    /// rate's floor is not read yet: a real sale's oracle settings were not
    /// measured, and a guessed floor would refuse every send.
    static func depositTermsOk(_ hex: String, units: UInt64) -> Bool {
        let data = Array(hex.lowercased())
        guard data.count >= 10, String(data.prefix(10)) == "0xab3532c8" else { return false }
        let body = Array(data.dropFirst(10))
        func word(_ i: Int) -> String? { i >= 0 && (i + 1) * 64 <= body.count ? String(body[(i * 64)..<((i + 1) * 64)]) : nil }
        func small(_ w: String) -> UInt64? { w.dropLast(16).allSatisfy { $0 == "0" } ? UInt64(w.suffix(16), radix: 16) : nil }
        guard let head = word(0).flatMap(small), head % 32 == 0,
              let token = word(Int(head / 32)), token.prefix(24).allSatisfy({ $0 == "0" }),
              "0x" + token.suffix(40) == baseUSDC,
              let amount = word(Int(head / 32) + 1).flatMap(small) else { return false }
        return amount == units
    }

    /// Cancel's calls (Fable review 2026-12-19): only `withdrawDeposit` of
    /// this deposit, after `pruneExpiredIntents` of it when buyers' holds
    /// expired, on Peer's escrow, no ETH. Selectors read off the deployed
    /// code. Peer names a deposit by its escrow and its number
    /// (`0x…_42`); one whose number does not read is not signed for.
    static func cancelIsOurs(_ calls: [(to: String, data: String, value: String)], depositId: String) -> Bool {
        guard let wanted = depositId.split(whereSeparator: { "_:".contains($0) }).last.flatMap({ UInt64($0) }) else { return false }
        return !calls.isEmpty && calls.count <= 2 && calls.allSatisfy { call in
            let data = Array(call.data.lowercased())
            guard call.to.lowercased() == escrow, call.value == "0", data.count >= 10 + 64,
                  ["0x33289a46", "0x3abb7c06"].contains(String(data.prefix(10))) else { return false }
            let word = String(data[10..<74])
            return word.dropLast(16).allSatisfy({ $0 == "0" }) && UInt64(word.suffix(16), radix: 16) == wanted
        }
    }

    /// A sale as Peer lists it: its amount in units, and when the chain last
    /// changed it (Unix seconds).
    struct Listed: Equatable { let id: String; let total: String; let updatedAt: Double? }

    /// Which listed sale (newest first) a send became: one no other send
    /// holds, and that was not there before it went, of its amount first.
    /// Where the list before was not read, only one of its amount that changed
    /// since, so an old sale is never read, or cancelled, as this one. The
    /// oldest that fits, as sends are asked for oldest first.
    static func became(_ listed: [Listed], units: UInt64, at: Date, before: [String]?, held: Set<String>) -> String? {
        let free = listed.filter { !held.contains($0.id) && !(before ?? []).contains($0.id) }
        let same = free.filter { $0.total == String(units) }
        if before != nil { return (same.last ?? free.last)?.id }
        return same.last { ($0.updatedAt ?? 0) >= at.timeIntervalSince1970 - 300 }?.id
    }

    /// Where a send stands, in Status's words.
    enum Stage: String, Codable, Equatable { case waiting, paid, cancelled }

    static func stage(state: String) -> Stage {
        switch state {
        case "delivered": .paid
        case "returned": .cancelled
        default: .waiting
        }
    }
}

/// The handle picked in Send's To: the app and the handle as typed.
struct PeerPick: Equatable, Hashable {
    let app: PeerApp
    let handle: String
    /// An amount already typed (DEBUG's `-peerSendTo "pick:<id>:<handle>|<amount>"`).
    var amount: String? = nil
}
