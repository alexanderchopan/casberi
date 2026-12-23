import Foundation

/// **HOW YOUR ACCOUNTS WORK (prd §1948).** The words of the page behind
/// Account's "How your accounts work": an intro, then each account under its
/// name and Public or Private (no line under it: user, "they are kind of misleading"), open to Receive, Send (Swap for Railgun) and
/// Earns, each with its "Good to know". The words were settled with the user
/// line by line (2026-11-23); Privacy Pools' and Aztec's were corrected by
/// the sessions that built them. Privacy Pools' minimum, rates and fee are
/// read live (`ReceiveWords.Pools`); unread, the line says so without a number.
///
/// Learning lives here; Send and Receive carry only the rule that changes the
/// move in hand, when it applies (prd §1948 item 4).
enum AccountsGuide {
    struct Part: Identifiable, Hashable {
        let title: String
        let paragraphs: [String]
        /// Written to follow a label mid-sentence, so it starts in lower
        /// case; drawn through `noteSentence`.
        var goodToKnow: String?
        /// What the note's glyph says aloud: "Good to know", or a label that
        /// states a fact, which is also drawn (`namedLabel`).
        var noteLabel: String = String(localized: "Good to know")
        var id: String { title }

        /// The note as a sentence of its own (prd §2051): its first letter
        /// raised, in the note's own language, so no translation moves.
        var noteSentence: String? {
            guard let note = goodToKnow, let first = note.first else { return nil }
            return String(first).localizedUppercase + note.dropFirst()
        }

        /// A label that states a fact is drawn over its note; "Good to know"
        /// is the glyph's alone.
        var namedLabel: String? {
            goodToKnow != nil && noteLabel != String(localized: "Good to know") ? noteLabel : nil
        }
    }

    struct Account: Identifiable, Hashable {
        enum Kind { case `public`, `private` }
        let id: String
        let name: String
        let kind: Kind
        let parts: [Part]
        /// Aztec's name wears its ink (prd §1779).
        var aztec = false
        /// Its Receive mark (user, 2026-12-10: "ok re c"): the guide names
        /// each account as Receive draws it, on the plate's own fill.
        var mark: String {
            switch id {
            case "aztec": "brand-aztec"
            case "pools": "brand-privacy-pools"
            case "railgun": "brand-railgun"
            case "tacit": "brand-tacit"
            default: "brand-safe"
            }
        }
    }

    static var title: String { String(localized: "How your accounts work") }
    /// No count: Tacit is a private place only once you open it (prd §1971),
    /// so a number here was wrong for someone (#617).
    static var intro: String { String(localized: "One of your accounts is public; the rest are private.") }
    static var lede: String {
        String(localized: "Anyone can see what your public account holds and sends. Your private accounts keep that hidden, and each one does it differently.")
    }

    static func kindWord(_ kind: Account.Kind) -> String {
        kind == .public ? String(localized: "Public") : String(localized: "Private")
    }

