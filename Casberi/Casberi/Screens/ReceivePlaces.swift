import SwiftUI

/// **WHERE YOU CAN BE PAID.** Every address Receive gives, read off the
/// places themselves: which there are on this phone, what each takes and who
/// can pay it (`ReceiveAsk.Door`), and the address itself. The cards
/// (`ReceiveCards`) and the two lists (`ReceivePickList`) ask the same facts,
/// so nothing is offered that no address would take.
@MainActor
enum ReceivePlaces {
    /// The air over Receive's own page, so its first card stands where Home's
    /// and Move's do (measured against Home).
    static let seat: CGFloat = 159

    typealias Place = (id: String, doors: [ReceiveAsk.Door])

    /// The private places this phone can be paid at, in Home's order: by what
    /// they hold, then the ones Home does not list, A–Z.
    static var privately: [Place] {
        let aztec = AztecProver.isAvailable ? AztecAccountStore.shared.shown.address : nil
        // The demo has no private balance on Ethereum, yet it shows the
        // place it would have; its Copy says the demo acts later.
        let poolsRow = PrivateMove.freshAvailable || DemoMode.isActive
        let here = [aztec != nil ? "aztec" : nil, poolsRow ? "pools" : nil,
                    RailgunPocket.available ? "railgun" : nil, TacitAccount.shared.reading != nil ? "tacit" : nil].compactMap { $0 }
        let listed = FeedScreen.privatePlaces.map(\.id).filter(here.contains)
        return (listed + here.filter { !listed.contains($0) }).flatMap(addresses)
            .filter { $0 != "railgunOpen" || poolsRow }
            .map { (id: $0, doors: doors($0)) }.filter { !$0.doors.isEmpty }
    }

    /// Tacit and Railgun give two that are paid in different ways, told apart
    /// wherever one is given: one any wallet can pay, then the one only their
    /// own wallets can.
    private static func addresses(_ place: String) -> [String] {
        switch place {
        case "tacit": ["tacit", "tacitID"]
        case "railgun": ["railgunOpen", "railgun"]
        default: [place]
        }
    }

    /// A private place's logo.
    static func mark(_ id: String) -> String { id == "pools" ? "brand-privacy-pools" : "brand-" + home(id) }

    /// The place an address belongs to.
    static func home(_ id: String) -> String {
        switch id {
        case "tacitID": "tacit"
        case "railgunOpen": "railgun"
        default: id
        }
    }

    /// The same with your public account last: what the two lists offer.
    static func all(publicOn networks: [String]? = nil) -> [Place] {
        privately + [(id: "public", doors: [.public.on(networks ?? publicNetworks)])]
    }

    static var publicNetworks: [String] { YourAccountOp.networks.filter { !$0.isTest }.map(\.name) }

    /// The tokens held in the private places, for the token list's lead.
    static var heldPrivately: [String] {
        PrivateMoneyStore.shared.rows.filter { $0.kind == .held }.map(\.symbol)
            + RailgunHoldings.shared.shown.map(\.symbol)
            + AztecAccountStore.shared.privateHeld.map(\.name)
    }

    // MARK: - The addresses

    /// Every address a place gives out, as what it takes and who can pay it.
    /// Only the ones it gives now, so nothing is offered that it would not.
    static func doors(_ id: String) -> [ReceiveAsk.Door] {
        switch id {
        case "aztec": return [.aztec]
        case "pools": return ReceivePools.doors
        case "railgunOpen": return ReceivePools.railgunDoors
        case "railgun": return [.railgun]
        case "tacit": return tacitDoors.filter(\.anyWallet)
        case "tacitID": return tacitDoors.filter { !$0.anyWallet }
        default: return []
        }
    }

    private static var tacitDoors: [ReceiveAsk.Door] {
        guard let tacit = TacitAccount.shared.reading else { return [] }
        // Your Tacit ID stands for the two only Tacit pays, once read.
        var doors: [ReceiveAsk.Door] = tacit.tacitAddress != nil ? [.tacitID]
            : (tacit.chainAddress ?? "").isEmpty ? [.tacitETH] : [.tacit, .tacitETH]
        // ETH sent to the pool's address is new money in Tacit's first
        // pool, so it is given to no one while the pool takes none.
        if !tacit.receive.isEmpty, TacitFirstPool.takesDeposits {
            doors.append(.tacitDeposit.on([tacit.receiveNetwork].compactMap { $0 }.filter { !$0.isEmpty }))
        }
        if TacitStarfish.shared.reading != nil { doors.append(.starfish) }
        if makesAddresses {
            let made = TacitStarfish.order.filter { self.made($0) != nil }
            if !made.isEmpty { doors.append(.starfishOpen(made, made: true)) }
            doors.append(.starfishOpen(TacitStarfish.order.filter { !made.contains($0) }))
        }
        return doors
    }

    /// Tacit makes an address any wallet can pay: your co-signer's keys do.
    private static var makesAddresses: Bool {
        !YourAccountFacts.coSigners.isEmpty || DemoMode.isActive && TacitStarfish.shared.shows
    }

    /// The one it made for this token that nothing has reached yet: given
    /// again, never made twice. Not one tied to your co-signer for Tacit's
    /// rewards, which was chosen for that.
    private static func made(_ symbol: String) -> TacitStarfish.Move? {
        let mine = YourAccountFacts.coSigners.first?.lowercased()
        return TacitStarfish.shared.moves.last {
            $0.kind == .paidIn && $0.symbol == symbol && $0.coSigner == mine && $0.ready == nil && $0.finishedAt == nil
                && $0.rewards != true && $0.box != nil && $0.n != nil && !StarfishSwap.isBox($0.n)
        }
    }

