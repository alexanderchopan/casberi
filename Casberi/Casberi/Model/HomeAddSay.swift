import Foundation

/// **JUST SAY IT (owner, 2026-12-22: "and also the just say it").** The +
/// thread's field stands from the start: what you type is read here, pure,
/// and comes back as the replies you could give. A reply only opens its
/// question with your words in it; nothing typed is ever kept by itself.
enum HomeAddSay {
    enum Reply: Equatable {
        /// An address or a name that resolves to one.
        case follow(String), contact(String)
        /// An app the catalogue links, by its name.
        case link(String)
        /// A plan to track: a known service, or any name.
        case subscription(String)
        case watch(String)
        case goal(Double)
        case note(String)
        /// One of the menu's own faces, by its id: you typed its word.
        case face(String)
    }

    /// The most replies offered: past it a list is a menu again.
    static let cap = 5

    static func isAddress(_ text: String) -> Bool {
        guard text.count == 42, text.hasPrefix("0x") else { return false }
        return text.dropFirst(2).allSatisfy(\.isHexDigit)
    }

    /// "vitalik.eth", "name.base.eth": one word, a dot, letters after it.
    static func isName(_ text: String) -> Bool {
        guard !text.contains(where: \.isWhitespace), let dot = text.lastIndex(of: "."), dot != text.startIndex else { return false }
        let tail = text[text.index(after: dot)...]
        return tail.count >= 2 && tail.allSatisfy(\.isLetter)
    }

    /// "$500", "1,250.50": a sum and nothing else.
    static func money(_ text: String) -> Double? {
        let bare = text.replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
        guard !bare.isEmpty, bare.allSatisfy({ $0.isNumber || $0 == "." }),
              let sum = Double(bare), sum > 0, sum.isFinite, sum < 1_000_000_000 else { return nil }
        return sum
    }

    /// A ticker's shape: letters and digits, one word, short.
    static func isTicker(_ text: String) -> Bool {
        (2...10).contains(text.count) && text.allSatisfy { $0.isLetter || $0.isNumber } && text.contains(where: \.isLetter)
    }

    private static func matches(_ names: [String], _ q: String) -> [String] {
        let q = q.lowercased()
        return names.filter { name in
            let name = name.lowercased()
            return name.hasPrefix(q) || name.split(separator: " ").contains { $0.hasPrefix(q) }
        }
    }

    /// What `typed` could mean, most exact first. `offers` says which
    /// questions the menu holds today (no goal without an account).
    /// `faces` are the menu's own words ("Account", "Goal") with their ids.
    /// **THE MENU'S WORD MEANS THE MENU'S FACE (owner, 2026-12-22: "i typed
    /// 'account' and it looked for a token named account to follow").** A
    /// word that starts one of them leads with that face, and is neither a
    /// ticker nor a plan's name.
    static func replies(to typed: String, apps: [String], plans: [String], held: [String],
                        faces: [(id: String, label: String)] = [],
                        offers: (Reply) -> Bool = { _ in true }) -> [Reply] {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        var out: [Reply] = []
        if isAddress(text) || isName(text) {
            out += [.follow(text), .contact(text)]
        } else if let sum = money(text) {
            out.append(.goal(sum))
        } else if text.count >= 2 {
            let said = text.lowercased()
            let menu = said.count >= 3 ? faces.filter { $0.label.lowercased().hasPrefix(said) } : []
            out += menu.map { .face($0.id) }
            let ticker = text.uppercased()
            if held.contains(ticker) { out.append(.watch(ticker)) }
            let known = matches(plans, text).prefix(2)
            out += known.map { .subscription($0) }
            out += matches(apps, text).filter { app in !known.contains { $0.caseInsensitiveCompare(app) == .orderedSame } }
                .prefix(2).map { .link($0) }
            // A word that names a plan or an app whole is not a ticker.
            let named = (known + apps).contains { $0.caseInsensitiveCompare(text) == .orderedSame }
            if isTicker(text), !held.contains(ticker), !named, menu.isEmpty { out.append(.watch(ticker)) }
            // Any other name, while it reads as a name and not a sentence.
            if known.isEmpty, menu.isEmpty, text.count <= 40, text.split(separator: " ").count <= 3 { out.append(.subscription(text)) }
        }
        out = Array(out.filter(offers).prefix(cap - 1))
        if offers(.note(text)) { out.append(.note(text)) }
        return out
    }
}
