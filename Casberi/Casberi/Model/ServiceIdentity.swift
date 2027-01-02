import Foundation

/// **ONE RULE FOR "THESE ARE THE SAME SERVICE", BY NAME AND BY DOMAIN.** A
/// card's descriptor says "Netflix.com" where the mark is Netflix's, and an
/// app is known by its own site, never by a provider it reads through. Whole
/// and exact, never `contains`: "Apple Store" is not Apple Music.
///
/// Foundation-only and pure, so `scripts/service-identity-selftest.sh`
/// compiles it whole.
enum ServiceIdentity {

    // MARK: - Names

    /// The forms a merchant's or an app's name is matched under: lowercased
    /// and trimmed, then again without a web suffix when it ends in one
    /// (a dot and letters only: "netflix.com" → "netflix"; "v1.2" stays).
    static func names(_ raw: String) -> [String] {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var out = [name]
        if let dot = name.lastIndex(of: "."),
           name[name.index(after: dot)...].allSatisfy(\.isLetter) {
            out.append(String(name[..<dot]))
        }
        return out
    }

    /// A name with everything but letters and digits dropped, for the one
    /// comparison where spacing cannot match: a domain's label against an
    /// app's name ("huggingface" for "Hugging Face").
    static func compact(_ raw: String) -> String {
        raw.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    // MARK: - Domains

    /// Suffixes registered one level down, so `shop.co.uk` is three labels.
    /// Not the public suffix list: a suffix missing here reduces to its last
    /// two labels, and `genericSecondLevels` then refuses the result.
    static let twoLevelSuffixes: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "com.au", "net.au", "org.au",
        "co.nz", "co.jp", "ne.jp", "or.jp", "com.br", "com.mx", "com.ar", "co.in",
        "co.kr", "com.sg", "com.hk", "co.za", "com.tr", "com.cn", "com.tw", "co.il",
    ]

    /// Labels that are a registry's second level wherever they lead a
    /// two-label domain ("co.il", "com.ph"): such a pair is a suffix, not a
    /// domain anybody owns, so it reduces to nothing.
    static let genericSecondLevels: Set<String> = ["co", "com", "net", "org", "ac", "gov", "edu", "ne", "or"]

    /// Where a PERSON's mail comes from: never a service's own domain,
    /// whatever the seat is called (Gmail's own bridge reaches `gmail.com`).
    static let mailboxDomains: Set<String> = [
        "gmail.com", "googlemail.com", "icloud.com", "me.com", "mac.com", "yahoo.com",
        "ymail.com", "outlook.com", "hotmail.com", "live.com", "msn.com", "aol.com",
        "proton.me", "protonmail.com", "pm.me", "fastmail.com", "hey.com", "gmx.com",
        "gmx.net", "mail.com", "zoho.com", "yandex.com",
    ]

    /// The registrable domain of a host, a mailbox or a link: the label a
    /// registry sold and its suffix (`mail.notion.so` → `notion.so`). nil for
    /// anything that is not a plain domain name — prose ("the site you
    /// saved"), an address literal, a single label, a bare suffix.
    static func registrable(_ raw: String?) -> String? {
        guard var host = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !host.isEmpty else { return nil }
        if let scheme = host.range(of: "://") { host = String(host[scheme.upperBound...]) }
        if let at = host.lastIndex(of: "@") { host = String(host[host.index(after: at)...]) }
        if let cut = host.firstIndex(where: { $0 == "/" || $0 == ":" || $0 == "?" || $0 == "#" }) {
            host = String(host[..<cut])
        }
        while host.hasSuffix(".") { host.removeLast() }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard labels.count >= 2,
              labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }),
              let tld = labels.last, tld.count >= 2, tld.allSatisfy(\.isLetter) else { return nil }
        let lastTwo = labels.suffix(2).joined(separator: ".")
        if twoLevelSuffixes.contains(lastTwo) {
            return labels.count >= 3 ? labels.suffix(3).joined(separator: ".") : nil
        }
        if genericSecondLevels.contains(labels[labels.count - 2]) { return nil }
        return lastTwo
    }

    /// The label a registry sold: `linear` of `linear.app`.
    static func label(ofDomain domain: String) -> String {
        String(domain.prefix { $0 != "." })
    }

    // MARK: - An app's own sites

    /// A registrable domain → the ONE app it names.
    /// - Parameters:
    ///   - offers: the catalogue's names, in its order.
    ///   - hosts: the hosts each app's bridge reaches, by the app's name.
    static func domains(offers: [String], hosts: [String: [String]]) -> [String: String] {
        var byDomain: [String: String] = [:]
        var shared: Set<String> = []
        for offer in offers {
            let own = Set(names(offer).map(compact))
            for host in hosts[offer] ?? [] {
                guard let domain = registrable(host),
                      !mailboxDomains.contains(domain),
                      // The app's OWN domain, not a provider it reads through.
                      own.contains(compact(label(ofDomain: domain)))
                else { continue }
                if let holder = byDomain[domain], holder != offer { shared.insert(domain) }
                byDomain[domain] = offer
            }
        }
        // Two apps on one domain: it names neither.
        for domain in shared { byDomain[domain] = nil }
        return byDomain
    }
}
