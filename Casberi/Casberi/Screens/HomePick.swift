import SwiftUI

/// **OPEN A CARD AND THE KEYS TAKE IT, IN EVERY VIEW.** A tap opens a card in
/// place, and that is picking it: a token on All, a private place, a network
/// of Safe's. The glyph on each key that can start from it turns its colour,
/// and that key's page opens there. Closed, the keys are white again. A key
/// that cannot start from it stays white, so the colour never promises what
/// the key does not do; Linked is other apps' money and "8 more" several tokens, so
/// they colour nothing. The hold is a menu of the same verbs on every row, as
/// it is on any list: it picked a card for the keys once, which few would find.
@MainActor @Observable final class HomePick {
    static let shared = HomePick()

    struct Token {
        /// The card's id on Home (`HoldingsAssets.Asset.id`).
        let id: String
        let symbol: String
        /// What of it your account can spend; nil where none is there.
        let spend: Spend?
        /// Where it sits, most first.
        let entries: [HoldingsAssets.Entry]
    }

    struct Spend {
        let parts: [WalletPortfolio.Part]
        let account: String
        /// Where most of it is: what Send and Swap start on.
        let network: YourAccountOp.Network
    }

    /// What a key's page starts from: a sentence begun, or a place's own page.
    enum Start {
        case sentence(MoveSentence.Draft)
        case page(WalletHolding.Verb)
    }

    /// The last token opened; it counts only while it stands open.
    private var opened: Token?

    private init() {}

    /// The token as something to move, from your account or from the private
    /// places that hold it; nil where Move can spend neither (a watched
    /// wallet's, an exchange's).
    static func token(_ asset: HoldingsAssets.Asset, _ position: WalletPortfolio.Position?) -> Token? {
        guard MoveMenu.ready else { return nil }
        let spend: Spend? = position.flatMap { p in
            guard let account = YourAccountDemo.shownAddress,
                  let send = MoveSentence.holdingDraft(.send, symbol: p.symbol, parts: p.parts, account: account) else { return nil }
            return Spend(parts: p.parts, account: account, network: send.network)
        }
        guard spend != nil || !pages(asset.entries).isEmpty else { return nil }
        return Token(id: asset.id, symbol: asset.symbol, spend: spend, entries: asset.entries)
    }

    /// The pages of the private places a token sits in, the place with most of
    /// it first: what its rows under Private offer. A token held nowhere else
    /// has these alone.
    static func pages(_ entries: [HoldingsAssets.Entry]) -> [WalletHolding.Verb] {
        var out: [WalletHolding.Verb] = []
        for entry in entries where entry.privately && entry.counted {
            for page in pages(entry.symbol, in: entry.placeID) where !out.contains(page) { out.append(page) }
        }
        return out
    }

    private static func pages(_ symbol: String, in place: String) -> [WalletHolding.Verb] {
        switch place {
        case FeedScreen.homePoolsPlace:
            guard let held = PrivateMoneyStore.shared.rows.first(where: { $0.kind == .held && $0.symbol == symbol }) else { return [] }
            return PoolsSwap.offers(symbol, chainId: held.chainId) ? [.privateSend, .poolsSwap(symbol: symbol)] : [.privateSend]
        case FeedScreen.homeRailgunPlace:
            guard let held = RailgunHoldings.shared.spendableShown.first(where: { $0.symbol == symbol }) else { return [] }
            return [.railgunSend(contract: held.contract), .railgunSwap(contract: held.contract)]
        case FeedScreen.homeAztecPlace:
            return AztecAccountStore.shared.privateHeld.contains { $0.name == symbol } ? [.aztecSend] : []
        case FeedScreen.homeTacitPlace:
            let reading = TacitAccount.shared.reading
            if let farm = reading?.farmed?.first(where: { TacitFarms.name($0.pair) == symbol }) { return [.tacitFarmWithdraw(lpAsset: farm.lpAsset)] }
            if let share = TacitTide.shared.held.first(where: { $0.name == symbol }) { return [.tideWithdraw(slot: share.slot)] }
            var out: [WalletHolding.Verb] = symbol == "TAC" && (reading?.privateTAC ?? 0) > 0 ? [.tacitSend] : []
            if TacitStarfish.shared.held.contains(where: { $0.symbol == symbol }), StarfishSwap.offers(symbol) { out.append(.starfishSwap(symbol: symbol)) }
            return out
        default: return []
        }
    }

    /// The key a place's page answers to: what earns is under Earn.
    private static func key(_ page: WalletHolding.Verb) -> MoveMenu.Verb? {
        switch page {
        case .privateSend, .railgunSend, .aztecSend, .tacitSend: .send
        case .poolsSwap, .railgunSwap, .starfishSwap: .swap
        case .tacitFarmWithdraw, .tideWithdraw: .earn
        default: nil
        }
    }

    /// The token that stands open; nil leaves the keys as they are at rest.
    func opens(_ next: Token?) {
        if next != nil { MoveWarm.start() }
        opened = next
    }

    /// The token open under All. None while Receive is down, whose cards are
    /// your addresses.
    var token: Token? {
        guard !HomeReceive.shared.on, let opened, HoldingsFold.shared.openToken == opened.id else { return nil }
        return opened
    }

    /// The place open under Private or Public.
    private var place: String? {
        guard !HomeReceive.shared.on, MoveMenu.ready else { return nil }
        return HoldingsFold.shared.openPlace
    }

    /// Its card's colour, for a glyph.
    var ink: Color? {
        if let token { return HomePlaceBand.glyph(token.symbol) }
        return place.map(HomePlaceBand.glyph(place:))
    }

