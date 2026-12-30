import SwiftUI

/// **MOVE'S VERBS ARE KEYS ON HOME (`HomeMoveKeys`).** They stood on a screen
/// of their own behind a $ button, a tap before anything moved. A verb raises
/// its page over Home, and its back returns there; Receive turns Home's cards
/// (`HomeReceive`).
enum MoveMenu {
    enum Verb: String, CaseIterable {
        case buy, earn, receive, send, swap

        var label: String {
            switch self {
            case .buy: String(localized: "Buy")
            case .earn: String(localized: "Earn")
            case .receive: String(localized: "Receive")
            case .send: String(localized: "Send")
            case .swap: String(localized: "Swap")
            }
        }

        /// Over the word on Home's bar.
        var glyph: String {
            switch self {
            case .buy: "bag"
            case .earn: "leaf"
            case .receive: "arrow.down.left"
            case .send: "arrow.up.right"
            case .swap: "arrow.left.arrow.right"
            }
        }
    }

    /// The verbs offered, A–Z in the reader's language.
    static var offered: [Verb] {
        Verb.allCases.filter { $0 != .earn || AaveLend.on }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    /// An account of yours exists. Before that a key raises the walk that
    /// makes one.
    @MainActor static var ready: Bool { PhoneHome.isOn && YourAccountDemo.shownAddress != nil }

    /// A verb's page, risen from wherever you stand.
    @MainActor static func pick(_ verb: Verb, _ chrome: ShellChrome) {
        guard !chrome.moveTray else { return }
        DSHaptic.key()
        MoveWarm.start()
        guard ready else { chrome.moveTray = true; return }
        chrome.moveAsk = verb.rawValue
        // A verb's page is whole: the sheet rises to its full
        // height at once, never short and then tall once the page mounts.
        chrome.moveTall = true
        chrome.moveTray = true
    }

    /// Receive's key: down it turns the cards, and up it turns them back.
    @MainActor static func receive(_ chrome: ShellChrome, reduceMotion: Bool) {
        guard ready else { pick(.receive, chrome); return }
        DSHaptic.key()
        let on = !HomeReceive.shared.on
        // One thing at a time under the cards.
        if on { MoveWarm.start(); HomeChat.shared.end() }
        HomeReceive.shared.set(on, reduceMotion: reduceMotion)
    }

    /// Move asked for with no verb: Home, where the verbs are.
    @MainActor static func home(_ chrome: ShellChrome) {
        guard ready else { chrome.moveTray = true; return }
        chrome.moveTray = false
        chrome.openWallet()
    }
}

/// Over Home: the picture that holds while a page is put in under it
/// (`MoveStage`).
struct MoveGrowOver: View {
    var body: some View {
        MoveStageHeld().ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

/// Home's figures as Home last drew them, for the cards' figures. Home
/// hands them over where it hands them to the Wallet tile, so a page of
/// Move and Home never state two balances. It starts on what Home last
/// published for the Wallet tile, and is never cleared by a Home with no figure
/// (reading, or on one account), only replaced. Hidden balances carry no total.
@MainActor @Observable final class MoveMenuFigures {
    static let shared = MoveMenuFigures()
    var home: WidgetWalletHome? = WidgetWallet.published()
}

/// One key of a bar: Home's five verbs, and Earn's Deposit and Withdraw. Round
/// where the bar ends, nearly square at a seam.
struct MoveBarKey: View {
    /// The gap between two keys of one bar.
    static let seam: CGFloat = 2
    private static let tall: CGFloat = 52
    static let joint: CGFloat = 6

    let word: String
    /// Nil where the word stands alone: a key that names a page, not a verb.
    let glyph: String?
    /// The held card's colour; nil is white.
    var ink: Color? = nil
    /// It stays down: what it opened is showing.
    var on = false
    /// Nothing to do yet: grey, and it does not answer.
    var waits = false
    let first: Bool
    let last: Bool
    let act: () -> Void
    @ScaledMetric(relativeTo: .subheadline) private var glyphLine: CGFloat = 20

    static func corners(first: Bool, last: Bool, end round: CGFloat = DS.Radius.card) -> RectangleCornerRadii {
        let start = first ? round : joint, end = last ? round : joint
        return .init(topLeading: start, bottomLeading: start, bottomTrailing: end, topTrailing: end)
    }

    var body: some View {
        Button(action: act) {
            VStack(spacing: 1) {
                if let glyph {
                    Image(systemName: glyph).dsGlyph(.subhead)
                        .foregroundStyle(ink ?? DS.textPrimary)
                        // One height for all, so the words stand on one line.
                        .frame(height: glyphLine)
                        .accessibilityHidden(true)
                }
                Text(verbatim: word)
                    .dsText(.label15).fontWeight(.semibold)
                    .foregroundStyle(waits ? DS.textSecondary : DS.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, DS.Space.s1)
            .frame(maxWidth: .infinity, minHeight: Self.tall)
        }
        .buttonStyle(PressBar(corners: Self.corners(first: first, last: last), on: on))
        .disabled(waits)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
