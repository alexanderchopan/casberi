import SwiftUI

/// **HOME IS A THREAD UNDER ONE CARD (owner, 2026-12-21; Messages and WhatsApp
/// are the bar, `docs/design-system.md` "The chat").** What you are told
/// stands on the left, its speaker's face beside the bubble; what you did
/// stands on your side. One thought to a bubble, every bubble hugging its
/// words. These are its parts.
///
/// **IT OPENS, AND SAYS SO (owner, 2026-12-21: "they all open up too and i want
/// user to know that"; reverses 2026-12-16's "take all chevrons off", under
/// the card only).** A reply has none: it does what it says.
struct HomeOpens: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .dsGlyph(.tick, weight: .bold)
            .foregroundStyle(DS.textSecondary)
            .accessibilityHidden(true)
    }
}

/// One thing you are told: who says it, and the words, opening its page.
struct HomeTold<Face: View>: View {
    let words: Text
    /// A second, smaller line: what an ask with no reply of its own means.
    var line: String? = nil
    let said: String
    let open: () -> Void
    @ViewBuilder let face: Face

    var body: some View {
        Button {
            DSHaptic.selection()
            open()
        } label: {
            HStack(alignment: .bottom, spacing: DS.Space.s2) {
                face.frame(width: DS.Mark.row, height: DS.Mark.row)
                    .accessibilityHidden(true)
                HStack(spacing: DS.Space.s2) {
                    VStack(alignment: .leading, spacing: 2) {
                        words.dsText(.body20).monospacedDigit().foregroundStyle(DS.newsInk)
                            .contentTransition(.numericText())
                        if let line {
                            Text(verbatim: line).dsText(.label15).foregroundStyle(DS.textSecondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    HomeOpens()
                }
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DSBubble.quiet, in: DSBubble.says())
            }
            // Half the air to its neighbours, so the target is a finger's.
            .contentShape(Rectangle().inset(by: -HomeThread.close / 2))
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: said))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum HomeThread {
    /// Between two speakers, and under the card.
    static let gap: CGFloat = DS.Space.s2
    /// Between two things told one after the other.
    static let close: CGFloat = DS.Space.s1 + DS.Space.hair
    /// The figure in a sentence: white, a step heavier than its words.
    static func figure(_ words: String) -> Text {
        Text(verbatim: words).fontWeight(.semibold).foregroundStyle(DS.textPrimary)
    }
}

/// What your money did, on your side: the figure, its words, whose it was
/// with, and the page's name, so the bubble says it is your transactions.
struct HomeDayBubble: View {
    /// Nil when no money moved this week.
    let day: HomeDay?
    let open: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            open()
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s2) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) { sentence.fixedSize() }
                        page.fixedSize()
                    }
                    faces
                    HomeOpens()
                }
                // Large text: the day under its figure, the faces under both.
                HStack(spacing: DS.Space.s2) {
                    VStack(alignment: .leading, spacing: 0) {
                        sentence.fixedSize(horizontal: false, vertical: true)
                        page
                        faces.padding(.top, DS.Space.s2)
                    }
                    HomeOpens()
                }
            }
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.lifted, in: DSBubble.says(yours: true))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: ([WalletSection.activity.label, day?.said ?? Self.quiet]
            + (day?.faces.map(\.name) ?? [])).joined(separator: ", ")))
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    static var quiet: String { String(localized: "No money moved this week") }

    @ViewBuilder private var sentence: some View {
        if let day {
            Text(verbatim: day.money).dsText(.price28).monospacedDigit().foregroundStyle(DS.textPrimary)
                .contentTransition(.numericText())
                .homeFigureCircle(day.said, air: 0)
            Text(verbatim: day.words).dsText(.body20).foregroundStyle(DS.newsInk)
        } else {
            Text(verbatim: Self.quiet).dsText(.body20).foregroundStyle(DS.textPrimary)
        }
    }

    private var page: some View {
        Text(verbatim: WalletSection.activity.label).dsText(.label15).foregroundStyle(DS.textSecondary)
            .lineLimit(1)
    }

    @ViewBuilder private var faces: some View {
        if let day, !day.faces.isEmpty { HomeDayFaces(faces: day.faces, ring: DSBubble.lifted) }
    }
}

/// What today came to, else the newest day in the last week that came to
/// something (`FeedScreen.homeDayNet`).
struct HomeDay: Equatable {
    /// "$143", no sign: the words say which way.
    let money: String
    /// "spent today", "came in Friday".
    let words: String
    let faces: [HomeDayFace]
    var said: String { "\(money) \(words)" }
}

/// An ask, your reply to it, and the small word that puts it off.
struct HomeAskThread<Told: View, Reply: View>: View {
    let later: () -> Void
    @ViewBuilder let told: Told
    @ViewBuilder let reply: Reply

    var body: some View {
        VStack(alignment: .trailing, spacing: HomeThread.gap) {
            told
            VStack(alignment: .trailing, spacing: 0) {
                reply
                Button {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { later() }
                } label: {
                    Text("Not now").dsText(.label15).foregroundStyle(DS.textSecondary)
                        .padding(.horizontal, DS.Space.s4)
                        .padding(.vertical, DS.Space.s3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

// MARK: - The +

/// **THE + STANDS AT THE FOOT, AS MESSAGES' DOES (owner, 2026-12-21: "it is
/// fine in the bottom like messages does it").** Across from Move, on the
/// shell, so it stays while Home scrolls; there only while Home is in front.
struct HomePlusButton: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        if chrome.homePlus, chrome.bandTitle == nil, !chrome.moveMenu {
            Button {
                DSHaptic.selection()
                chrome.homeAddPending = true
            } label: {
                HomePlusGlyph()
                    .dsGlass(cornerRadius: HomePlusGlyph.side / 2, tint: PlaceTabBar.lens)
                    .dsTapTarget(Circle())
            }
            .buttonStyle(PressSpring())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { chrome.homePlusFrame = $0 }
            .accessibilityLabel(Text("Add"))
            .accessibilityHint(Text("Contacts, wallets, accounts, notes and more"))
            .transition(.opacity)
        }
    }
}

extension View {
    /// The shell's + follows Home, and its tap raises Home's own tray.
    @MainActor
    func homePlusHooks(_ screen: FeedScreen) -> some View {
        self
            .onChange(of: screen.isActive && screen.homeHeadShown && !screen.homeBare, initial: true) { was, on in
                // Only Home writes it, so a room arriving never clears it.
                guard screen.source == "All", on != screen.chrome.homePlus else { return }
                withAnimation(DS.Motion.standard) { screen.chrome.homePlus = on }
            }
            .onChange(of: screen.chrome.homeAddPending) { _, asked in
                guard asked, screen.isActive, screen.homeHeadShown else { return }
                screen.chrome.homeAddPending = false
                screen.chrome.homeAdding = screen.homeAdding
            }
            #if DEBUG
            // `-homeAddOpen YES`: the + opens on its own, for a screenshot.
            .onChange(of: screen.chrome.homePlus, initial: true) { _, shown in
                guard shown, screen.source == "All", !HomeAdding.sampled,
                      UserDefaults.standard.bool(forKey: "homeAddOpen") else { return }
                HomeAdding.sampled = true
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    screen.chrome.homeAdding = screen.homeAdding
                }
            }
            #endif
    }
}
