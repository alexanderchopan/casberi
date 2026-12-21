import SwiftUI

/// What Home's + can add (money only, 2026-12-19), in the order
/// the tray lists them: Tacit leads.
enum HomeAddItem: String, CaseIterable, Identifiable {
    case tacit, follow, watch, subscription, goal, roundUps, link
    var id: String { rawValue }

    /// **NOUNS FIRST, THE VERB LAST (owner, 2026-12-20: "focus on the nouns,
    /// not the verbs … like Make private").** What you answer with.
    var noun: String {
        switch self {
        case .tacit: String(localized: "Tacit account")
        case .follow: String(localized: "Wallet")
        case .watch: String(localized: "Watchlist token")
        case .subscription: String(localized: "Subscription")
        case .goal: String(localized: "Savings goal")
        case .roundUps: String(localized: "Round-ups")
        case .link: String(localized: "Account")
        }
    }

    var glyph: String {
        switch self {
        case .tacit: "key"
        case .follow: "eye"
        case .watch: "chart.line.uptrend.xyaxis"
        case .subscription: "repeat"
        case .goal: "target"
        case .roundUps: "arrow.up.circle"
        case .link: "link"
        }
    }
}

/// The +'s tray, as a chat like Make private's: Casberi asks, your answer is a
/// noun, and the tap opens that page (owner, 2026-12-20: "there is no choice
/// there, it should just bring me to the link account page"). Tacit until
/// yours is added; the savings goal and Round-ups are the account's, so only
/// once you have one.
struct HomeAddTray: View {
    let items: [HomeAddItem]
    let pick: (HomeAddItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DSTray(title: String(localized: "Add"), height: CGFloat(210 + items.count * 64)) {
            VStack(alignment: .leading, spacing: DSBubble.gap) {
                Text(verbatim: String(localized: "What do you want to add?"))
                    .dsText(.body20)
                    .foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DSThreadBubble.padH)
                    .padding(.vertical, DSThreadBubble.padV)
                    .background(DSBubble.quiet, in: DSBubble.told(DSThreadBubble.radius))
                    .frame(maxWidth: .infinity, alignment: .leading)
                // One card of rows, as Send's tokens are; a tap opens the page.
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        Button {
                            DSHaptic.selection()
                            pick(item)
                        } label: {
                            HStack(spacing: DS.Space.s3) {
                                Image(systemName: item.glyph).dsGlyph(.body).foregroundStyle(DS.moveInk)
                                    .frame(width: 34)
                                Text(verbatim: item.noun).dsText(.heading20).foregroundStyle(DS.textPrimary)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, DSThreadBubble.padH)
                            .frame(minHeight: 60)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPress())
                    }
                }
                .padding(.vertical, DS.Space.s1)
                .background(DSBubble.news, in: RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous))
            }
        }
    }
}
