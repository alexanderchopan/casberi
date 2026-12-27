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
    /// **THE PAGE IT OPENS, ITS FIRST LINE (owner, 2026-12-22: "these other
    /// thread items on home probably need their titles so its clear why they
    /// are there eg following watchlist and risks same way transactions has",
    /// and "the title should be on top").** An ask carries none: it says itself.
    var title: String? = nil
    let words: Text
    /// A second, smaller line: what an ask with no reply of its own means.
    var line: String? = nil
    let said: String
    /// False where a reply stands under it: the reply is the door, and two
    /// arrows for one door read as two (owner, 2026-12-22).
    var arrow = true
    /// False where the answer lands in Home's chat: no page grows out of it.
    var grows = true
    /// Its state as a reaction on the corner; nil where there is none to say.
    var tapback: HomeTapback? = nil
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
            HStack(alignment: .bottom, spacing: DS.Space.s2) {
                face.frame(width: DS.Mark.row, height: DS.Mark.row)
                    .accessibilityHidden(true)
                HStack(spacing: DS.Space.s2) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let title {
                            // The name is what the eye runs down, as a group chat's
                            // is: white and a step heavier. The faces tell them apart.
                            Text(verbatim: title).dsText(.label15).fontWeight(.semibold).foregroundStyle(DS.textPrimary).lineLimit(1)
                        }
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
                    } else if let tapback {
                        HomeTapbackMark(tapback: tapback).offset(x: DS.Space.s2, y: -DS.Space.s2)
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

/// **A TAPBACK SAYS A STATE, NEVER DECORATES.** All clear, something to look
/// at, up or down; the words beside it say the same to VoiceOver.
enum HomeTapback {
    case clear, look, up, down, cameIn, wentOut
    var glyph: String {
        switch self {
        case .clear: "checkmark"
        case .look: "exclamationmark"
        case .up: "arrow.up"
        case .down: "arrow.down"
        case .cameIn: "arrow.down.left"
        case .wentOut: "arrow.up.right"
        }
    }
    @MainActor var ink: Color {
        switch self {
        case .clear, .up, .cameIn: DS.confirmInk
        case .look: DS.attentionInk
        case .down: DS.destructiveInk
        // Spending is no fault: white, never red.
        case .wentOut: DS.textPrimary
        }
    }
}

struct HomeTapbackMark: View {
    let tapback: HomeTapback
    /// The corner it stands on.
    var corner: UnitPoint = .topTrailing
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        // Every glyph takes the check's width: a narrow "!" drew a small disc.
        Image(systemName: HomeTapback.clear.glyph).hidden()
            .overlay { Image(systemName: tapback.glyph).foregroundStyle(tapback.ink) }
            .dsGlyph(.caption, weight: .bold)
            .padding(DS.Space.s1 + DS.Space.hair)
            .background(DSBubble.lifted, in: Circle())
            // A rim of the page, so it stands off the bubble's own grey.
            .background(Circle().fill(DS.page).padding(-DS.Space.hair))
            // At accessibility sizes the glyph more than doubles and covered
            // the bubble's first letter; it keeps to its corner.
            .scaleEffect(typeSize.isAccessibilitySize ? 0.6 : 1, anchor: corner)
            .transition(.scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
            .accessibilityHidden(true)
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
    @State private var spot = CardGrowSpot()

    var body: some View {
        Button {
            DSHaptic.selection()
            spot.leave()
            open()
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s2) {
                    VStack(alignment: .leading, spacing: 0) {
                        // The title leads, as on every bubble (owner, 2026-12-22).
                        page.fixedSize()
                        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) { sentence.fixedSize() }
                    }
                    faces
                    HomeOpens()
                }
                // Large text: the day under its figure, the faces under both.
                HStack(spacing: DS.Space.s2) {
                    VStack(alignment: .leading, spacing: 0) {
                        page
                        sentence.fixedSize(horizontal: false, vertical: true)
                        faces.padding(.top, DS.Space.s2)
                    }
                    HomeOpens()
                }
            }
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.lifted, in: DSBubble.says(yours: true))
            .cardGrowSource(spot)
            // On your side a reaction stands on the near corner.
            .overlay(alignment: .topLeading) {
                if let day { HomeTapbackMark(tapback: day.cameIn ? .cameIn : .wentOut, corner: .topLeading).offset(x: -DS.Space.s2, y: -DS.Space.s2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        // The faces reach past the figure's day, so they are not read with it.
        .accessibilityLabel(Text(verbatim: [WalletSection.activity.label, day?.said ?? Self.quiet].joined(separator: ", ")))
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    static var quiet: String { String(localized: "No money moved this week") }

    @ViewBuilder private var sentence: some View {
        if let day {
            // The thread's own size (owner, 2026-12-22: at 28 this bubble
            // stood larger than the others and was harder to scan past).
            Text(verbatim: day.money).dsText(.heading20).monospacedDigit().foregroundStyle(DS.textPrimary)
                .contentTransition(.numericText())
                // It rolls whoever changed it (2026-12-22): a figure never jumps.
                .animation(DS.Motion.standard, value: day.money)
                .homeFigureCircle(day.said, air: 0)
            Text(verbatim: day.words).dsText(.body20).foregroundStyle(DS.newsInk)
        } else {
            Text(verbatim: Self.quiet).dsText(.body20).foregroundStyle(DS.textPrimary)
        }
    }

    private var page: some View {
        Text(verbatim: WalletSection.activity.label).dsText(.label15).fontWeight(.semibold).foregroundStyle(DS.textPrimary)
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
    var cameIn = false
    var said: String { "\(money) \(words)" }
}

/// An ask, your reply to it, and the small word that puts it off.
struct HomeAskThread<Told: View, Reply: View>: View {
    let later: () -> Void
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
                HStack(spacing: 0) { notNow; reply }
                VStack(alignment: .trailing, spacing: 0) { reply; notNow }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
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

/// **THE + STANDS AT THE FOOT, AS MESSAGES' DOES (owner, 2026-12-21: "it is
/// fine in the bottom like messages does it").** Across from Move, on the
/// shell, so it stays while Home scrolls; there only while Home is in front.
struct HomePlusButton: View {
    @Environment(ShellChrome.self) private var chrome
    /// It is the toast's bar just now (`FootBar`): gone as the bar opens,
    /// back once it has closed. Taken out, never faded: glass keeps drawing
    /// at no opacity, and the + showed through the bar.
    @State private var isBar = false

    var body: some View {
        ZStack {
            if chrome.plusStands, !isBar {
                button.transition(.opacity)
            } else if chrome.backStands, !isBar {
                back.transition(.opacity)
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
    /// pushed page's own door, in the seat the + left.
    private var back: some View {
        Button {
            DSHaptic.tap()
            // The page's figure goes home with it, as the title's word does.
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
            HomePlusGlyph()
                .dsGlass(cornerRadius: HomePlusGlyph.side / 2, tint: PlaceTabBar.lens)
                .dsTapTarget(Circle())
        }
        .buttonStyle(PressSpring())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { chrome.homePlusFrame = $0 }
        .accessibilityLabel(Text("Add"))
        .accessibilityHint(Text("Contacts, wallets, accounts, notes and settings"))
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
            .onChange(of: screen.chrome.homeAddTaps) {
                guard screen.isActive, screen.homeHeadShown else { return }
                screen.chrome.homeAdding = screen.homeAdding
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
