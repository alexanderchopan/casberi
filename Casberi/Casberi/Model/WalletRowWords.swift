import Foundation

/// **A MONEY ROW'S NAME FITS ITS ONE LINE.** The Wallet's rows
/// draw a one-line name ("don't wrap them"), and two bridges store a
/// whole sentence as the title, so the row cut its tail: "Swapped 0.0136 ETH
/// → 32.55 USDC on…" and "1 of 2 signatures collected on deposit e t h". The
/// sentence stays in the store — `SwapStage`, `MoneyReceipt` and the sheet
/// parse it — and the row reads it into the anatomy's three slots instead:
///
/// - **A swap** is the trade as it reads, its verb left to the swap glyph:
/// "0.0136 ETH for 32.55 USDC", the venue on the line ("On
///   Uniswap"), and VoiceOver keeps "Swapped …" (`spoken`). It was the
///   pair, "ETH → USDC on Uniswap", with the amounts on either side.
/// - **A move between your own accounts** names the two accounts
///   ("accountless.eth → You") and puts the amount on the right with no
///   sign and no colour, because the money stayed yours.
/// - **A Safe row** names the act ("Deposit ETH", "Transfer of 1,500 USDC to
///   payroll.eth") and puts the count on the line ("1 of 2 signed"), ahead
///   of the clause the seam carried ("your signature is needed"), which
///   `NeedsYouWords` still drops under the heading that says it.
///
/// The stored shapes are `WalletIngest.swapThing`'s, `SolanaActivity.story`'s
/// and `SafeBridge.rowFace`'s; any other title reads nil and the row draws
/// the seam as before. Foundation-only; `wallet-row-words-selftest.sh`
/// compiles it whole.
///
/// **ONE RULE FOR EVERY ACTIVITY ROW (user, 2026-11-29: "i'd also
/// like to better standardize how our wallet activity rows are titled").**
/// The NAME is who or where: the other side. When the money stayed yours (a
/// move between your places, a swap, a buy, making it private) it is the
/// pair "A → B". Never a verb, an amount or a sentence. The LINE is what
/// happened, one verb and one fact ("Received · 500 USDC", "Sent · £820 →
/// €961"). The RIGHT is the money: − out, + in, unsigned grey when it stayed
/// yours.
enum WalletRowWords {
    struct Words: Equatable {
        /// The row's name.
        var name: String
        /// The signed figure for the trailing column, nil when the title
        /// carries no amount in.
        var figure: String? = nil
        /// The line's first clause.
        var clause: String? = nil
        /// What the title's seam said, for the row's own Needs-you trim.
        var qualifier: String? = nil
        /// What VoiceOver says for the name, when the drawn name dropped a
        /// word the glyph carries ("Swapped 0.5 ETH for 1,240 USDC").
        var spoken: String? = nil
        /// The figure is money that stayed yours (a move between your own
        /// accounts): unsigned, in the primary ink, never the received green.
        var stayed = false
        /// The figure is what a card paid out: unsigned, in the primary ink,
        /// as a shop's row reads ("Blue Bottle · $6.50").
        var spent = false
        /// What the row did, when its verb left the name for the lead's
        /// glyph. nil: the verb, if any, is still in the name.
        var act: WalletActionMark.Action? = nil
        /// The figure is money that came in: signed, in the received green.
        var received = false
        /// The line says a state still waiting on someone ("Sending · …"):
        /// drawn in the attention ink.
        var waits = false
        /// The name is only the asset ("USDC"): nobody and nowhere was named,
        /// so the row names the other side itself (its tail, else its app).
        var nameIsAsset = false
    }

    /// The row's words off a stored title; nil for a title in another shape.
    static func read(_ title: String) -> Words? {
        swap(title) ?? safe(title) ?? moved(title) ?? spent(title) ?? wise(title)
            ?? bought(title) ?? refill(title) ?? registered(title) ?? acted(title)
    }

    // MARK: - The verb is the glyph

