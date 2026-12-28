import SwiftUI

/// **HOLD A CARD AND THE KEYS TAKE IT.** The glyph on each key that can start
/// from the token turns its colour, and the card stands up out of the stack, so
/// it says which one you hold. The others stay as they are. That key's page then opens
/// with the token already chosen. A key that cannot (Receive, or Earn for a
/// token nothing takes) stays white, so the colour never promises what the
/// key does not do. It took the place of a menu over the card, which hid Send
/// and Swap a second time under the keys that say them.
@MainActor @Observable final class HomeHeld {
    static let shared = HomeHeld()

    struct Token {
        /// The card's id on Home (`HoldingsAssets.Asset.id`).
        let id: String
        let symbol: String
        let parts: [WalletPortfolio.Part]
        let account: String
        /// Where most of it is: what Send and Swap start on.
        let network: YourAccountOp.Network
    }

    private(set) var token: Token?
    /// The finger that held a card is still on it: its lift is not a tap.
    @ObservationIgnored private(set) var underFinger = false

    private init() {}

    /// The card as something to hold; nil where Move cannot spend it (a watched
    /// wallet's, an exchange's), which keeps its menu.
    static func token(_ id: String, _ position: WalletPortfolio.Position) -> Token? {
        guard MoveMenu.ready, let account = YourAccountDemo.shownAddress,
              let send = MoveSentence.holdingDraft(.send, symbol: position.symbol, parts: position.parts, account: account)
        else { return nil }
        return Token(id: id, symbol: position.symbol, parts: position.parts, account: account, network: send.network)
    }

    func touched() { underFinger = false }

    /// The finger is up. The row's own tap may land just after, so the card
    /// still counts as held for a moment.
    func lifted() {
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            touched()
        }
    }

    /// Held again, the card is let go.
    func hold(_ next: Token) {
        underFinger = true
        DSHaptic.selection()
        MoveWarm.start()
        withAnimation(DS.Motion.standard) { token = token?.id == next.id ? nil : next }
    }

    func letGo() {
        guard token != nil else { return }
        withAnimation(DS.Motion.standard) { token = nil }
    }

    /// Whether a tap on this card was the end of a hold, or lets the card go:
    /// either way it opens nothing.
    func takesTap(_ id: String) -> Bool {
        if underFinger { underFinger = false; return true }
        guard token?.id == id else { return false }
        letGo()
        return true
    }

    /// What a key's page starts from; nil where it cannot start from the token.
    func draft(_ verb: MoveMenu.Verb) -> MoveSentence.Draft? {
        guard let token else { return nil }
        switch verb {
        case .send: return MoveSentence.holdingDraft(.send, symbol: token.symbol, parts: token.parts, account: token.account)
        case .swap: return MoveSentence.holdingDraft(.swap, symbol: token.symbol, parts: token.parts, account: token.account)
        case .buy: return MoveSentence.buyDraft(token.symbol, near: token.network)
        case .earn: return MoveSentence.earnDraft(token.symbol, near: token.network)
        case .receive: return nil
        }
    }

    /// Make private, with the token answered: from Ethereum where some of it is
    /// there, else from where most of it is. nil where no private place takes it.
    func privateDraft() -> MoveSentence.Draft? { token.flatMap(Self.privateDraft) }

    static func privateDraft(_ token: Token) -> MoveSentence.Draft? {
        if let straight = MoveSentence.privateDraft(symbol: token.symbol, parts: token.parts, account: token.account) { return straight }
        guard MoveSentence.takesPrivately(token.symbol.uppercased()),
              var d = MoveSentence.holdingDraft(.send, symbol: token.symbol, parts: token.parts, account: token.account) else { return nil }
        d.privateOnly = true
        return d
    }
}

/// A token's card that can be held. The hold runs beside the row's own tap and
/// the list's scroll, and takes neither from them.
struct HomeHoldable: ViewModifier {
    let token: HomeHeld.Token
    @Environment(ShellChrome.self) private var chrome

    func body(content: Content) -> some View {
        content
            .gesture(HomeHoldPress(token: token))
            // A hold is not something VoiceOver finds: the two verbs are said.
            .accessibilityAction(named: Text("Send \(token.symbol)")) { open(.send) }
            .accessibilityAction(named: Text("Swap \(token.symbol)")) { open(.swap) }
            .accessibilityAction(named: Text("Make private")) {
                if let draft = HomeHeld.privateDraft(token) { MoveGrow.shared.open(.send, chrome, draft: draft) }
            }
            #if DEBUG
            // `-homeHold <symbol>`: that card is held, six seconds in.
            .task {
                guard UserDefaults.standard.string(forKey: "homeHold")?.uppercased() == token.id else { return }
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled, HomeHeld.shared.token == nil else { return }
                HomeHeld.shared.hold(token)
                HomeHeld.shared.touched()
            }
            #endif
    }

    private func open(_ verb: MoveMenu.Verb) {
        let sentence: MoveSentence.Verb = verb == .swap ? .swap : .send
        MoveGrow.shared.open(verb, chrome, draft: MoveSentence.holdingDraft(sentence, symbol: token.symbol, parts: token.parts, account: token.account))
    }
}

/// **MAKE IT PRIVATE,** under the keys while a card is held that a private place
/// takes. Not at rest, where it would be a sixth act on a screen that is your
/// money. Its own view, so a hold never redraws Home.
struct HomeHeldPrivate: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        if HomeHeld.shared.privateDraft() != nil {
            HStack(spacing: 0) {
                HomePrivateVerb {
                    guard let draft = HomeHeld.shared.privateDraft() else { return }
                    MoveGrow.shared.open(.send, chrome, draft: draft)
                    HomeHeld.shared.letGo()
                }
                Spacer(minLength: 0)
            }
            // Under the cards' marks, as Receive's is.
            .padding(.leading, HomeThread.lead)
            .homePlaceCards()
            .transition(.opacity)
        }
    }
}

/// The held card stands a little out of the stack. Its own view, so a hold
/// redraws the cards' places and never Home.
struct HomeHeldLift: ViewModifier {
    let id: String
    private static let rise: CGFloat = 7

    func body(content: Content) -> some View {
        content.offset(y: HomeHeld.shared.token?.id == id ? -Self.rise : 0)
    }
}

/// The hold, UIKit's: SwiftUI's own long press on a row took the scroll of
/// every swipe that began on a card.
private struct HomeHoldPress: UIGestureRecognizerRepresentable {
    let token: HomeHeld.Token

    /// It runs beside the row's button, which has the touch from the first
    /// moment, and the list's scroll.
    final class Beside: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Beside { Beside() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.35
        press.delegate = context.coordinator
        return press
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began: HomeHeld.shared.hold(token)
        case .ended, .cancelled, .failed: HomeHeld.shared.lifted()
        default: break
        }
    }
}