    /// What VoiceOver says a key starts from.
    var name: String {
        if let token { return token.symbol }
        switch place {
        case FeedScreen.homePoolsPlace: return "Privacy Pools"
        case FeedScreen.homeRailgunPlace: return "Railgun"
        case FeedScreen.homeAztecPlace: return "Aztec"
        case FeedScreen.homeTacitPlace: return TacitAccount.name
        default: return Self.network(place)?.name ?? ""
        }
    }

    /// nil where the key cannot start from what is open.
    func start(_ verb: MoveMenu.Verb) -> Start? {
        if let token {
            if let spend = token.spend { return Self.draft(verb, token.symbol, spend).map(Start.sentence) }
            return Self.pages(token.entries).first { Self.key($0) == verb }.map(Start.page)
        }
        guard let place else { return nil }
        if let net = Self.network(place) { return Self.draft(verb, on: net).map(Start.sentence) }
        return Self.page(verb, in: place).map(Start.page)
    }

    private static func draft(_ verb: MoveMenu.Verb, _ symbol: String, _ spend: Spend) -> MoveSentence.Draft? {
        switch verb {
        case .send: MoveSentence.holdingDraft(.send, symbol: symbol, parts: spend.parts, account: spend.account)
        case .swap: MoveSentence.holdingDraft(.swap, symbol: symbol, parts: spend.parts, account: spend.account)
        case .buy: MoveSentence.buyDraft(symbol, near: spend.network)
        // The token is said, so Earn answers for it: Make it earn, where each
        // place says what this token earns. Deposit's list could only say a
        // range across every token a place takes.
        case .earn: MoveSentence.earnAskDraft(symbol: symbol, parts: spend.parts, account: spend.account)
            ?? MoveSentence.earnDraft(symbol, near: spend.network)
        case .receive: nil
        }
    }

    /// The network a card under Safe names, by the id its parts carry.
    private static func network(_ place: String?) -> YourAccountOp.Network? {
        guard let place else { return nil }
        return YourAccountOp.networks.first { !$0.isTest && YourAccountOp.appName($0)?.lowercased() == place }
    }

    /// The network said, the token left open: it is never chosen for you.
    /// Buy and Earn ask for a token first, so a network starts neither.
    private static func draft(_ verb: MoveMenu.Verb, on net: YourAccountOp.Network) -> MoveSentence.Draft? {
        switch verb {
        case .send: MoveSentence.networkDraft(.send, on: net)
        case .swap: YourAccountSwap.supported(net) ? MoveSentence.networkDraft(.swap, on: net) : nil
        case .buy, .earn, .receive: nil
        }
    }

    /// A private place's own page for the verb, as its rows' menus open it,
    /// while something there can move.
    private static func page(_ verb: MoveMenu.Verb, in place: String) -> WalletHolding.Verb? {
        guard verb == .send || verb == .swap else { return nil }
        let sends = verb == .send
        switch place {
        case FeedScreen.homePoolsPlace:
            let held = PrivateMoneyStore.shared.rows.filter { $0.kind == .held }
            if sends { return held.isEmpty ? nil : .privateSend }
            return held.first { PoolsSwap.offers($0.symbol, chainId: $0.chainId) }.map { .poolsSwap(symbol: $0.symbol) }
        case FeedScreen.homeRailgunPlace:
            guard let most = RailgunHoldings.shared.spendableShown.first else { return nil }
            return sends ? .railgunSend(contract: most.contract) : .railgunSwap(contract: most.contract)
        case FeedScreen.homeAztecPlace:
            return sends && !AztecAccountStore.shared.privateHeld.isEmpty ? .aztecSend : nil
        case FeedScreen.homeTacitPlace:
            if sends { return (TacitAccount.shared.reading?.privateTAC ?? 0) > 0 ? .tacitSend : nil }
            return TacitStarfish.shared.held.first { StarfishSwap.offers($0.symbol) }.map { .starfishSwap(symbol: $0.symbol) }
        default: return nil
        }
    }

    /// Make private, with the token answered.
    var privateDraft: MoveSentence.Draft? {
        token.flatMap { t in t.spend.flatMap { MoveSentence.anyPrivateDraft(symbol: t.symbol, parts: $0.parts, account: $0.account) } }
    }

    /// Make it earn, with the token answered.
    var earnDraft: MoveSentence.Draft? {
        token.flatMap { t in t.spend.flatMap { MoveSentence.earnAskDraft(symbol: t.symbol, parts: $0.parts, account: $0.account) } }
    }
}

/// **MAKE IT PRIVATE,** under the keys while a token is picked that a private
/// place takes, and Make it earn beside it while a place pays on the token:
/// the two are offered together wherever a token is said. Not at rest, where
/// they would be more acts on a screen that is your money. Its own view, so a
/// pick never redraws Home.
struct HomePickPrivate: View {
    @Environment(ShellChrome.self) private var chrome

    var body: some View {
        let hides = HomePick.shared.privateDraft != nil
        let earns = HomePick.shared.earnDraft != nil
        if hides || earns {
            HStack(spacing: DS.Space.s6) {
                if hides {
                    HomePrivateVerb {
                        guard let draft = HomePick.shared.privateDraft else { return }
                        MoveGrow.shared.open(.send, chrome, draft: draft)
                    }
                }
                if earns {
                    HomePrivateVerb(word: MakePrivateChat.earnTitle) {
                        guard let draft = HomePick.shared.earnDraft else { return }
                        MoveGrow.shared.open(.send, chrome, draft: draft)
                    }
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