    /// The address behind a place's door. Nil where it could not be read.
    /// Railgun's is read from its engine, which takes a moment from cold.
    static func address(_ id: String, _ door: ReceiveAsk.Door, token: String?, account: String?) async -> String? {
        if DemoMode.isActive { return ReceiveDemo.address(id, account) }
        switch id {
        case "aztec": return AztecAccountStore.shared.shown.address
        case "pools": return FreshReceive.shared.unusedCurrent()?.address
        // The same one-time address: the token decides where it goes in.
        case "railgunOpen": return await address("pools", door, token: token, account: account)
        case "railgun": return try? await RailgunPocket.privateAddress()
        case "tacit", "tacitID":
            guard let tacit = TacitAccount.shared.reading else { return nil }
            if door.anyWallet, let again = token.flatMap(made) {
                StarfishReceive.shared.givenAgain(again)
                return again.box
            }
            let address: String? = switch door.from {
            case .starfish: TacitStarfish.shared.reading?.address
            // The ID's two lanes: TAC on Tacit's own chain, ETH in its pool.
            case .tacit: tacit.tacitAddress ?? (door.takes == ReceiveAsk.Door.tacitETH.takes ? tacit.address : tacit.chainAddress)
            case .anyWallet: door.takes.has("ETH") && TacitFirstPool.takesDeposits ? tacit.receive : nil
            case .aztec, .railgun: nil
            }
            return address.flatMap { $0.isEmpty ? nil : $0 }
        default: return account
        }
    }

    // MARK: - What is true of them now

    static var terms: ReceiveWords.Terms {
        ReceiveWords.Terms(pools: .current, railgunLeast: RailgunRouting.floorUSD,
                           gasCovered: gasCovered,
                           tacitLeast: Dictionary(uniqueKeysWithValues: TacitStarfish.order.map { ($0, StarfishReceive.least($0)) }))
    }

    /// Private ETH that can top a one-time address up for its gas on
    /// Ethereum (`FreshReceive`), where alone the app pays it. The demo holds
    /// some.
    private static var gasCovered: Bool {
        guard !DemoMode.isActive else { return true }
        let held = PrivateMoneyStore.shared.spendable(chainId: FreshTx.homeChain)
        return (Decimal(string: held) ?? 0) >= Decimal(string: "0.001")!
    }
}

/// The demo's private addresses: no one's, and nothing is opened.
enum ReceiveDemo {
    static func address(_ id: String, _ account: String?) -> String? {
        switch id {
        case "railgun": "0zk1qyqrw8a5h9mc0tk3n6fz2l4s7vxj9uq8e5pd3rjkm6g2wa0tyz4h7cxs9ld3unv8kq2fe6mrx5pa4w0jg7t3yhs9cvz2lm8dq6rkue0xan5tw3pfy8hg4jv7f3a"
        case "public": account
        default: "0x0000000000000000000000000000000000005f15"
        }
    }
}

/// Where Privacy Pools' one-time address is watched: Base, Ethereum and
/// Robinhood on Ethereum's home chain, else its one network.
enum ReceivePools {
    /// Whether the pools stand on Ethereum's home chain as a release build
    /// serves them. The demo is a real account's picture, so a DEBUG build's
    /// Sepolia never names itself there.
    private static var onHome: Bool {
        let net = PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork)
        return net?.chainId == FreshTx.homeChain || net == nil || DemoMode.isActive
    }

    /// What a one-time address moves in, and where (`FreshTx.homeOrigins`):
    /// USDC on Ethereum and Base, USDG on Robinhood, ETH on all three. Never
    /// one list of tokens and one of networks: that read as any token on any,
    /// and USDG sent on Base is never moved in.
    static var doors: [ReceiveAsk.Door] {
        guard onHome else { return [.open(["ETH"], on: [PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork)?.name ?? ""])] }
        return [.open(["ETH", "USDC"], on: ["Ethereum", "Base"]), .open(["ETH", "USDG"], on: ["Robinhood"])]
    }

    /// The tokens the same address moves into Railgun, not the pool: how an
    /// ordinary wallet pays you there. Said of Railgun, since under Privacy
    /// Pools it hid that anyone can, and named the wrong place.
    static var railgunDoors: [ReceiveAsk.Door] {
        onHome ? [.open(FreshTx.railgunTokens.map(\.symbol), on: ["Ethereum"])] : []
    }
}

/// The balance at the head of a page of Move's, drawn as Home draws its own
/// (`HomeArrivalBalance`), so nothing moves as a page opens. Not a button
/// here: Home's hides your balances.
struct MoveHomeBalance: View {
    let usd: Double?
    /// Your whole balance: Home sizes every view's figure by it, so a side
    /// is drawn at the size the whole is.
    var whole: Double? = nil

    private func sized(_ words: String) -> some View {
        DSMoneyText(words: words, style: .price104).lineLimit(1).minimumScaleFactor(0.35)
            .frame(maxHeight: HomeArrivalBalance.tallest)
    }

    var body: some View {
        let words = usd.map { WalletValue.exactMoney($0) } ?? BalancePrivacy.mask
        HStack(alignment: .top, spacing: DS.Space.s2) {
            sized(String(WalletValue.exactMoney(max(whole ?? 0, usd ?? 0)).map { $0.isNumber ? "0" : $0 }))
                .hidden()
                .overlay(alignment: .leading) {
                    sized(words)
                        .foregroundStyle(DS.balanceInk)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .clipped()
                .padding(.vertical, -DS.Space.s3 - DS.Space.s1)
            // Nothing stands beside it, as on Home (owner, 2026-12-23).
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
