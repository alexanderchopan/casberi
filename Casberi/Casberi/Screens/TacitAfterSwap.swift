import Foundation

/// **TAC YOU JUST BOUGHT CAN GO PRIVATE.** A swap leaves TAC in
/// your public account, and Make private was a trip through Earn. The swap's
/// end offers it, the amount filled in. Nothing moves until you hold to sign.
@MainActor
enum TacitAfterSwap {
    /// The offer's words, on the toast and the swap's receipt row alike. Kept
    /// here, not in Move: Make private stays out of Move's verbs, and
    /// this is an offer after a swap, never a verb.
    static var verb: String { String(localized: "Make private") }

    /// The amount Make private opens on; taken once by its sheet.
    static var opening: String?

    /// How long the offer stands.
    static let stands: Double = 8

    /// The TAC a batch bought into your own account on Ethereum, as Make
    /// private's amount; nil for anything else, with no Tacit account, or
    /// while its first pool takes nothing new.
    static func bought(_ batch: [YourAccountChain.Item], on network: YourAccountOp.Network) -> String? {
        guard TacitFirstPool.takesDeposits, TacitAccount.shared.connected, network.chainId == YourAccountOp.ethereum.chainId else { return nil }
        let units = batch.reduce(Decimal(0)) { sum, item in
            guard case .swap(let x) = item, !x.crosses, x.payee == nil,
                  x.buy.contract?.lowercased() == TacitPocket.tacToken.lowercased() else { return sum }
            return sum + (Decimal(string: x.quote.buyAmount) ?? 0)
        }
        guard units > 0 else { return nil }
        var exact = units / pow(Decimal(10), 18), down = Decimal()
        NSDecimalRound(&down, &exact, 8, .down)
        return down > 0 ? NSDecimalNumber(decimal: down).stringValue : nil
    }

    /// The offer, once the capsule has said the swap landed. Said nowhere if
    /// you have opened Move again: it would stand under the sheet.
    static func offer(_ tac: String, after seconds: Double, in chrome: ShellChrome) {
        Task { @MainActor in
            // The sheet opens on what your account holds now.
            async let read: Void = TacitAccount.shared.readPublic()
            try? await Task.sleep(for: .seconds(seconds))
            guard !chrome.moveTray, let shown = Double(tac) else { return await read }
            privateLog("tacitAfterSwap| offered | %@", tac)
            chrome.flash(String(localized: "You got \(TacitShieldSheet.tacText(shown))"),
                         action: .init(label: verb) {
                             opening = tac
                             chrome.toast = nil
                             chrome.toastAction = nil
                             chrome.moveTacitIn = true
                             chrome.moveTray = true
                         }, mark: TacitAccount.name, seconds: stands)
            await read
        }
    }
}