    /// **THE GLYPH SAYS THE VERB (user, 2026-11-26: "if we were
    /// using an icon for in vs out we wouldn't need to see 'received' would
    /// we? same for swap and all the other verbs").** "Received 5.214713 USDC
    /// privately on Aztec" ran off its row. Every own act whose verb has a
    /// glyph (`WalletActionMark.Action`) drops the verb: where it went or
    /// who it was is the name, the amount stands on the right, signed only
    /// when the money left you or came in. A verb with no glyph (Staked,
    /// Claimed, Wrapped) keeps its sentence and its row reads nil here.
    /// VoiceOver keeps the sentence (`spoken`).
    static func acted(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        let s = seam.name
        if s.hasPrefix("Approved ") { return granted(seam) }
        if s.hasPrefix("Revoked ") { return revoked(seam) }
        // The verb, the clause that names where or who, and the sign.
        let verbs: [(verb: String, joint: String?, act: WalletActionMark.Action, sign: String, said: String)] = [
            ("Received ", " from ", .received, "+", String(localized: "Received")),
            ("Sent ", " to ", .sent, "−", String(localized: "Sent")),
            ("Deposited ", " into ", .deposited, "", String(localized: "Deposited")),
            ("Withdrew ", " from ", .withdrew, "", String(localized: "Withdrew")),
            // Into and back out of a private place (Railgun's, Privacy Pools'
            // own rows, 2026-11-27): your money, moved, unsigned.
            ("Shielded ", " into ", .deposited, "", String(localized: "Made private")),
            ("Put ", " into ", .deposited, "", String(localized: "Made private")),
            ("Reclaimed ", " from ", .withdrew, "", String(localized: "Made public")),
            ("Minted ", " on ", .minted, "+", String(localized: "Minted")),
            ("Burned ", nil, .burned, "−", String(localized: "Burned")),
        ]
        guard let v = verbs.first(where: { s.hasPrefix($0.verb) }) else { return nil }
        var rest = String(s.dropFirst(v.verb.count))
        // A private receive says where it landed with " on ": "Received 5 USDC
        // privately on Aztec" (`AztecAccountStore`).
        var place: String?
        for joint in [v.joint, v.act == .received ? " on " : nil].compactMap({ $0 }) {
            guard place == nil, let r = rest.range(of: joint, options: .backwards) else { continue }
            let named = rest[r.upperBound...].trimmingCharacters(in: .whitespaces)
            guard !named.isEmpty else { continue }
            place = named
            rest = String(rest[..<r.lowerBound])
        }
        var privately = false
        // A send out of a private place names it after the amount ("Sent 1.1
        // DAI privately on Starfish", "Sent 0.1 DAI from Starfish to ...6a66").
        // Left in, the place rode the figure and squeezed the name beside it
        // to a letter a line. The figure is the amount alone; VoiceOver keeps
        // the sentence.
        if v.act == .sent {
            if let r = rest.range(of: " privately on ", options: .backwards) {
                privately = true
                rest = String(rest[..<r.lowerBound])
            } else if let r = rest.range(of: " from ", options: .backwards) {
                rest = String(rest[..<r.lowerBound])
            }
        }
        if rest.hasSuffix(" privately") {
            privately = true
            rest = String(rest.dropLast(" privately".count))
        }
        let what = leg(rest)
        // Something to name: an amount, a place, or a piece a mint or a burn
        // made ("Burned an NFT"). A Wise stage ("Sent · £820 → €961 · Rent")
        // has none of them and keeps its words.
        guard let lead = what.symbol.first, lead.isLetter || lead.isNumber || lead.isCurrencySymbol,
              what.amount != nil || place != nil || v.act == .minted || v.act == .burned
        else { return nil }
        // "Burned an NFT": no amount, the thing itself is the name.
        let thing = what.amount == nil ? actName(what.symbol) : what.symbol
        // Into or out of a private place is your money moving between your
        // own two places: the pair names it.
        let hidden = place.map { privatePlaces.contains($0) } ?? false
        var name = place ?? thing
        if hidden, v.act == .deposited, let place { name = "\(publicSide) → \(place)" }
        if hidden, v.act == .withdrew, let place { name = "\(place) → \(publicSide)" }
        var said = v.said
        if hidden, v.act == .deposited { said = String(localized: "Made private") }
        if hidden, v.act == .withdrew { said = String(localized: "Made public") }
        if privately, v.act == .received { said = String(localized: "Received privately") }
        if privately, v.act == .sent { said = String(localized: "Sent privately") }
        return Words(name: name,
                     figure: what.amount.map { "\(v.sign)\($0) \(what.symbol)" },
                     clause: said,
                     qualifier: seam.line,
                     spoken: s,
                     stayed: v.sign.isEmpty,
                     act: v.act,
                     received: v.sign == "+",
                     nameIsAsset: place == nil && what.amount != nil)
    }

