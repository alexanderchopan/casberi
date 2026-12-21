import SwiftUI

/// What Home's + can add, in the order the tray lists them: what people add
/// most first, Tacit (the rarest) last (owner, 2026-12-20).
enum HomeAddItem: String, CaseIterable, Identifiable {
    case follow, link, subscription, watch, goal, roundUps, tacit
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

    /// **WHAT IT GIVES YOU, ONE SMALL LINE (owner, 2026-12-20: "say something
    /// about earn on aave in privacy pools").** The follow-up question that
    /// used to say it is gone, so the row does. A goal already set is changed,
    /// never added twice.
    func line(goalSet: Bool) -> String {
        switch self {
        case .follow: String(localized: "Follow any address")
        case .link: String(localized: "An app or a bank")
        case .subscription: String(localized: "Track what renews")
        case .watch: String(localized: "Follow a price")
        case .goal: goalSet ? String(localized: "Change your goal") : String(localized: "A target for your private balance")
        case .roundUps: String(localized: "Earn on Aave in Privacy Pools")
        case .tacit: String(localized: "Read your private balance")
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
        DSTray(title: String(localized: "Add"), height: CGFloat(210 + items.count * 76)) {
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
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: item.noun).dsText(.heading20).foregroundStyle(DS.textPrimary)
                                    Text(verbatim: item.line(goalSet: SavingsGoalStore.shared.goal != nil))
                                        .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                                // It opens a page: a chevron says so, grey (owner: no glyphs).
                                Image(systemName: "chevron.right").dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                            }
                            .padding(.horizontal, DSThreadBubble.padH)
                            .padding(.vertical, DS.Space.s2)
                            .frame(minHeight: 72)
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
