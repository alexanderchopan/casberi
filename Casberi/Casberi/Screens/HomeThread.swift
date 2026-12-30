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
                        words.lineSpacing(DSThreadBubble.leading).dsText(.body20)
                            .monospacedDigit().foregroundStyle(DS.newsInk)
                            .contentTransition(.numericText())
                        if let line {
                            Text(verbatim: line).dsText(.label15).foregroundStyle(DS.textSecondary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    if arrow { HomeOpens() }
                }
                .dsSaid()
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

// MARK: - The foot

/// **HOME FLOATS NO BUTTON; EVERY PAGE OFF IT HAS THE WAY BACK,** at the left of
/// the foot, and so do Home's own cards while they are turned to Receive. The
/// other side is where Home's threads put their ✕.
struct ShellFoot: View {
    @Environment(ShellChrome.self) private var chrome
    /// The toast's bar has the disc's place just now. Taken out, never faded:
    /// glass keeps drawing at no opacity, and it showed through the bar.
    @State private var isBar = false

    var body: some View {
        ZStack {
            Color.clear
                .frame(width: FootDisc.side, height: FootDisc.side)
                // The capture flight lands here.
                .background { FeedTabFrame() }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { chrome.footSeat = $0 }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if chrome.backStands || HomeReceive.backStands(chrome), !isBar {
                back
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .onChange(of: chrome.footTaken, initial: true) { _, taken in
            guard !taken else { swap(true); return }
            guard isBar else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                if !chrome.footTaken { swap(false) }
            }
        }
    }

    /// At once, never a fade.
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
            // Receive is no page: its cards turn back where they stand.
            if HomeReceive.backStands(chrome) { HomeReceive.shared.goBack(); return }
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
}

extension View {
    /// The shell knows when Home is in front, and a door that names Settings
    /// raises it.
    @MainActor
    func homeShellHooks(_ screen: FeedScreen) -> some View {
        self
            .onChange(of: screen.isActive && screen.homeHeadShown, initial: true) { was, on in
                // Only Home writes it, so a room arriving never clears it.
                guard screen.source == "All", on != screen.chrome.homeShown else { return }
                screen.chrome.homeShown = on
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
                case .link:
                    screen.chrome.raiseSettings(screen.homeAdding(at: .link, standing: true))
                }
            }
            #if DEBUG
            // `-homeAddOpen YES`: Add something opens on its own, for a screenshot.
            .onChange(of: screen.chrome.homeShown, initial: true) { _, shown in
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
