import Foundation

/// **WHAT YOUR ACCOUNT MAY SEND TO JOIN A TACIT FARM (2026-12-08).** Tacit's
/// zap answers with one transaction; before Face ID is asked, this holds it
/// to what the quote said: Tacit's router and no more ETH than you were shown
/// (Tacit's own slack: the legs may cost 1/50 more by the time the share is
/// proved, `farm/zap.js` SLACK). Foundation only.
enum TacitFarmCheck {
    /// Tacit's router (`dapp/farm/app.js` ROUTER, the pool library's
    /// `cfg.router`): its `zapETHIntoFarm` adds, shields and settles at once.
    static let router = "0x000000005dA3E3B73726af3c774Deeb9472D4992"
    static let slack: Decimal = 50

    /// `eth` as typed ("0.05", "1,2") in wei, a decimal integer string, or
    /// nil for anything that is not an amount above zero with 18 places at most.
    static func wei(_ eth: String) -> String? {
        let t = eth.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), !parts[0].isEmpty || parts.count == 2,
              parts.allSatisfy({ $0.allSatisfy { ("0"..."9").contains($0) } }),
              parts.count == 1 || (1...18).contains(parts[1].count) else { return nil }
        let whole = String(parts[0]), frac = parts.count == 2 ? String(parts[1]) : ""
        let digits = (whole + frac.padding(toLength: 18, withPad: "0", startingAt: 0)).drop { $0 == "0" }
        guard !digits.isEmpty, digits.count <= 30 else { return nil }
        return String(digits)
    }

    /// A 0x-hex amount (the engine's) as a Decimal of whole units at
    /// `decimals`; nil for anything else.
    static func amount(_ hex: String?, decimals: Int = 18) -> Decimal? {
        guard let hex, hex.lowercased().hasPrefix("0x") else { return nil }
        let body = hex.dropFirst(2)
        guard !body.isEmpty, body.count <= 32 else { return nil }
        var n = Decimal(0)
        for c in body {
            guard let d = c.hexDigitValue else { return nil }
            n = n * 16 + Decimal(d)
        }
        return n / pow(Decimal(10), decimals)
    }

    /// Why the transaction may not be sent, or nil when it is the one quoted.
    static func problem(to: String, value: String, data: String, quoted: String?) -> String? {
        guard to.lowercased() == router.lowercased() else { return String(localized: "Tacit asked to send to another contract, so nothing was sent") }
        guard data.lowercased().hasPrefix("0x"), data.count > 10 else { return String(localized: "Tacit's transaction could not be read, so nothing was sent") }
        guard let asked = amount(value), let shown = amount(quoted), shown > 0 else {
            return String(localized: "Tacit's transaction could not be read, so nothing was sent")
        }
        guard asked <= shown + shown / slack else { return String(localized: "The pool moved: it now asks more ETH than you were shown. Nothing was sent") }
        return nil
    }
}
