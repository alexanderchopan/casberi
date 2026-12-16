import Foundation

/// **STEADY ROWS (owner, 2026-12-10, drawn over the real phone).** On
/// Transactions a day of crypto read as five row shapes in a row: "NFT /
/// Minted" three times, "Aztec / Received privately" twice, a bare "…3c86"
/// with no line and no amount, small grey swap lines, a send to the same
/// name three times. No rhythm formed. Every money row now has one shape
/// (mark, name, what happened, dollars over the token amount), and this
/// file decides the three things that make a day read as a ledger:
///
/// - **A swap is one row.** A leg of the swap's own transaction that carries
///   no money of its own (a transfer with no amount, the router's call)
///   leaves the list: the swap row says it. An approval given for the swap
///   (on its transaction, or just before it to the same venue) becomes the
///   swap's "Swapped on <venue>" line instead of a row of its own. An
///   approval with no swap stands. A leg with dollars of its own is never
///   absorbed: the day's net counts it, so the list shows it.
/// - **Repeats fold.** Rows of one day with the same act, the same other
///   side and the same token become one row ("accountless.eth / 3 sends",
///   the sum on the right) that opens in place. A swap never folds.
/// - **Nothing changes the day's figure.** The day's net is read over every
///   row the day holds, before any of this (`WalletActivityMoney`): folding
///   and absorbing only decide what is drawn, never what is counted.
///
/// Pure and Foundation-only: the screen hands it each row's facts in the
/// order drawn (newest first). `wallet-row-fold-selftest.sh` compiles it whole.
enum WalletRowFold {

    /// What a row did, as its second line says it.
    enum Act: String, CaseIterable {
        case sent, received, sentPrivately, receivedPrivately, swapped, approved, minted, moved
        /// A row the steady shape draws but nothing folds (a deposit, a
        /// registration, a card spend).
        case other
    }

    struct Facts: Equatable {
        /// The row's id (its FeedRow id).
        var id: String
        /// The day it is drawn under.
        var day: String
        var act: Act
        /// The other side, for folding: a lowercased address, an app or a
        /// place's name, a swap's pair. nil never folds.
        var key: String?
        /// Unsigned dollars; nil has no price.
        var usd: Double? = nil
        /// The token quantity as drawn ("0.0013"); nil when the row names none.
        var amount: String? = nil
        var symbol: String? = nil
        /// The transaction, lowercased; nil when the row has none.
        var tx: String? = nil
        /// Which of your wallets it moved in, lowercased.
        var wallet: String? = nil
        /// A swap's venue as its title says it, an approval's spender name.
        var venue: String? = nil
        /// A swap's router, an approval's spender, lowercased.
        var party: String? = nil
        var at: Date
        /// Never folds, never absorbed: a marked row (its warning is the
        /// point), a row still moving, a move between your own accounts.
        var stands = false
    }

    struct Fold: Equatable {
        /// Unique on the page, and the key its open state is kept under.
        let key: String
        let day: String
        let act: Act
        /// Its members, in the order drawn; the first is the head's lead.
        let ids: [String]
        /// The summed dollars; nil when the members have no price.
        let usd: Double?
        /// The summed quantity; nil when the members name none or differ.
        let amount: String?
        let symbol: String?
    }

    struct Plan: Equatable {
        /// A row that leaves the list, and the swap row that says it.
        var absorbed: [String: String] = [:]
        /// A swap's venue learned from the approval it absorbed.
        var venues: [String: String] = [:]
        var folds: [Fold] = []
        /// Each member's fold key.
        var member: [String: String] = [:]

        /// The fold a row heads (its first member), if any.
        func fold(headedBy id: String) -> Fold? {
            guard let key = member[id], let fold = folds.first(where: { $0.key == key }),
                  fold.ids.first == id else { return nil }
            return fold
        }
    }

    /// How long before a swap an approval to the same venue still reads as
    /// the swap's own: a wallet asks for the approval, then the swap.
    static let approvalLead: TimeInterval = 15 * 60

    /// The fold key's prefix, so it can share the dust fold's open set
    /// (which holds day labels) without ever meeting one.
    static let keyPrefix = "fold|"