    // MARK: - A private move

    /// Starfish holds money privately too; its own rows say so by name.
    static let hiddenPlaces = privatePlaces.union(["Starfish"])
    /// The networks a private send's " on <network>" names (`PrivateMoney.rowNetworks`).
    static let sendNetworks: Set<String> = ["Aztec", "Ethereum", "Sepolia", "Base"]

    /// **A PRIVATE MOVE'S ROW READS AS EVERY OTHER.** The private places title
    /// their moves as sentences with no glyph to carry the verb ("Added 3.538
    /// DAI to Starfish", "0.05 USDC to Rehearsal Aztec on Aztec", "200 USDC
    /// for 0.0519 ETH in Privacy Pools"), and a month of them was a column of
    /// two-line sentences beside rows that read name, line, amount. Who or
    /// where is the name, what happened the line, the money on the right:
    /// out with its sign, grey and unsigned when it stayed yours. Money made
    /// private or public names both sides ("Public → Starfish"), as a
    /// deposit into a private place already does (`acted`). Asked only
    /// for a row under the private-activity prefix (`PrivateMoney.isActivity`),
    /// so the same words in another row's title keep their sentence. An
    /// amount said as "about" keeps its sentence too: the right never states
    /// an estimate as a figure. VoiceOver keeps the sentence (`spoken`).
    static func hidden(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        let s = seam.name
        func money(_ text: String) -> (amount: String, symbol: String)? {
            let l = leg(text)
            guard let amount = l.amount, !l.symbol.contains(" ") else { return nil }
            return (amount, l.symbol)
        }
        func kept(_ name: String, _ m: (amount: String, symbol: String), _ said: String) -> Words {
            Words(name: name, figure: "\(m.amount) \(m.symbol)", clause: said,
                  qualifier: seam.line, spoken: s, stayed: true)
        }
        // A swap inside a place: the pair is the name, as any swap's.
        let trade = s.hasPrefix("Swapped ") ? String(s.dropFirst("Swapped ".count)) : s
        if let f = trade.range(of: " for "), let i = trade.range(of: " in ", options: .backwards),
           f.upperBound <= i.lowerBound {
            let paid = trade[..<f.lowerBound], got = trade[f.upperBound..<i.lowerBound], place = trade[i.upperBound...]
            guard money(String(paid)) != nil, money(String(got)) != nil,
                  var words = swap("Swapped \(paid) → \(got) on \(place)") else { return nil }
            words.spoken = s
            words.qualifier = seam.line
            // The lead stays the private eye; the line says "Swapped".
            words.act = nil
            return words
        }
        if s.hasPrefix("Added ") || s.hasPrefix("Moved ") {
            let added = s.hasPrefix("Added ")
            let rest = String(s.dropFirst("Added ".count))
            guard let r = rest.range(of: added ? " to " : " into ", options: .backwards),
                  let m = money(String(rest[..<r.lowerBound])) else { return nil }
            let place = rest[r.upperBound...].trimmingCharacters(in: .whitespaces)
            guard !place.isEmpty else { return nil }
            if added, hiddenPlaces.contains(place) {
                return kept("\(publicSide) → \(place)", m, String(localized: "Made private"))
            }
            return kept(place, m, added ? String(localized: "Added") : String(localized: "Moved"))
        }
        if s.hasPrefix("Took ") {
            var rest = String(s.dropFirst("Took ".count))
            if let a = rest.range(of: " as ", options: .backwards) { rest = String(rest[..<a.lowerBound]) }
            guard let r = rest.range(of: " out of "), let m = money(String(rest[..<r.lowerBound])) else { return nil }
            var place = rest[r.upperBound...].trimmingCharacters(in: .whitespaces)
            if place.hasPrefix("the ") { place = String(place.dropFirst("the ".count)) }
            guard !place.isEmpty else { return nil }
            if hiddenPlaces.contains(place) {
                return kept("\(place) → \(publicSide)", m, String(localized: "Made public"))
            }
            return kept(place, m, String(localized: "Withdrew"))
        }
        // No verb: a private send, or money made private.
        guard let t = s.range(of: " to "), let m = money(String(s[..<t.lowerBound])) else { return nil }
        var who = s[t.upperBound...].trimmingCharacters(in: .whitespaces)
        var network: String?
        if let o = who.range(of: " on ", options: .backwards), sendNetworks.contains(String(who[o.upperBound...])) {
            network = String(who[o.upperBound...])
            who = String(who[..<o.lowerBound])
        }
        guard !who.isEmpty else { return nil }
        if hiddenPlaces.contains(who) {
            return kept("\(publicSide) → \(who)", m, String(localized: "Made private"))
        }
        let sent = String(localized: "Sent privately")
        return Words(name: who, figure: "−\(m.amount) \(m.symbol)",
                     clause: network.map { "\(sent) · \($0)" } ?? sent,
                     qualifier: seam.line, spoken: s)
    }

