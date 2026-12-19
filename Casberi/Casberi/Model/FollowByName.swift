import Foundation

/// **WHAT AN APP FOLLOWS BY NAME (prd §1300, user: "every category's + lists
/// its follow-by-name apps from the catalogue").** A Feed section's + is a
/// list of its category's catalogue apps that can follow something you name
/// — a person, a channel, a package — connected or not, so a + never has to
/// be kept in step with the catalogue by hand.
///
/// An app joins by a row here and nothing else: its category comes from the
/// catalogue (`BridgeCatalog.category(of:)`), and what its row opens from
/// `FeedScreen.followByName`.
enum FollowByName {
    /// One app the + lists, and what it follows.
    struct Door: Equatable, Sendable {
        let app: String
        let what: String
    }

    /// What each app follows, by catalogue name.
    static let whats: [String: String] = [
        // Media
        "ETHBEAT": String(localized: "A chain"),
        "Walletbeat": String(localized: "A wallet"),
    ]

    /// Where a row lands, the same from the Feed and from Sources: the tray
    /// that app's follow already runs; `.page` is an app whose follow lives
    /// on its own page (ETHBEAT, Walletbeat).
    enum Landing: Equatable {
        case reading, page
    }

    static func landing(for app: String) -> Landing {
        app == "RSS" ? .reading : .page
    }

    /// The category's apps that follow by name, A–Z: what its + lists.
    static func doors(in category: String) -> [Door] {
        BridgeCatalog.offers
            .compactMap { offer -> Door? in
                guard let what = whats[offer.name], BridgeCatalog.category(of: offer) == category else { return nil }
                return Door(app: offer.name, what: what)
            }
            .sorted { $0.app.localizedStandardCompare($1.app) == .orderedAscending }
    }
}
