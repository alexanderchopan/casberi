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
    /// False where a reply stands under it: the reply is the door, and two
    /// arrows for one door read as two (owner, 2026-12-22).
    var arrow = true
    /// False where the answer lands in Home's chat: no page grows out of it.
    var grows = true
    let open: () -> Void
    @ViewBuilder let face: Face
    @Environment(\.homeAskPutOff) private var putOff
    @State private var spot = CardGrowSpot()

    var body: some View {
        Button {
            DSHaptic.selection()
            if grows { spot.leave() }
            open()
        } label: {
            HStack(alignment: .bottom, spacing: HomeThread.faceGap) {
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
                    if arrow { HomeOpens() }
                }
                .padding(.horizontal, DSThreadBubble.padH)
                .padding(.vertical, DSThreadBubble.padV)
                .background(DSBubble.quiet, in: DSBubble.says())
                .cardGrowSource(spot)
                // **PUT OFF IS A TAPBACK (owner, 2026-12-22: "make all these
                // changes").** "Not now" stamps the ask's corner, as a
                // reaction lands in Messages, and then the ask leaves.
                .overlay(alignment: .topTrailing) {
                    if putOff {
                        Image(systemName: "moon.zzz.fill")
                            .dsGlyph(.body)
                            .foregroundStyle(DS.textPrimary)
                            .padding(DS.Space.s2)
                            .background(DSBubble.lifted, in: Circle())
                            .offset(x: DS.Space.s4 + DS.Space.s1, y: -DS.Space.s4)
                            .transition(.scale(scale: 0.4, anchor: .bottomLeading).combined(with: .opacity))
                            .accessibilityHidden(true)
                    }
                }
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

extension EnvironmentValues {
    /// The ask above was just put off: its bubble wears the tapback.
    @Entry var homeAskPutOff = false
}

enum HomeThread {
    /// Between two speakers, and under the card. **TWO GAPS, NO OTHERS
    /// (owner, 2026-12-22: "make the changes"):** under the card they ran
    /// 7, 15, 10, 15, 30, 13 and 5 points; now this between speakers and
    /// `close` inside one speaker's group.
    static let gap: CGFloat = DS.Space.s3
    /// Between two things told one after the other.
    static let close: CGFloat = DS.Space.s1 + DS.Space.hair
    /// Everything under the cards keeps the cards' own edges.
    static var edge: CGFloat { HomeSlipPaper.margin + HomePlaceBand.inset }
    /// A face stands in the cards' marks' column, and its bubble's words in
    /// their names'.
    static let lead: CGFloat = DS.Space.s4
    static let faceGap: CGFloat = DS.Space.s1
    /// Where a bubble's words start.
    static let words: CGFloat = lead + DS.Mark.row + faceGap + DSThreadBubble.padH
    /// The figure in a sentence: white, a step heavier than its words.
    static func figure(_ words: String) -> Text {
        Text(verbatim: words).fontWeight(.semibold).foregroundStyle(DS.textPrimary)
    }
}

/// What your money did, the first thing Home says: "You spent $143 today",
/// said by the last three it was with. It opens Transactions.
struct HomeDayBubble: View {
    let day: HomeDay
    let open: () -> Void
    @State private var spot = CardGrowSpot()

    var body: some View {
        Button {
            DSHaptic.selection()
            spot.leave()
            open()
        } label: {
            HStack(alignment: .bottom, spacing: HomeThread.faceGap) {
                face.frame(width: DS.Mark.row, height: DS.Mark.row).accessibilityHidden(true)
                sentence
                    .padding(.horizontal, DSThreadBubble.padH)
                    .padding(.vertical, DSThreadBubble.padV)
                    .background(DSBubble.quiet, in: DSBubble.says())
                    .cardGrowSource(spot)
            }
            .contentShape(Rectangle().inset(by: -HomeThread.close / 2))
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        // The faces reach past the figure's day, so they are not read with it.
        .accessibilityLabel(Text(verbatim: [WalletSection.activity.label, day.said].joined(separator: ", ")))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sentence: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                said(day.before)
                figure(day)
                said(day.after)
            }
            .fixedSize()
            // Large text wraps as a sentence does.
            Text("\(Text(verbatim: day.before))\(HomeThread.figure(day.money))\(Text(verbatim: day.after))")
                .dsText(.body20).monospacedDigit().foregroundStyle(DS.newsInk)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func said(_ words: String) -> some View {
        Text(verbatim: words).dsText(.body20).foregroundStyle(DS.newsInk)
    }

    private func figure(_ day: HomeDay) -> some View {
        Text(verbatim: day.money).dsText(.body20).fontWeight(.semibold).monospacedDigit().foregroundStyle(DS.textPrimary)
            .contentTransition(.numericText())
            // It rolls whoever changed it: a figure never jumps.
            .animation(DS.Motion.standard, value: day.money)
            .homeFigureCircle(day.said, air: 0)
    }

    @ViewBuilder private var face: some View {
        if !day.faces.isEmpty { HomeDayFaces(faces: day.faces) }
        else { DSGlyphLead(glyph: WalletSection.activity.glyph) }
    }
}

/// What today came to (`FeedScreen.homeDayNet`).
struct HomeDay: Equatable {
    /// "$143", no sign: the words say which way.
    let money: String
    /// "You spent $143 today": the figure stands where the language puts it.
    let said: String
    let faces: [HomeDayFace]
    private var halves: [String] { said.components(separatedBy: money) }
    var before: String { halves.first ?? "" }
    var after: String { halves.dropFirst().joined(separator: money) }
}

/// An ask, your reply to it, and beside the reply the small word that puts it
/// off, or how many more wait behind it.
struct HomeAskThread<Told: View, Reply: View>: View {
    let later: () -> Void
    /// Others wait behind this one: the line says so, and opens them.
    var more: (words: String, open: () -> Void)? = nil
    @ViewBuilder let told: Told
    @ViewBuilder let reply: Reply
    @State private var putOff = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        VStack(alignment: .trailing, spacing: HomeThread.close) {
            told.environment(\.homeAskPutOff, putOff)
            // **ONE ANSWER LINE (owner, 2026-12-22):** the small word stood
            // under the reply on an edge of its own; beside it, the two are
            // one answer. Stacked only where they will not fit a line.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) { beside; reply }
                VStack(alignment: .trailing, spacing: 0) { reply; beside }
            }
            // Clear of the +, which floats at this side's foot: it stood on
            // "Not now".
            .padding(.trailing, HomePlusGlyph.side + DS.Space.s2)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder private var beside: some View {
        if let more {
            Button {
                DSHaptic.selection()
                more.open()
            } label: {
                Text(verbatim: more.words).dsText(.label15).foregroundStyle(DS.attentionInk)
                    .padding(.horizontal, DS.Space.s4)
                    .padding(.vertical, DS.Space.s3)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
        } else {
            notNow
        }
    }

    private var notNow: some View {
        Button {
            DSHaptic.selection()
            guard !still else { withAnimation(DS.Motion.standard) { later() }; return }
            guard !putOff else { return }
            withAnimation(DS.Motion.stamp) { putOff = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(650))
                withAnimation(DS.Motion.standard) { later() }
            }
        } label: {
            Text("Not now").dsText(.label15).foregroundStyle(DS.textSecondary)
                .padding(.horizontal, DS.Space.s4)
                .padding(.vertical, DS.Space.s3)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }
}

/// One person's face, or two in one face's square, as a group chat's is.
struct HomePairFace: View {
    let addresses: [String]
    var body: some View {
        if addresses.count == 1 {
            WalletFace(address: addresses[0], size: DS.Face.row, circular: true).clipShape(Circle())
        } else if addresses.count > 1 {
            ZStack {
                WalletFace(address: addresses[0], size: DS.Face.badge, circular: true).clipShape(Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                WalletFace(address: addresses[1], size: DS.Face.badge, circular: true).clipShape(Circle())
                    .background(Circle().fill(DS.page).padding(-DS.Space.hair))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
    }
}

/// Notes' face: one of its own slips, written on.
struct HomeSlipFace: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            Capsule().fill(DS.textPrimary).frame(width: DS.Space.s4, height: DS.Space.hair)
            Capsule().fill(DS.textSecondary).frame(width: DS.Space.s4 * 0.8, height: DS.Space.hair)
            Capsule().fill(DS.textSecondary).frame(width: DS.Space.s4 * 0.5, height: DS.Space.hair)
        }
        .frame(width: DS.Mark.row, height: DS.Mark.row)
        .background(NotePocket.slip, in: RoundedRectangle(cornerRadius: DS.Space.s2, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - The +

/// **THE + STANDS AT THE FOOT, ON THE RIGHT,** under the thumb: it is the one
/// button Home floats. The way back keeps the left on every other page. It is on
/// the shell, so it stays while Home scrolls; there only while Home is in front. It opens Home's list
/// in the chat and is the list's ✕ while that stands.
struct HomePlusButton: View {
    @Environment(ShellChrome.self) private var chrome
    /// It is the toast's bar just now (`FootBar`): gone as the bar opens,
    /// back once it has closed. Taken out, never faded: glass keeps drawing
    /// at no opacity, and the + showed through the bar.
    @State private var isBar = false

    var body: some View {
        ZStack {
            if chrome.plusStands, !isBar {
                button
                    // The capture flight lands on the one thing here.
                    .background { FeedTabFrame() }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .transition(.opacity)
            } else if chrome.backStands, !isBar {
                back
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .onChange(of: chrome.plusTaken, initial: true) { _, taken in
            guard !taken else { swap(true); return }
            guard isBar else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                if !chrome.plusTaken { swap(false) }
            }
        }
    }

    /// At once, never a fade: the bar closed on this same disc.
    private func swap(_ on: Bool) {
        var at = Transaction()
        at.disablesAnimations = true
        withTransaction(at) { isBar = on }
    }

    /// The way back on a Wallet page or in Notes (`ShellChrome.backStands`): a
    /// pushed page's own door.
    private var back: some View {
        Button {
            DSHaptic.tap()
            // Onto the row it came out of, or else its figure goes home with
            // it, as the title's word does.
            if PageGrow.shared.back(chrome, { chrome.goBackFromRoom() }) { return }
            FigureFlight.shared.goHome()
            withAnimation(DS.Motion.standard) { chrome.goBackFromRoom() }
        } label: {
            FootDisc(glyph: FootDisc.back)
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(Text("Back"))
    }

    private var button: some View {
        Button {
            DSHaptic.selection()
            chrome.askHomeAdd()
        } label: {
            ZStack {
                if HomeChat.shared.listOpen {
                    Image(systemName: "xmark").dsGlyph(.body, weight: .bold).foregroundStyle(DS.textPrimary)
                        .transition(.homeTurns(-45))
                } else {
                    HomePlusGlyph().transition(ProfileStore.shared.avatar == nil ? .homeTurns(45)
                                               : .opacity.combined(with: .scale(scale: 0.6)))
                }
            }
            .frame(width: HomePlusGlyph.side, height: HomePlusGlyph.side)
            .dsGlass(cornerRadius: HomePlusGlyph.side / 2, tint: PlaceTabBar.lens)
            .dsTapTarget(Circle())
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(HomeChat.shared.listOpen ? Text("Close") : Text("More"))
        .accessibilityHint(HomeChat.shared.listOpen ? Text(verbatim: "") : Text("This month, what you follow, contacts, notes and settings"))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { chrome.homePlusFrame = $0 }
    }
}

/// The + turns into the ✕ and back: one mark, an eighth of a turn apart.
private struct HomeTurns: ViewModifier {
    let by: Double
    func body(content: Content) -> some View { content.rotationEffect(.degrees(by)).opacity(by == 0 ? 1 : 0) }
}

private extension AnyTransition {
    @MainActor static func homeTurns(_ by: Double) -> AnyTransition {
        UIAccessibility.isReduceMotionEnabled ? .opacity : .modifier(active: HomeTurns(by: by), identity: HomeTurns(by: 0))
    }
}

extension View {
    /// The shell's + follows Home, and its tap opens Home's list. It stands
    /// before there is an account too: Settings has no other door.
    @MainActor
    func homePlusHooks(_ screen: FeedScreen) -> some View {
        self
            .onChange(of: screen.isActive && screen.homeHeadShown, initial: true) { was, on in
                // Only Home writes it, so a room arriving never clears it.
                guard screen.source == "All", on != screen.chrome.homePlus else { return }
                withAnimation(DS.Motion.standard) { screen.chrome.homePlus = on }
            }
            .onChange(of: screen.chrome.homeAddTaps) {
                guard screen.isActive, screen.homeHeadShown else { return }
                // The list is read off your money: the cards turn back to it.
                HomeReceive.shared.set(false, reduceMotion: screen.reduceMotion)
                HomeHeld.shared.letGo()
                if HomeChat.shared.listOpen { HomeListSlip.shared.tear() } else { HomeListSlip.shared.gone() }
                withAnimation(DS.Motion.standard) {
                    // Every ask open would stand between you and the list.
                    if HoldingsFold.shared.asksOpen, !HomeChat.shared.listOpen { HoldingsFold.shared.toggleAsks() }
                    HomeChat.shared.toggleList()
                }
            }
            // Settings has no page of its own: a door that names it raises
            // the thread at it.
            .onChange(of: screen.isActive && screen.source == CategoryFold.walletRoom
                      && screen.chrome.walletSection == .yourAccount, initial: true) { _, asked in
                guard asked else { return }
                switch screen.chrome.takeAddDoor() {
                case .settings(let step):
                    screen.chrome.raiseSettings(screen.homeAdding(at: .settings, asks: step, standing: true))
                case .wallets:
                    screen.chrome.raiseSettings(screen.homeAdding(at: .follow, standing: true))
                }
            }
            #if DEBUG
            // `-homeAddOpen YES`: Add something opens on its own, for a screenshot.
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