    static func accounts(pools: ReceiveWords.Pools) -> [Account] {
        let receive = String(localized: "Receive"), send = String(localized: "Send")
        let earns = String(localized: "Earns"), swap = String(localized: "Swap")
        // **PRIVATE FIRST, A–Z, as Receive (user, 2026-12-10, option C).**
        return [
            Account(id: "aztec", name: "Aztec", kind: .private,
                    parts: [
                        Part(title: receive,
                             paragraphs: [String(localized: "Move USDC, ETH or WETH in from your public account on Ethereum; ETH is wrapped to WETH on the way. Shield, Aztec's bridge, carries it over. Shield takes 0.5%, and Ethereum's gas comes from your public account. Your first move also turns a little of what you move into Aztec's gas. Only another Aztec account can pay your Aztec address, in USDC or WETH.")],
                             goodToKnow: String(localized: "this \(ThisDevice.name) can move in up to $100 a day. More than that needs a co-signer with a Human Passport score of 20 or more. Shield then sets how much each move can be, by that score.")),
                        Part(title: send,
                             paragraphs: [String(localized: "Send to another Aztec account in about 20 seconds; who, what and how much stay private. Or send out to any Ethereum address, your public account included; it arrives as WETH. Shield takes 0.5%. About an hour later, claim it on Ethereum from Home, one Face ID.")],
                             goodToKnow: String(localized: "this \(ThisDevice.name) can send out up to $100 a day. More than that needs a co-signer with a Human Passport score of 20 or more. With Co-signer on, your co-signer approves every Aztec transaction: each send, each send out, and anything an Aztec app asks for. Moving money in is never asked.")),
                        Part(title: earns, paragraphs: [String(localized: "Nothing.")]),
                    ],
                    aztec: true),
            Account(id: "pools", name: "Privacy Pools", kind: .private,
                    parts: [
                        Part(title: receive,
                             paragraphs: [
                                String(localized: "Send ETH or USDC on Ethereum or Base, or ETH or USDG on Robinhood, to your Privacy Pools address. It's a new address each time. Casberi moves it into Privacy Pools on Ethereum, bringing it over from Base or Robinhood first. USDG arrives as USDC."),
                                String(localized: "Privacy Pools checks each payment before you can send it, usually within 15 minutes, sometimes a few hours."),
                             ],
                             goodToKnow: poolsMinimum(pools)),
                        Part(title: send,
                             paragraphs: [String(localized: "Send ETH or USDC to anyone on Ethereum, Base or Robinhood, or USDT on Ethereum. A relayer sends it for you, so your public account never appears. The relayer takes a small fee. To someone with their own Privacy Pools account, it stays private.")],
                             goodToKnow: String(localized: "you can send only what Privacy Pools has approved.")),
                        // A swap inside it shipped 2026-12-14 (`PoolsSwapSheet`); the
                        // guide said there was none until 2026-12-23.
                        Part(title: swap,
                             paragraphs: [String(localized: "Swap ETH, USDC and USDT without leaving Privacy Pools.")],
                             goodToKnow: String(localized: "Privacy Pools checks the swapped money again before you can send it.")),
                        Part(title: earns, paragraphs: [poolsEarns(pools)]),
                    ]),
            Account(id: "railgun", name: "Railgun", kind: .private,
                    parts: [
                        Part(title: receive,
                             paragraphs: [String(localized: "Anyone on Ethereum can pay your Railgun address, in any token. It's usually yours to use within minutes. You can also move any token in from your public account. For ETH and USDC you pick Railgun or Privacy Pools, where they earn. A move in is private in about an hour, once Railgun checks it.")],
                             goodToKnow: String(localized: "any amount moves in. Railgun takes 0.25%.")),
                        Part(title: send,
                             paragraphs: [String(localized: "Send to anyone with Railgun, and it stays private: only they can see it. Or send to anyone on Ethereum: a Railgun broadcaster, or a new address of yours paying gas from your private ETH, sends it for you, so your public account never shows up. You see the cost before you send. You can also send back to your public account.")],
                             goodToKnow: String(localized: "Railgun takes 0.25% when money leaves Railgun. Sending to another Railgun user doesn't leave it.")),
                        Part(title: swap,
                             paragraphs: [String(localized: "Swap your Railgun tokens for DAI, USDT, WBTC, WETH, LINK, UNI or AAVE without leaving Railgun.")],
                             goodToKnow: String(localized: "the tokens go out to Uniswap and back in, in one transaction, so Railgun takes 0.25% each way, 0.5% in all.")),
                        Part(title: earns, paragraphs: [String(localized: "Nothing.")]),
                    ]),
            // A Tacit account is made on Tacit's site, which the + thread opens
            // in the app ("Make it here"), so the guide says so (2026-12-23).
            Account(id: "tacit", name: TacitAccount.name, kind: .private,
                    parts: [
                        Part(title: receive,
                             paragraphs: [String(localized: "Make the TAC in your public account or your co-signer's wallet private, or swap ETH into private TAC, USD or BTC. Anyone can also pay you with your Tacit link, on Tacit's site, without Casberi.")],
                             goodToKnow: String(localized: "make a Tacit account on Tacit's site, here or on a computer, with your co-signer's wallet, and Casberi opens it with that wallet. Casberi never stores its key: the account closes when Casberi does.")),
                        Part(title: send,
                             paragraphs: [String(localized: "Send to another Tacit account, or back to your public account, your co-signer or a new address of yours, which Tacit pays out on Ethereum. You see the fee before you send.")],
                             goodToKnow: String(localized: "private TAC isn't public, but Tacit's servers read it.")),
                        Part(title: earns, paragraphs: [String(localized: "Private TAC earns a share of Tacit's fees. Farms are in Earn.")]),
                    ]),
            // Named as Receive names it (spec 2026-12-10 item 9), not "Safe".
            Account(id: "safe", name: ReceiveWords.name(.public), kind: .public,
                    parts: [
                        Part(title: receive,
                             paragraphs: [String(localized: "Any token, on Base, Ethereum or Robinhood, at your public address. Ready in seconds. Casberi reads it over Tor.")]),
                        Part(title: send,
                             paragraphs: [String(localized: "Any token, to any address on Base, Ethereum or Robinhood, over Tor. This \(ThisDevice.name) signs; with Co-signer on, your co-signer signs too. Anyone can see it.")],
                             goodToKnow: String(localized: "moving your own money between Base, Ethereum and Robinhood goes through Across, over Tor.")),
                        Part(title: earns, paragraphs: [String(localized: "Nothing until you lend it.")]),
                    ]),
        ]
    }

    /// The minimum as Privacy Pools reads it; unread, said without a number (§83).
    static func poolsMinimum(_ pools: ReceiveWords.Pools) -> String {
        guard let least = pools.leastWords else {
            return String(localized: "each payment has a minimum, read from Privacy Pools. With USDC or USDG, include a little ETH for the network fee.")
        }
        return String(localized: "send at least \(least) each time. With USDC or USDG, include a little ETH for the network fee.")
    }

    /// What it earns as read; unread, the fact without the figures.
    static func poolsEarns(_ pools: ReceiveWords.Pools) -> String {
        func p(_ r: Double) -> String { (r * 100).formatted(.number.precision(.fractionLength(1))) + "%" }
        let rates: String? = switch (pools.usdcRate, pools.ethRate) {
        case let (u?, e?): String(localized: "currently about \(p(u)) on USDC and \(p(e)) on ETH")
        case let (u?, nil): String(localized: "currently about \(p(u)) on USDC")
        case let (nil, e?): String(localized: "currently about \(p(e)) on ETH")
        default: nil
        }
        var words = rates.map { String(localized: "Your balance earns interest in Aave from the moment it arrives, \($0).") }
            ?? String(localized: "Your balance earns interest in Aave from the moment it arrives.")
        if let fee = pools.feePercent {
            words += " " + String(localized: "Privacy Pools keeps \(fee)% of the interest.")
        }
        return words
    }
}
