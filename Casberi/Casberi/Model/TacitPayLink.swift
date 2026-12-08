import Foundation

/// **A REQUEST FOR TAC, AS TACIT'S OWN PAGE WRITES IT.** Receive's Tacit place
/// shares one; Send's To reads one pasted. The shape is Tacit's Request card's
/// (`dapp/front/tac.js` `tcardLinkUrl`, routed by `dapp/front-route.js`):
/// `https://tacit.finance/to/<tacit1… or name>[/<TAC>][?for=<note>]`, so a
/// payer without Casberi opens it on Tacit's site and pays on the Tacit chain.
/// The older Send-card link (`/#card=send:ctac&to=…&amt=…`) and the page it
/// routes to (`/tac/#to=…&amt=…&for=…`) read the same.
///
/// Foundation only: no store, no network. A link names an address and an
/// amount; it moves nothing until you confirm the send.
enum TacitPayLink {
    struct Request: Equatable {
        /// A Tacit address (`tacit1…`, `tc1…`) or a name (`ana.wei`).
        let to: String
        /// TAC as Tacit writes it: up to 12 digits, up to 8 decimals.
        let tac: String?
        /// What it is for, at most 80 characters.
        let note: String?
    }

    static let host = "tacit.finance"
    static let noteLimit = 80

    /// Tacit's own amount rule: `^\d{1,12}(\.\d{1,8})?$`, and above zero.
    static func amountText(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespaces)
        let parts = t.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count),
              (1...12).contains(parts[0].count), parts[0].allSatisfy(\.isASCIIDigit) else { return nil }
        if parts.count == 2 { guard (1...8).contains(parts[1].count), parts[1].allSatisfy(\.isASCIIDigit) else { return nil } }
        guard let value = Decimal(string: t), value > 0 else { return nil }
        return t
    }

    /// The note as Tacit keeps it: no control characters, trimmed, 80 at most.
    static func noteText(_ text: String) -> String? {
        let kept = String(String.UnicodeScalarView(text.unicodeScalars.filter { !($0.value < 0x20 || $0.value == 0x7f) }))
            .trimmingCharacters(in: .whitespaces)
        let cut = String(kept.prefix(noteLimit))
        return cut.isEmpty ? nil : cut
    }

    static func isRecipient(_ text: String) -> Bool {
        let t = text.lowercased()
        if TacitPayLink.isTacitAddress(t) { return true }
        // A name Tacit's page resolves to a Tacit address (`.wei`, `.eth`).
        return t.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)*\.(wei|eth|gwei)$"#, options: .regularExpression) != nil
    }

    /// The link for `to`, with an amount and a note when given.
    static func link(to: String, tac: String? = nil, note: String? = nil) -> URL? {
        let who = to.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isRecipient(who),
              let path = who.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        var text = "https://\(host)/to/\(path)"
        if let tac, let amount = amountText(tac) { text += "/\(amount)" }
        if let note, let kept = noteText(note),
           let q = kept.addingPercentEncoding(withAllowedCharacters: .alphanumerics) { text += "?for=\(q)" }
        return URL(string: text)
    }

    /// A pasted link read back; nil for anything that is not a Tacit request.
    static func request(from text: String) -> Request? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: t), let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              url.scheme?.lowercased() == "https",
              let h = url.host?.lowercased(), h == host || h == "www." + host else { return nil }
        let query = Dictionary((comps.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        // `/to/<who>[/<amt>]`, Tacit's Request card.
        let segments = url.path.split(separator: "/").map(String.init)
        if segments.first?.lowercased() == "to", (2...3).contains(segments.count) {
            let who = (segments[1].removingPercentEncoding ?? segments[1]).lowercased()
            guard isRecipient(who) else { return nil }
            return Request(to: who, tac: segments.count == 3 ? amountText(segments[2]) : amountText(query["amt"] ?? ""),
                           note: query["for"].flatMap(noteText))
        }
        // `/#card=send:ctac&to=…` and `/tac/#to=…`: the fragment is the query.
        guard let fragment = comps.percentEncodedFragment,
              let inner = URLComponents(string: "x:?" + fragment) else { return nil }
        let f = Dictionary((inner.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        let page = segments.first?.lowercased()
        guard f["card"]?.lowercased() == "send:ctac" || (page == "tac" && f["card"] == nil),
              let who = f["to"]?.lowercased(), isRecipient(who) else { return nil }
        return Request(to: who, tac: amountText(f["amt"] ?? ""), note: f["for"].flatMap(noteText))
    }

    /// Whether `text` reads as a Tacit address (`TacitOut.isTacitAddress` asks here).
    static func isTacitAddress(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t.hasPrefix("tc1") { return t.count > 100 && t.dropFirst(3).allSatisfy(\.isHexDigit) }
        if t.hasPrefix("tacit1") { return t.count > 60 && t.dropFirst(6).allSatisfy { "023456789acdefghjklmnpqrstuvwxyz".contains($0) } }
        return false
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
