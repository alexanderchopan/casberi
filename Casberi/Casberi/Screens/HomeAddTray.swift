import SwiftUI

/// What Home's + can add (money only, 2026-12-19), in the order
/// the tray lists them: Tacit leads.
enum HomeAddItem: String, CaseIterable, Identifiable {
    case tacit, follow, watch, subscription, goal, roundUps, link
    var id: String { rawValue }

    var title: String {
        switch self {
        case .tacit: String(localized: "Add your Tacit account")
        case .follow: String(localized: "Follow a wallet")
        case .watch: String(localized: "Watch a token")
        case .subscription: String(localized: "Add a subscription")
        case .goal: String(localized: "Set a savings goal")
        case .roundUps: String(localized: "Round-ups")
        case .link: String(localized: "Link an account")
        }
    }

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

    /// What Casberi asks back once you have answered.
    var question: String {
        switch self {
        case .tacit: String(localized: "Which Tacit account?")
        case .follow: String(localized: "Which address?")
        case .watch: String(localized: "Which token?")
        case .subscription: String(localized: "What renews?")
        case .goal: String(localized: "What are you saving for?")
        case .roundUps: String(localized: "How much to round up?")
        case .link: String(localized: "Which app or bank?")
        }
    }

    /// The pink act under the question, the old row's words.
    var verb: String {
        self == .roundUps ? String(localized: "Set up Round-ups") : title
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
/// noun, then the question that noun leads to and the one act, in Move's pink.
/// Tacit until yours is added; the savings goal and Round-ups are the
/// account's, so only once you have one.
struct HomeAddTray: View {
    let items: [HomeAddItem]
    let pick: (HomeAddItem) -> Void

    @State private var chosen: HomeAddItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DSTray(title: String(localized: "Add"), height: CGFloat(210 + items.count * 64)) {
            VStack(alignment: .leading, spacing: DSBubble.gap) {
                told(String(localized: "What do you want to add?"))
                // **ONE LIST, AS SEND'S TOKENS ARE (owner, 2026-12-20: "this is
                // what it looks like there").** The nouns are rows in one card;
                // your answer is the row you tapped, alone, and a tap on it
                // brings the list back.
                answers(chosen.map { [$0] } ?? items)
                if let chosen {
                    told(chosen.question)
                    DSReplyBubble(word: chosen.verb) { pick(chosen) }
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: chosen.verb))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { pick(chosen) }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .transition(arrives)
                }
            }
            .animation(reduceMotion ? nil : DS.Motion.standard, value: chosen)
        }
    }

    private var arrives: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8))
    }

    private func told(_ words: String) -> some View {
        Text(verbatim: words)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.quiet, in: DSBubble.told(DSThreadBubble.radius))
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(arrives)
    }

    /// The nouns, one card of rows: glyph in the pink, the noun big.
    private func answers(_ rows: [HomeAddItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { item in
                Button {
                    DSHaptic.selection()
                    chosen = chosen == nil ? item : nil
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
                .accessibilityHint(chosen == nil ? Text("") : Text("Choose another"))
            }
        }
        .padding(.vertical, DS.Space.s1)
        .background(DSBubble.news, in: RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous))
        .transition(arrives)
    }
}
