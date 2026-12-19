import Foundation

/// WHOSE account a connection reads (prd §1162) — "acme" under GitHub,
/// "Acme Inc" under Stripe — drawn under the name on its account page.
///
/// A key carries no name, so "Reading" was all a page could say, and a person
/// with a work and a personal account could not tell which key they had
/// pasted until the wrong repositories arrived. Several seats already learned
/// the name and kept it to themselves (Stripe's account, Polar's and Sentry's
/// organisation, PostHog's project, Wise's profile); the token bridges learn
/// it from the provider's own "who am I" read at connect
/// (`TokenWhoAmI`). This is the one place a page asks.
///
/// Keyed by the seat id, in the app-group defaults, like `AccountNotes`. A
/// name is a fact about the account, never a secret, and never part of the key.
enum AccountIdentity {
    static let key = "account.identity.v1"

    static var defaults: UserDefaults { SharedStore.groupDefaults ?? .standard }

    /// The account's name, from this store or the seat's own record. Reads
    /// `UserDefaults` only — never the Keychain, never the network — so a page
    /// may call it from `onAppear`.
    static func name(for seat: String) -> String? {
        if let stored = (defaults.dictionary(forKey: key) as? [String: String])?[seat], !stored.isEmpty {
            return stored
        }
        let held: String? = switch seat {
        case TokenBridge.stripe.bridgeID:  StripeAccount.accountName
        case TokenBridge.polar.bridgeID:   PolarAccount.orgName
        case TokenBridge.wise.bridgeID:    WiseAuth.profileName
        default: nil
        }
        guard let held, !held.isEmpty else { return nil }
        return held
    }

    static func set(_ name: String?, for seat: String) {
        var book = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty { book.removeValue(forKey: seat) } else { book[seat] = trimmed }
        if book.isEmpty { defaults.removeObject(forKey: key) } else { defaults.set(book, forKey: key) }
        NotificationCenter.default.post(name: changed, object: seat)
    }

    /// Posted with the seat id when a name is learned — the page that is open
    /// re-reads, since the name arrives a beat after the connect does.
    static let changed = Notification.Name("AccountIdentity.changed")
}

/// The token bridges' "who am I" (prd §1162). None of the kept token
/// bridges documents one, so a missing name draws nothing, never a guess.
enum TokenWhoAmI {
    static func name(_ bridge: TokenBridge, token: String) async -> String? {
        nil
    }
}