    static func plan(_ rows: [Facts]) -> Plan {
        var plan = Plan()
        let swaps = rows.filter { $0.act == .swapped && !$0.stands }
        // 1. A swap's legs: on its transaction, in its wallet, carrying no
        //    money of their own.
        for row in rows where (row.act == .sent || row.act == .received) && !row.stands {
            guard let tx = row.tx, row.usd == nil, isNothing(row.amount),
                  let swap = swaps.first(where: { $0.tx == tx && sameWallet($0, row) }) else { continue }
            plan.absorbed[row.id] = swap.id
        }
        // 2. An approval given for a swap: on its transaction, or the next
        //    swap in the same wallet within `approvalLead` to the same venue.
        for row in rows where row.act == .approved && !row.stands {
            let onTx = row.tx.flatMap { tx in swaps.first { $0.tx == tx && sameWallet($0, row) } }
            let next = onTx ?? swaps
                .filter { swap in
                    sameWallet(swap, row) && swap.at >= row.at
                        && swap.at.timeIntervalSince(row.at) <= approvalLead
                        && (sameName(swap.venue, row.venue) || (swap.party != nil && swap.party == row.party))
                }
                .min { $0.at < $1.at }
            guard let swap = next else { continue }
            plan.absorbed[row.id] = swap.id
            if (swap.venue ?? "").isEmpty, let venue = row.venue, !venue.isEmpty, plan.venues[swap.id] == nil {
                plan.venues[swap.id] = venue
            }
        }
        // 3. Repeats fold: one day, one act, one other side, one token, and
        //    priced alike (a sum of some prices is no price). Never a swap:
        //    two swaps are two trades at two prices, and "2 times" over their
        //    sum is neither (owner, 2026-12-15).
        var order: [String] = []
        var groups: [String: [Facts]] = [:]
        for row in rows where plan.absorbed[row.id] == nil && !row.stands && row.act != .other && row.act != .swapped {
            guard let who = row.key?.lowercased(), !who.isEmpty else { continue }
            let key = [row.day, row.act.rawValue, who, (row.symbol ?? "").uppercased(),
                       row.usd == nil ? "unpriced" : "priced"]
                .joined(separator: "|")
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(row)
        }
        for key in order {
            guard let members = groups[key], members.count > 1, let first = members.first else { continue }
            let priced = members.compactMap(\.usd)
            let fold = Fold(key: keyPrefix + key, day: first.day, act: first.act,
                            ids: members.map(\.id),
                            usd: priced.count == members.count ? priced.reduce(0, +) : nil,
                            amount: sum(members.map(\.amount)),
                            symbol: first.symbol)
            plan.folds.append(fold)
            for id in fold.ids { plan.member[id] = fold.key }
        }
        return plan
    }

    /// The rows to draw, in order: an absorbed row leaves; a fold draws its
    /// head at its first member's place, then its members only when open.
    enum Drawn: Equatable {
        case row(String)
        case head(Fold)
        case child(String, of: String)
    }

    static func drawn(_ ids: [String], plan: Plan, open: Set<String>) -> [Drawn] {
        var out: [Drawn] = []
        for id in ids where plan.absorbed[id] == nil {
            guard plan.member[id] != nil else { out.append(.row(id)); continue }
            // A member after the first is drawn under its head, never alone.
            guard let fold = plan.fold(headedBy: id) else { continue }
            out.append(.head(fold))
            if open.contains(fold.key) {
                out += fold.ids.map { .child($0, of: fold.key) }
            }
        }
        return out
    }

    /// A quantity as a row says it: a dollar token to the cent ("0.1000" is
    /// "0.10"), any other without the zeros that say nothing ("1.5000" is
    /// "1.5"). No digit that counts is ever rounded off: a dollar token with
    /// more than cents in it ("0.0042") keeps them.
    static func tidy(_ amount: String, dollar: Bool) -> String {
        guard let dot = amount.firstIndex(of: ".") else { return amount }
        let whole = amount[..<dot]
        var places = amount[amount.index(after: dot)...]
        guard places.allSatisfy(\.isNumber) else { return amount }
        while places.last == "0" { places.removeLast() }
        if places.isEmpty { return String(whole) }
        if dollar, places.count == 1 { places += "0" }
        return "\(whole).\(places)"
    }

    /// A quantity that reads as nothing: none, or only zeros ("0.0000").
    static func isNothing(_ amount: String?) -> Bool {
        guard let amount else { return true }
        return !amount.contains(where: { ("1"..."9").contains($0) })
    }

    /// A quantity that names a number and it is zero ("0", "0.0000").
    static func isZero(_ amount: String?) -> Bool {
        guard let amount, amount.contains(where: \.isNumber) else { return false }
        return isNothing(amount)
    }

    /// The members' quantities summed, to the most places any of them
    /// shows: "0.000498" twice is "0.000996". nil when any is missing.
    static func sum(_ amounts: [String?]) -> String? {
        var total = Decimal(0)
        var places = 0
        for amount in amounts {
            guard let raw = amount?.replacingOccurrences(of: ",", with: ""),
                  let value = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
            total += value
            if let dot = raw.firstIndex(of: ".") { places = max(places, raw.distance(from: dot, to: raw.endIndex) - 1) }
        }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = total >= 1000
        formatter.groupingSeparator = ","
        formatter.minimumFractionDigits = places
        formatter.maximumFractionDigits = places
        return formatter.string(from: total as NSDecimalNumber)
    }

    private static func sameWallet(_ a: Facts, _ b: Facts) -> Bool {
        guard let x = a.wallet, let y = b.wallet else { return true }
        return x == y
    }

    private static func sameName(_ a: String?, _ b: String?) -> Bool {
        guard let a = a?.trimmingCharacters(in: .whitespaces).lowercased(), !a.isEmpty,
              let b = b?.trimmingCharacters(in: .whitespaces).lowercased(), !b.isEmpty else { return false }
        return a == b || a.hasPrefix(b + " ") || b.hasPrefix(a + " ")
    }
}
