import SwiftUI

/// What Home's Add bubble can set up (money only, 2026-12-19), in the order
/// the tray lists them: Tacit leads.
enum HomeAddItem: String, CaseIterable, Identifiable {
    case tacit, follow, watch, link
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tacit: String(localized: "Add your Tacit account")
        case .follow: String(localized: "Follow a wallet")
        case .watch: String(localized: "Watch a token")
        case .link: String(localized: "Link an account")
        }
    }

    var glyph: String {
        switch self {
        case .tacit: "key"
        case .follow: "eye"
        case .watch: "chart.line.uptrend.xyaxis"
        case .link: "link"
        }
    }
}

/// The Add bubble's short tray: only what is not set up.
struct HomeAddTray: View {
    let items: [HomeAddItem]
    let pick: (HomeAddItem) -> Void

    var body: some View {
        DSTray(title: String(localized: "Add"), height: CGFloat(150 + items.count * 56)) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(items) { item in
                    DSDoorRow(icon: item.glyph, title: Text(verbatim: item.title)) { pick(item) }
                }
            }
        }
    }
}