    /// The places that hold money privately: going in or out of one is a
    /// move between your own places, named as a pair.
    static let privatePlaces: Set<String> = ["Privacy Pools", "Railgun", "Aztec", "Tacit", "zk.money"]
    /// The other end of that pair.
    static var publicSide: String { String(localized: "Public") }

    /// "Approved <spender> to spend <amount | unlimited> <asset>[ through
    /// Permit2]" and "Approved <spender> to manage all <asset>"
    /// (`WalletApprovals.title`, `SolanaActivity`): who holds the key is the
    /// name, what it opens stands on the right, unsigned, because nothing
    /// has moved yet; the key is Permissions'.
    private static func granted(_ seam: (name: String, line: String?)) -> Words? {
        var rest = String(seam.name.dropFirst("Approved ".count))
        var via: String?
        if rest.hasSuffix(" through Permit2") {
            via = String(localized: "Through Permit2")
            rest = String(rest.dropLast(" through Permit2".count))
        }
        for (joint, all) in [(" to spend ", false), (" to manage all ", true)] {
            guard let r = rest.range(of: joint) else { continue }
            let spender = rest[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
            let opens = rest[r.upperBound...].trimmingCharacters(in: .whitespaces)
            guard !spender.isEmpty, !opens.isEmpty else { return nil }
            var figure = all ? String(localized: "All \(opens)") : opens
            if figure.hasPrefix("unlimited ") { figure = "Unlimited" + figure.dropFirst("unlimited".count) }
            return Words(name: spender, figure: figure, clause: via, qualifier: seam.line,
                         spoken: seam.name, stayed: true, act: .granted)
        }
        return nil
    }

    /// "Revoked <spender>'s <asset> approval[ through Permit2]" and "Revoked
    /// <spender>'s access to all <asset>": who lost the key is the name, what
    /// it no longer opens the line.
    private static func revoked(_ seam: (name: String, line: String?)) -> Words? {
        var rest = String(seam.name.dropFirst("Revoked ".count))
        var via: String?
        if rest.hasSuffix(" through Permit2") {
            via = String(localized: "Through Permit2")
            rest = String(rest.dropLast(" through Permit2".count))
        }
        guard let r = rest.range(of: "'s ") else { return nil }
        let spender = rest[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
        var what = String(rest[r.upperBound...])
        if what.hasPrefix("access to all ") {
            what = String(localized: "All \(what.dropFirst("access to all ".count))")
        } else if what.hasSuffix(" approval") {
            what = String(what.dropLast(" approval".count))
        } else { return nil }
        guard !spender.isEmpty, !what.isEmpty else { return nil }
        return Words(name: spender, clause: [what, via].compactMap { $0 }.joined(separator: " · "),
                     qualifier: seam.line, spoken: seam.name, act: .revoked)
    }

    // MARK: - Card spending

    /// **A CARD'S ROW SAYS ITS AMOUNT ONCE.** "Spent $12.40 with
    /// MetaMask Card" and "Settled $246.31 of card spending" carry the figure
    /// in the sentence, and the row drew the transfer's own beside it
    /// ("−12.40 USDC"), which cut the name to make room. The card is the
    /// name and the sentence's figure stands on the right, as a shop's row
    /// reads. A send, a receive and a swap keep their sentence.
    static func spent(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        // A card's name is drawn as written ("ether.fi Cash"); what a
        // settlement settled is a common noun and takes a capital.
        for (verb, joint, noun) in [("Spent ", " with ", false), ("Settled ", " of ", true)] {
            guard seam.name.hasPrefix(verb),
                  let at = seam.name.range(of: joint) else { continue }
            let start = seam.name.index(seam.name.startIndex, offsetBy: verb.count)
            guard start < at.lowerBound else { return nil }
            let figure = seam.name[start..<at.lowerBound].trimmingCharacters(in: .whitespaces)
            let who = seam.name[at.upperBound...].trimmingCharacters(in: .whitespaces)
            // A figure is money: a currency sign or a digit leads it, and a
            // digit is in it.
            guard let first = figure.first, first.isNumber || first.isCurrencySymbol,
                  figure.contains(where: \.isNumber), !figure.contains(" "),
                  let initial = who.first else { return nil }
            // Money that left you is signed, as every spend is.
            // The title is stored in English (2026-12-09) and said here in
            // your language: the noun, the qualifier and the spoken sentence.
            let settled = noun && who.lowercased() == "card spending"
            return Words(name: settled ? String(localized: "Card spending")
                             : noun ? initial.uppercased() + who.dropFirst() : who,
                         figure: figure.hasPrefix("−") || figure.hasPrefix("-") ? figure : "−" + figure,
                         qualifier: seam.line == "on credit" ? String(localized: "on credit") : seam.line,
                         spoken: settled ? String(localized: "Settled \(figure) of card spending")
                             : noun ? seam.name : String(localized: "Spent \(figure) with \(who)"),
                         spent: true)
        }
        return nil
    }

    // MARK: - Moves between your own accounts

    /// "Moved <amount> <SYMBOL> · <from> → <to>" (`WalletIngest`'s own-move
    /// arm; `MovedStage` parses the same). The sentence ran off the row
    /// ("Moved 0.0002 ETH · accountless.eth →…", user 2026-10-26: "I don't
    /// like it when it's an activity item that runs off the screen"), so the
    /// accounts are the name and the amount stands on the right.
    static func moved(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        let prefix = "Moved "
        guard seam.name.hasPrefix(prefix),
              let dot = seam.name.range(of: " · "),
              let arrow = seam.name.range(of: " → ", range: dot.upperBound..<seam.name.endIndex) else { return nil }
        let start = seam.name.index(seam.name.startIndex, offsetBy: prefix.count)
        let what = leg(String(seam.name[start..<dot.lowerBound]))
        let from = seam.name[dot.upperBound..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
        let to = seam.name[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
        guard !what.symbol.isEmpty, !from.isEmpty, !to.isEmpty else { return nil }
        // No amount: the symbol alone goes on the line, so the asset is said.
        return Words(name: "\(from) → \(to)",
                     figure: what.amount.map { "\($0) \(what.symbol)" },
                     clause: what.amount == nil ? "\(String(localized: "Moved")) · \(what.symbol)"
                         : String(localized: "Moved"),
                     qualifier: seam.line,
                     stayed: true)
    }

    // MARK: - Swaps

    /// "Swapped <out> → <in>[ on <venue>]". A leg is "<amount> <SYMBOL>" or
    /// a bare symbol; the venue is the last " on " after the arrow, so a
    /// symbol holding the word keeps it.
    static func swap(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        let prefix = "Swapped "
        guard seam.name.hasPrefix(prefix),
              let arrow = seam.name.range(of: " → ") else { return nil }
        let start = seam.name.index(seam.name.startIndex, offsetBy: prefix.count)
        let out = leg(String(seam.name[start..<arrow.lowerBound]))
        var rest = String(seam.name[arrow.upperBound...])
        var venue: String?
        if let on = rest.range(of: " on ", options: .backwards) {
            venue = String(rest[on.upperBound...]).trimmingCharacters(in: .whitespaces)
            rest = String(rest[..<on.lowerBound])
        }
        let inn = leg(rest)
        guard !out.symbol.isEmpty, !inn.symbol.isEmpty else { return nil }
        // **THE SWAP GLYPH SAYS "SWAPPED" (user, 2026-10-26).** The
        // row's name is the trade as it reads, "0.5 ETH for 1,240 USDC", the
        // arrow said as "for"; the venue goes to the line ("On Uniswap").
        // Display only: the stored title keeps "Swapped …", which search,
        // `CounterpartyRetitle`, `BalancePrivacy` and the demo read, and
        // VoiceOver keeps the verb (`spoken`).
        // **ACTIVITY KEEPS THE SENTENCE MOVE WROTE (amending
        // "the swap glyph says Swapped"):** a swap's row reads as a
        // send's and a receive's do, verb first, in the past tense.
        // **THE PAIR IS THE NAME, THE AMOUNTS THE LINE (amending
        // the whole sentence):** "Swapped 1,240 USDC for 0.4962 E…" ran
        // off the row. The name keeps the verb and says what for what
        // ("Swapped USDC for ETH"); the amounts and the venue are the line.
        // **THE GLYPH SAYS "SWAPPED" AGAIN (amending the pair-as-name ruling's item
        // 8):** the pair is the name ("ETH → TAC"), the lead's two-way arrow
        // the verb; `FollowedSince`, a line with no glyph, keeps the word.
        let name = "\(out.symbol) → \(inn.symbol)"
        let said = "Swapped \(Self.amounted(out)) for \(Self.amounted(inn))"
        let on = venue.flatMap { $0.isEmpty ? nil : $0 }
        // **THE LINE IS THE VERB, THE RIGHT WHAT CAME IN:** the
        // line says "Swapped on Uniswap · 0.5 ETH", what went; the right
        // stands what came in, unsigned grey, because it stayed yours.
        let verb = on.map { String(localized: "Swapped on \($0)") } ?? String(localized: "Swapped")
        let clause = out.amount == nil ? verb : "\(verb) · \(Self.amounted(out))"
        return Words(name: name,
                     figure: inn.amount.map { "\($0) \(inn.symbol)" },
                     clause: clause,
                     qualifier: seam.line,
                     spoken: said + (on.map { " on \($0)" } ?? ""),
                     stayed: true,
                     act: .exchanged)
    }

    /// A swap title's two sides and its venue, for the steady row (2026-12-10):
    /// what went, what came, and where. nil for any other title.
    static func swapLegs(_ title: String) -> (out: (amount: String?, symbol: String),
                                              inn: (amount: String?, symbol: String), venue: String?)? {
        let seam = TitleSeam.split(title)
        let prefix = "Swapped "
        guard seam.name.hasPrefix(prefix), let arrow = seam.name.range(of: " → ") else { return nil }
        let start = seam.name.index(seam.name.startIndex, offsetBy: prefix.count)
        let out = leg(String(seam.name[start..<arrow.lowerBound]))
        var rest = String(seam.name[arrow.upperBound...])
        var venue: String?
        if let on = rest.range(of: " on ", options: .backwards) {
            venue = String(rest[on.upperBound...]).trimmingCharacters(in: .whitespaces)
            rest = String(rest[..<on.lowerBound])
        }
        let inn = leg(rest)
        guard !out.symbol.isEmpty, !inn.symbol.isEmpty else { return nil }
        return (out, inn, venue.flatMap { $0.isEmpty ? nil : $0 })
    }

    // MARK: - Wise

    /// "<Stage> · <amounts>[ · <reference>]" (`WiseBridge.rowTitle`). The
    /// reference ran the name off the row ("Sending · £120 → €141 ·
    /// Invoice…"), so the name is the stage and the amounts, the reference
    /// the line. "Needs attention · " keeps its seam so the
    /// Needs-you trim (`NeedsYouWords`) still finds it.
    static func wise(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        for stage in ["Sent", "Sending", "Returned", "Needs attention"] {
            let lead = stage + " · "
            guard seam.name.hasPrefix(lead) else { continue }
            let rest = String(seam.name.dropFirst(lead.count))
            guard rest.contains(" → ") || rest.first?.isCurrencySymbol == true || rest.first?.isNumber == true
            else { return nil }
            let parts = rest.components(separatedBy: " · ")
            guard let amounts = parts.first, !amounts.isEmpty else { return nil }
            let reference = parts.dropFirst().joined(separator: " · ")
            // "Needs attention · " keeps its seam: the Needs-you trim reads it.
            if stage == "Needs attention" {
                return Words(name: lead + amounts, clause: reference.isEmpty ? nil : reference,
                             qualifier: seam.line, spoken: seam.name)
            }
            // **THE REFERENCE NAMES IT, THE STAGE IS THE LINE:**
            // "Rent" over "Sent · £820 → €961", the pounds that left on the
            // right; a transfer with no reference is Wise's.
            let said = stage == "Returned" ? String(localized: "Came back") : stage
            let first = amounts.components(separatedBy: " → ").first?
                .trimmingCharacters(in: .whitespaces)
            let back = stage == "Returned"
            let figure = first.flatMap { $0.contains(where: \.isNumber) ? (back ? "+" : "−") + $0 : nil }
            // **THE AMOUNT ONCE (2026-12-07):** the figure says what left, so
            // the line says only what it became: "Sending · €141 arrives",
            // "Sent · €141 arrived"; a one-currency send, the stage alone.
            let became = amounts.components(separatedBy: " → ").dropFirst().first?
                .trimmingCharacters(in: .whitespaces)
            let line: String
            switch (figure, became) {
            case (nil, _): line = "\(said) · \(amounts)"
            case (_, nil): line = said
            case (_, let to?) where stage == "Sending": line = String(localized: "Sending · \(to) arrives")
            case (_, let to?) where stage == "Sent": line = String(localized: "Sent · \(to) arrived")
            case (_, let to?): line = "\(said) · \(to)"
            }
            return Words(name: reference.isEmpty ? "Wise" : reference,
                         figure: figure,
                         clause: line,
                         qualifier: seam.line, spoken: seam.name,
                         received: back,
                         waits: stage == "Sending")
        }
        return nil
    }

    // MARK: - Buying, refills, names

    /// "Bought <what>[ with <method>] on <venue>" (`PeerBridge.title`) and
    /// "Bought <SYMBOL>": a buy is a swap from money, so it reads as one —
    /// "Venmo → USDC" over "Bought on Peer · 25 USDC".
    static func bought(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        guard seam.name.hasPrefix("Bought ") else { return nil }
        var rest = String(seam.name.dropFirst("Bought ".count))
        var venue: String?
        if let on = rest.range(of: " on ", options: .backwards) {
            venue = String(rest[on.upperBound...]).trimmingCharacters(in: .whitespaces)
            rest = String(rest[..<on.lowerBound])
        }
        var method: String?
        if let with = rest.range(of: " with ") {
            method = String(rest[with.upperBound...]).trimmingCharacters(in: .whitespaces)
            rest = String(rest[..<with.lowerBound])
        }
        let what = leg(rest)
        guard !what.symbol.isEmpty, what.symbol != "crypto" else { return nil }
        let from = method.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Cash")
        let verb = venue.map { String(localized: "Bought on \($0)") } ?? String(localized: "Bought")
        return Words(name: "\(from) → \(what.symbol)",
                     figure: what.amount.map { "\($0) \(what.symbol)" },
                     clause: verb,
                     qualifier: seam.line, spoken: seam.name,
                     stayed: true, act: .exchanged)
    }

    /// "Balance refill · €100 in bitcoin" (`BitrefillBridge.depositThing`):
    /// Bitrefill is the other side, the refill the line, the money out.
    static func refill(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        let lead = "Balance refill"
        guard seam.name.hasPrefix(lead) else { return nil }
        var rest = String(seam.name.dropFirst(lead.count))
        guard rest.isEmpty || rest.hasPrefix(" · ") || rest.hasPrefix(" in ") else { return nil }
        if rest.hasPrefix(" · ") { rest = String(rest.dropFirst(3)) }
        var rail: String?
        if let r = rest.range(of: " in ", options: .backwards) {
            rail = String(rest[r.upperBound...])
            rest = String(rest[..<r.lowerBound])
        } else if rest.hasPrefix("in ") {
            rail = String(rest.dropFirst(3)); rest = ""
        }
        let figure = rest.trimmingCharacters(in: .whitespaces)
        return Words(name: "Bitrefill",
                     figure: figure.contains(where: \.isNumber) ? "−" + figure : nil,
                     clause: [String(localized: "Balance refill"), rail.map { String(localized: "in \($0)") }]
                         .compactMap { $0 }.joined(separator: " · "),
                     spoken: seam.name, stayed: false, spent: true)
    }

    /// "<name> was registered — it expires <when>" (`ENSBridge`): the name,
    /// then what happened.
    static func registered(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        let tail = " was registered"
        guard seam.name.hasSuffix(tail) else { return nil }
        let name = String(seam.name.dropLast(tail.count)).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !name.contains(" ") else { return nil }
        var said = String(localized: "Registered")
        if let line = seam.line, line.hasPrefix("it expires ") {
            said += " · " + String(localized: "until \(line.dropFirst("it expires ".count))")
        }
        return Words(name: name, clause: said, spoken: title)
    }

    /// "0.5 ETH", or the bare symbol when the title carries no amount.
    private static func amounted(_ l: (amount: String?, symbol: String)) -> String {
        l.amount.map { "\($0) \(l.symbol)" } ?? l.symbol
    }

    /// "0.0136 ETH" → (0.0136, ETH); "ETH" → (nil, ETH). An amount starts
    /// with a digit; everything after the first space is the symbol.
    private static func leg(_ text: String) -> (amount: String?, symbol: String) {
        let text = text.trimmingCharacters(in: .whitespaces)
        guard let first = text.first, first.isNumber,
              let space = text.firstIndex(of: " ") else { return (nil, text) }
        let symbol = String(text[text.index(after: space)...]).trimmingCharacters(in: .whitespaces)
        guard !symbol.isEmpty else { return (nil, text) }
        return (String(text[..<space]), symbol)
    }

    // MARK: - Safe

    /// "N of M signatures collected on <act>[ — <clause>]" and "Fully signed
    /// — <act> is ready to execute | is behind N earlier transaction(s)".
    static func safe(_ title: String) -> Words? {
        let seam = TitleSeam.split(title)
        if let r = seam.name.range(of: " signatures collected on ") {
            let head = seam.name[..<r.lowerBound].split(separator: " ")
            guard head.count == 3, head[1] == "of",
                  let have = Int(head[0]), let need = Int(head[2]) else { return nil }
            let act = String(seam.name[r.upperBound...])
            guard !act.isEmpty else { return nil }
            return Words(name: actName(act),
                         clause: String(localized: "\(have) of \(need) signed"),
                         qualifier: seam.line)
        }
        guard seam.name == "Fully signed", let line = seam.line else { return nil }
        let tails = [" is ready to execute": String(localized: "ready to execute"),
                     " is behind ": String(localized: "behind ")]
        for (tail, word) in tails {
            guard let t = line.range(of: tail) else { continue }
            let act = String(line[..<t.lowerBound])
            guard !act.isEmpty else { return nil }
            let rest = String(line[t.upperBound...])
            return Words(name: actName(act),
                         clause: "\(seam.name) · \(word)\(rest)")
        }
        return nil
    }

    /// The act as a name: the article goes, the first letter stands up.
    /// "a transfer of 1,500 USDC to payroll.eth" → "Transfer of 1,500 USDC to
    /// payroll.eth"; "deposit ETH" → "Deposit ETH".
    static func actName(_ act: String) -> String {
        var act = act.trimmingCharacters(in: .whitespaces)
        for article in ["an ", "a "] where act.lowercased().hasPrefix(article) && act.count > article.count {
            act = String(act.dropFirst(article.count))
            break
        }
        guard let first = act.first else { return act }
        return first.uppercased() + act.dropFirst()
    }

    // MARK: - ABI methods

    /// An ABI method's camelCase as words, a run of capitals kept whole:
    /// "multiSend" → "multi send", "depositETH" → "deposit ETH",
    /// "swapExactETHForTokens" → "swap exact ETH for tokens". Splitting on
    /// every capital read "deposit e t h". Cosmetic only: never changes WHICH
    /// method is named.
    static func method(_ method: String) -> String {
        let chars = Array(method)
        var out = ""
        for (i, ch) in chars.enumerated() {
            guard ch.isUppercase else { out.append(ch); continue }
            let prevLower = i > 0 && chars[i - 1].isLowercase
            let prevUpper = i > 0 && chars[i - 1].isUppercase
            let nextLower = i + 1 < chars.count && chars[i + 1].isLowercase
            let nextUpper = i + 1 < chars.count && chars[i + 1].isUppercase
            if prevLower || (prevUpper && nextLower) { out += " " }
            let acronym = (prevUpper || nextUpper) && !nextLower
            out += acronym ? String(ch) : ch.lowercased()
        }
        return out
    }
}
