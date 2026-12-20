import Foundation

/// WHAT EACH APP READS, one sentence per catalogue app (user, 2026-12-06:
/// "if some still do then we can add a line for what pages read"). Drawn
/// under the tiles on every app page (`AccountPage.reads`). Each line is
/// the bridge's truth: what lands, never more.
/// A new catalogue app adds its line here (`AppReadsTests`).
enum AppReads {
    static func line(for name: String) -> String? {
        switch name {
        case "Wallet": return String(localized: "Reads the balances and activity of accounts you follow.")
        case "Walletbeat": return String(localized: "Reads public ratings of the wallet apps you name.")
        case "ENS": return String(localized: "Reads when the names you follow expire or renew.")
        case "CardPointers": return String(localized: "Reads your cards and the offers on them.")
        case "MetaMask Card": return String(localized: "Reads your MetaMask Card spending off the chain.")
        case "Plasma One": return String(localized: "Reads your Plasma One card's daily settled total.")
        case "Apple Wallet": return String(localized: "Reads your cards' and accounts' transactions and balances.")
        case "Acorns": return String(localized: "Reads your Acorns accounts and balances.")
        case "Rocket Money": return String(localized: "Reads your subscriptions and recurring bills.")
        case "Privy": return String(localized: "Reads which apps made you an account, and what each holds.")
        case "Wise": return String(localized: "Reads your Wise balances and the transfers you sent.")
        case "SimpleFIN": return String(localized: "Reads your banks' accounts, balances and transactions.")
        case "Tacit": return String(localized: "Reads your private balance in your Tacit account.")
        case "Coinbase": return String(localized: "Reads your Coinbase balances.")
        case "Kraken": return String(localized: "Reads your Kraken balances.")
        case "Binance": return String(localized: "Reads your Binance balance.")
        case "Gemini Exchange": return String(localized: "Reads your Gemini balance.")
        case "ether.fi": return String(localized: "Reads your unstake requests and ether.fi Cash spending.")
        case "ETHBEAT": return String(localized: "Reads public risk ratings for the chains you name.")
        case "Bitrefill": return String(localized: "Reads your Bitrefill orders and balance.")
        case "Privacy.com": return String(localized: "Reads your card purchases and your cards' limits.")
        case "App Store Connect": return String(localized: "Reads your review status, customer reviews and builds, and your sales once you add your vendor number.")
        case "Stripe": return String(localized: "Reads your disputes, payouts, failed payments and balance.")
        case "Polar": return String(localized: "Reads your refunds, disputes, churn and recurring revenue.")
        case "Dodo Payments": return String(localized: "Reads your payments, refunds, disputes and subscriptions.")
        case "Contacts": return String(localized: "Reads your contacts.")
        default: return nil
        }
    }

    /// Every app with a line, for the audit.
    static let names: [String] = ["Wallet", "Walletbeat", "ENS", "CardPointers", "MetaMask Card", "Plasma One", "Apple Wallet", "Acorns", "Rocket Money", "Privy", "Wise", "SimpleFIN", "Tacit", "Coinbase", "Kraken", "Binance", "Gemini Exchange", "ether.fi", "ETHBEAT", "Bitrefill", "Privacy.com", "App Store Connect", "Stripe", "Polar", "Dodo Payments", "Contacts"]
}
