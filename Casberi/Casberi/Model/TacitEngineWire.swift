import Foundation

/// WHAT CROSSES BETWEEN THE APP AND THE TACIT ENGINE.
///
/// The engine is Tacit's own standalone private-ETH wallet in a hidden web
/// view (`TacitEngine`), opened view-only. Swift calls one function,
/// `casberiEngine.call(method, paramsJSON)`, and gets the same envelope the
/// Privacy Pools engine answers with (`PrivacyEngineWire.decode`). Big numbers
/// travel as 0x-hex strings. The key goes in once, at `open`; nothing that
/// comes back is a secret.
///
/// Pure (Foundation only).
enum TacitEngineWire {

    enum Method: String, CaseIterable {
        case info, open, read, chain, defi, close
        case bitcoinAddress, bitcoinTac, bitcoinTokenNames
        case farms, farmed, warm
        case farmClaim, farmRelease, farmTakeOut, farmQuote
        case farmJoinQuote, farmJoinStart, farmJoinSent, farmJoinStopped, farmJoinStatus
        case swapQuote, swapStart, swapSent, swapStopped
        case shieldQuote, shieldProve, shieldHand, shieldOffer, shieldStatus, shieldAgain
        case outQuote, outProve, outHand, owed
        case payQuote, payProve, payCheck
        case starfishRead, starfishHeldDeposits, starfishTime, starfishAddress
        case starfishDepositStart, starfishDepositGo, starfishDepositSent, starfishDepositCancel
        case starfishExitStart, starfishExitGo, starfishExitSeen, starfishForceCall
    case starfishGiftLink, starfishGiftState, starfishGiftBack
        case starfishTerms, starfishReclaimCall, starfishMoveState, starfishMoveComplete, starfishBox, starfishMoveDry
        case tideRead, tideJoinStart, tideJoinGo, tideJoinSent, tideLeaveStart, tideLeaveGo, tideCancel
        case tideExitHand, tideExitState, tideReclaimCall
        case tideInboxState, tideInboxBox, tideInboxStart, tideInboxGo, tideInboxSend, tideInboxCancel
        case starfishCombineStart, starfishReceiveState, starfishReceiveBox, starfishReceiveFinish, starfishReceiveSend
        case starfishSwapQuote, starfishSwapStart, starfishSwapGo, starfishSwapState, starfishSwapBack, starfishSwapRecover
        case starfishExitPost, starfishOutState, starfishOutBack, starfishSwapAhead
    }

    typealias Failure = PrivacyEngineWire.Failure

    struct Empty: Codable, Equatable {}

    // MARK: - Requests

    struct Open: Encodable {
        /// 32 bytes, 0x-hex: the Tacit identity key (`TacitPocket.key`).
        let key: String
        let networks: [TacitNetwork]
    }

    struct Read: Encodable {
        let chainId: Int
    }

    struct Chain: Encodable {
        let rpcUrl: String
        let blocks: String
        let leader: String
        /// Where the last scan stopped, and the notes it found: the scan
        /// tries only what came after, and asks again whether these are spent.
        var from: Int = 0
        var known: [KeptNote] = []
        /// At most this many notes this call, 0 for all: the phone keeps
        /// each stretch (`TacitPocket.chain`).
        var upTo: Int = 0
    }

    /// One note of yours on the Tacit chain, as a scan found it: its place in
    /// the chain's list, its shares, its secret and its leaf, 0x-hex. Kept on
    /// this phone only (`TacitChainScan`), never sent but back to the engine.
    struct KeptNote: Codable, Equatable {
        let index: Int
        let value: String
        let s: String
        let leaf: String
    }

    /// Starfish, Tacit's second chain: the root its account is made from, and
    /// the Ethereum nodes to read (two must agree; your own is read alone).
    struct Starfish: Encodable {
        let root: String
        let nodes: [String]
    }

    /// A Starfish deposit of ETH from your account: `units` in 1e-8 of a
    /// token, 0x-hex; `owner` pays and takes a refund.
    /// Take out: an exit to your own account (`starfishExitStart`).
    struct StarfishExit: Encodable {
        let root: String
        let nodes: [String]
        let asset: Int
        let units: String
        let to: String
        /// Paid to a new claim link instead of `to`.
        var gift = false
        /// Taken out as another token, and the most Tacit's relay may ask
        /// to trade it (the base units of what leaves).
        var out: StarfishOutToken? = nil
        var maxBounty: String? = nil
        /// The most Starfish's fee may be for it, in value units.
        var maxFee: String? = nil
    }

    /// The token a take-out is received as: its contract on Ethereum.
    struct StarfishOutToken: Codable, Equatable {
        let token: String
        let symbol: String
        let decimals: Int
    }

    /// A take-out as another token, asked after with no key. `have`: what
    /// its one-time address still holds of the token that left. `relay`:
    /// ran, returned, or what it is doing; nil when it could not be asked.
    struct StarfishOutState: Decodable, Equatable {
        let have: String
        let late: Bool
        let relay: String?
    }

    /// How many deposits Tacit's relay holds ahead for a swap, by side.
    struct StarfishSwapAheadAsk: Encodable {
        let root: String
        let nodes: [String]
        let record: String
        let maxTip: String
        let maxTipBack: String
    }

    struct StarfishSwapAhead: Decodable, Equatable {
        let to: Int
        let back: Int
    }

    struct StarfishExitQuote: Decodable, Equatable {
        let amount: String
        let fee: String
        let arrives: String
        /// The claim link's number under these keys.
        var gift: Int? = nil
        /// As another token: what it buys about now and at the least (that
        /// token's base units), the relay's fee (base units of what leaves),
        /// its one-time address and when its time runs out.
        var gets: String? = nil
        var floor: String? = nil
        var bounty: String? = nil
        var escrow: String? = nil
        var deadline: Double? = nil
    }

    /// One claim link, by its number: the link, what it holds, taken back.
    struct StarfishGiftAsk: Encodable {
        let root: String
        let nodes: [String]
        let index: Int
        let asset: Int
    }

    struct StarfishGiftLink: Decodable, Equatable { let url: String }

    struct StarfishGiftHeld: Decodable, Equatable {
        let have: String
        let coming: String
    }

    struct StarfishPosted: Decodable, Equatable {
        let id: String
        /// The proven spend, 0x-hex, kept until it lands (`starfishForceCall`).
        var payload: String? = nil
        /// Starfish's leader did not answer: proved, and nobody took it.
        var silent: Bool? = nil
        /// The claim link it paid, handed over once and never kept.
        var link: String? = nil
        /// A take-out as another token, proved and not yet sent: its terms,
        /// kept before `starfishExitPost` lets it go.
        var record: String? = nil
    }

    struct StarfishForceAsk: Encodable {
        let nodes: [String]
        let payload: String
    }

    struct StarfishDeposit: Encodable {
        let root: String
        let nodes: [String]
        let owner: String
        let units: String
        /// 1 ETH; 2 TAC, 3 DAI, 4 wstETH are bought with ETH in the same
        /// transaction (Tacit's `eth-swap`), unless `own`: TAC you
        /// hold, or DAI, yours once the same operation's swap has run
        /// (`StarfishStables`).
        let asset: Int
        var own = false
    }

    /// What a deposit no block took in needs to come back (the landing
    /// contract's `reclaim`): public, as the deposit's transaction was.
    struct StarfishReclaim: Codable, Equatable {
        let asset: String
        let shares: String
        let amount: String
        let body: String
        let refund: String
    }

    /// The keys and the account a lost deposit would come back to.
    struct StarfishHeldAsk: Encodable {
        let root: String
        let nodes: [String]
        let owner: String
    }

    /// Deposits Starfish's contract still holds for you, read from Ethereum.
    struct StarfishHeld: Decodable, Equatable {
        struct Deposit: Decodable, Equatable {
            let asset: Int
            /// Seconds, Ethereum's clock.
            let madeAt: Double
            let reclaim: StarfishReclaim
        }
        let held: [Deposit]
    }

    struct StarfishReclaimAsk: Encodable { let reclaim: StarfishReclaim }

    /// One call for your account to send: to, data.
    struct StarfishCall: Decodable, Equatable {
        let to: String
        let data: String
    }

    /// What Starfish takes in now, read with no key: each token's room under
    /// its cap and its deposit fee, 1e-8 of the token, 0x-hex.
    struct StarfishTerms: Decodable, Equatable {
        struct Asset: Decodable, Equatable {
            let asset: Int
            let room: String
            let fee: String
            let spendFee: String
            /// A share's worth in the token, 1e-18 (0x-hex); nil while the
            /// pool has no shares.
            let price: String?
        }
        let seconds: Int
        let assets: [Asset]
    }

    /// TAC from Tacit's first chain: the next box, the boxes holding TAC to
    /// finish (TAC's base units, 1e-18, 0x-hex), Starfish's TAC room (1e-8)
    /// and the relay's tip (1e-18), nil when the relay is not answering.
    struct StarfishMoveState: Decodable, Equatable {
        struct Box: Decodable, Equatable {
            let n: Int
            let address: String
            var held: String? = nil
            /// `starfishReceiveState`: tied to the co-signer for rewards.
            var rewards: Bool? = nil
        }
        let next: Box
        let waiting: [Box]
        let room: String
        let tip: String?
    }

    struct StarfishMoveAsk: Encodable {
        let root: String
        let nodes: [String]
        let n: Int
        let maxTip: String
        let maxFee: String?
    }

    struct StarfishMoved: Decodable, Equatable { let hash: String }

    struct StarfishBoxAsk: Encodable {
        let nodes: [String]
        let address: String
    }

    /// What a box holds, TAC's base units, and whether it is worth finishing.
    struct StarfishBox: Decodable, Equatable {
        let held: String
        let ready: Bool
        /// `starfishReceiveBox`: something was completed there once.
        var created: Bool? = nil
    }

    /// The two largest pieces of a token made one: what the new piece is
    /// and the fee, 1e-8 of the token; `parts` is how many there are now.
    struct StarfishCombineAsk: Encodable {
        let root: String
        let nodes: [String]
        let asset: Int
    }

    struct StarfishCombineQuote: Decodable, Equatable {
        let amount: String
        let fee: String
        let parts: Int
    }

    /// An Ethereum address any wallet can pay, for one token: the one to
    /// give, those holding a payment (`held` in 1e-18, as `StarfishMoveState`),
    /// the room under Starfish's cap (1e-8) and the relay's tip (1e-18).
    struct StarfishReceiveAsk: Encodable {
        let root: String
        let nodes: [String]
        let asset: Int
        let rewards: Bool
        /// Swap addresses this phone knows of, looked at beside them.
        let also: [Int]
    }

    // MARK: A swap inside Starfish (`StarfishSwap`)

    struct StarfishSwapAsk: Encodable {
        let nodes: [String]
        let from: Int
        let to: Int
        let units: String
    }

    /// Uniswap's price and its floor for the token bought, and the relay's
    /// fees: to run it (`bounty`) and to bring in what comes (`tip`, or
    /// `tipBack` for the token that left). 1e-18, 0x-hex.
    struct StarfishSwapQuote: Decodable, Equatable {
        let gets: String
        let floor: String
        let thin: Bool
        let small: Bool
        let bounty: String
        let tip: String
        let tipBack: String
        /// Tacit's relay brings what was bought into Starfish itself.
        var brings: Bool? = nil
    }

    struct StarfishSwapStart: Encodable {
        let root: String
        let nodes: [String]
        let from: Int
        let to: Int
        let units: String
        /// What the page showed: less bought, or more taken, stops it.
        let least: String
        let maxFee: String
        let maxBounty: String
        let next: Int?
    }

    /// A swap's terms, kept before anything leaves: `record` is what the
    /// engine needs to follow it, or send it back, with no key.
    struct StarfishSwapTerms: Codable, Equatable {
        let escrow: String
        let n: Int
        let from: Int
        let to: Int
        let toBox: String
        let fromBox: String
        let deadline: Double
        let amount: String
        let gets: String
        let record: String
    }

    struct StarfishSwapPosted: Decodable, Equatable {
        let id: String
        let silent: Bool
    }

    struct StarfishSwapStateAsk: Encodable {
        let nodes: [String]
        let record: String
    }

    /// `stage`: waiting, ready, arrived, returned, late or done.
    struct StarfishSwapState: Decodable, Equatable {
        let stage: String
        let got: String
        let back: String
        let relay: String?
        /// Which of its two addresses was emptied into Starfish: to, back.
        var came: String? = nil
    }

    struct StarfishSwapBackAsk: Encodable { let record: String }

    /// Found from the keys alone: swaps on their way, and tokens waiting at
    /// a swap's address.
    struct StarfishSwapsFound: Decodable, Equatable {
        struct Box: Decodable, Equatable {
            let n: Int
            let asset: Int
            let address: String
            let held: String
        }
        let swaps: [StarfishSwapTerms]
        let boxes: [Box]
    }

    struct StarfishReceiveBoxAsk: Encodable {
        let nodes: [String]
        let asset: Int
        let address: String
    }

    struct StarfishReceiveFinishAsk: Encodable {
        let root: String
        let nodes: [String]
        let asset: Int
        let n: Int
        let maxTip: String
        let maxFee: String
    }

    /// Proved and not yet with the relay: the deposit's id at Starfish's
    /// leader, and what brings it back if no block takes it.
    struct StarfishReceived: Decodable, Equatable {
        let id: String
        let reclaim: StarfishReclaim
    }

    /// False only when the relay, or Ethereum, said no.
    struct StarfishReceiveSent: Decodable, Equatable {
        let sent: Bool
    }

    /// The move walked with nothing sent (DEBUG probe): the next box and
    /// what it holds (1e-18), the boxes used, Starfish's TAC room (1e-8),
    /// the relay's tip (1e-18) and address, Starfish's fee (1e-8), and a
    /// completion of the next box proved and stopped at its proof.
    struct StarfishMoveDry: Decodable, Equatable {
        struct Box: Decodable, Equatable {
            let n: Int
            let address: String
            let held: String
            let created: Bool
        }
        let next: Box
        let used: Int
        let room: String
        let tip: String
        let relay: String
        let fee: String?
        let kind: String?
        let proveMs: Int
        let bytes: Int
        let limit: Int
        let scanMs: Int
        let refused: Int
    }

    struct StarfishMoveDryAsk: Encodable {
        let root: String
        let nodes: [String]
        let units: Int?
    }

    /// The deposit's hash once your account sent it, or why it did not go.
    // The Tide Pool (`src/tide.js`): the same keys, Tacit's pool of pairs.
    struct TideReadAsk: Encodable { let root: String; let nodes: [String]; let owner: String? }
    struct TideJoinAsk: Encodable { let root: String; let nodes: [String]; let owner: String; let slot: Int; let wei: String }
    struct TideLeaveAsk: Encodable { let root: String; let nodes: [String]; let owner: String; let slot: Int; let percent: Int; let k: Int }
    struct TideHandAsk: Encodable { let slot: Int; let terms: TideTerms }
    struct TideStateAsk: Encodable { let nodes: [String]; let slot: Int; let box: String; let terms: TideTerms; let from: String }
    struct TideReclaimAsk: Encodable { let nodes: [String]; let reclaim: StarfishReclaim }

    /// A withdrawal's terms, whose hash is its box's address: the box pays by
    /// these and nothing else, so they are kept until it has paid.
    struct TideTerms: Codable, Equatable {
        let kind: Int
        let recipient: String
        let minOut: String
        let deadline: String
        let salt: String
        let tip: String
        let settler: String
    }
    struct TideReading: Decodable, Equatable {
        /// `units` in the pool's own 1e-8, `worth` the ETH the pool would
        /// pay for them (wei), 0x-hex.
        struct Share: Decodable, Equatable { let slot: Int; let units: String; let worth: String }
        struct Waiting: Decodable, Equatable { let slot: Int; let madeAt: Double; let reclaim: StarfishReclaim }
        let held: [Share]
        /// Deposits of yours no block took; nil when it could not be told.
        let waiting: [Waiting]?
        let ms: Int
    }
    /// What `wei` of ETH becomes: units, and what they are worth in ETH.
    struct TideJoinQuote: Decodable, Equatable { let units: String; let worth: String; let wei: String }
    /// A withdrawal stopped at its fee: about what arrives and the least, wei.
    struct TideLeaveQuote: Decodable, Equatable {
        let slot: Int
        let box: String
        let terms: TideTerms
        let least: String
        let about: String
        let units: String
        let deadline: Double
        /// All was asked and one spend carries only part.
        let partial: Bool
    }
    struct TideHanded: Decodable, Equatable { let state: String; let hash: String? }
    struct TideExitState: Decodable, Equatable {
        /// What the box holds, 0x-hex; zero before it is paid and once it pays.
        let held: String
        /// Your own account could settle it now.
        let can: Bool
        let to: String
        let data: String
    }
    struct TideInboxAsk: Encodable { let root: String; let nodes: [String]; let slot: Int }
    struct TideInboxBoxAsk: Encodable { let nodes: [String]; let slot: Int; let address: String }
    struct TideInboxStartAsk: Encodable { let root: String; let nodes: [String]; let slot: Int; let n: Int; let maxTip: String }
    /// A pool's addresses: the first never paid, and those holding money, by
    /// the ETH it is worth. `tip` is the relay's now, `tipMost` the ceiling
    /// handed back to it, in the pool's own token.
    struct TideInbox: Decodable, Equatable {
        struct Box: Decodable, Equatable {
            let n: Int
            let address: String
            var held: String? = nil
            var small: Bool? = nil
        }
        let next: Box
        let waiting: [Box]
        let tip: String?
        let tipMost: String?
    }
    /// One address finished, stopped before its proof, all in ETH.
    struct TideInboxQuote: Decodable, Equatable { let held: String; let worth: String; let tip: String; let fee: String }
    struct TideReclaimCall: Decodable, Equatable { let to: String; let data: String; let held: Bool; let madeAt: Double }

    struct StarfishSent: Encodable {
        let hash: String?
        let error: String?
    }

    // MARK: - Answers

    /// What the deposit buys and Tacit's fee for it, both 1e-8 of ETH, 0x-hex.
    struct StarfishQuote: Decodable, Equatable {
        let amount: String
        let fee: String
        /// Paying with ETH for another token: the most it may cost, wei.
        var payMax: String? = nil
    }

    /// The one transaction a deposit needs: wei, 0x-hex.
    struct StarfishTx: Decodable, Equatable {
        let to: String
        let data: String
        let value: String
        /// The spend's id at Starfish's leader, and what a reclaim needs.
        var id: String? = nil
        var reclaim: StarfishReclaim? = nil
        /// About what sending it costs in gas, wei (`starfishForceCall`).
        var network: String? = nil
    }

    /// The account's whole `tacit2:` address and its short form.
    struct StarfishAddress: Decodable, Equatable {
        let address: String
        let short: String
    }

    /// What a Starfish account holds, each asset in 1e-8 of a token.
    struct StarfishReading: Decodable, Equatable {
        struct Coin: Decodable, Equatable { let symbol: String; let units: String; var earned: String? = nil }
        let held: [Coin]
        let ms: Int
    }

    /// One Starfish proof, made and thrown away: how long, and the memory.
    struct StarfishTime: Decodable, Equatable {
        let proveMs: Int
        let memory: Int
        let bytes: Int
    }

    struct Info: Decodable, Equatable {
        let pool: String
        let router: String
        let chains: [Int]
    }

    struct OpenedNetwork: Decodable, Equatable {
        let chainId: Int
        /// The Tacit address others pay privately: the same on every network.
        let address: String
        /// The plain address anyone can pay; what lands is swept into the pool.
        let receive: String
        let ms: Int
    }

    struct Opened: Decodable, Equatable {
        let address: String?
        let networks: [OpenedNetwork]
    }

    struct Reading: Decodable, Equatable {
        let chainId: Int
        /// Wei, 0x-hex: what your notes on this network add up to.
        let balance: String
        /// Wei, 0x-hex: paid to your receive address and not yet in the pool.
        let waiting: String
        /// Wei, 0x-hex: what the whole pool holds on this network; nil when
        /// the node did not say.
        let pool: String?
        let notes: Int
        /// How much of the pool was read: its entries, and the block read to.
        let leaves: Int
        let block: Int
        let behind: Int
        let ms: Int
    }

    /// Your private TAC on the Tacit chain: notes that are SHARES of one pool.
    struct ChainReading: Decodable, Equatable {
        /// 0x-hex, 8 decimals: your unspent notes' shares, added up.
        let shares: String
        /// 0x-hex, 8 decimals: what those shares are worth in TAC at the
        /// pool's rate, read from the chain's contract.
        let worth: String
        let notes: Int
        let spent: Int
        /// How many of the chain's notes were tried.
        let leaves: Int
        /// 0x-hex, 8 decimals: the pool's TAC and its shares; their ratio is
        /// what one share is worth, and it only rises.
        let pool: String
        let allShares: String
        /// The key's record names another chain address: a PQ ID, whose notes
        /// are under a passkey's root this phone does not hold.
        let elsewhere: Bool
        let ms: Int
        /// The next entry a scan should try, and your unspent notes.
        let next: Int
        let kept: [KeptNote]
        /// False when the call stopped at `upTo` with notes left to try; nil
        /// from a page built before stretches, which always scans to the end.
        var done: Bool? = nil
        /// Your Tacit chain address (`tc1…`): what a sender of private TAC pays.
        let chainAddress: String
        /// Your whole Tacit address (`tacit1…`), as Tacit's page shows it:
        /// what a payment link names. Nil from a page built before it.
        var tacitAddress: String? = nil
    }

    // MARK: - Making TAC private

    struct ShieldAsk: Encodable {
        let rpcUrl: String
        let blocks: String
        let leader: String
        /// TAC, 8 decimals, 0x-hex.
        let units: String
        /// A proof alone: the leader's fee you were shown, the most it takes.
        var fee: String? = nil
    }

    /// Back to public: `to` an Ethereum address, `units` TAC
    /// at 8 decimals, 0x-hex; a quote reads with `to` empty. `fee` as `ShieldAsk`'s.
    struct OutAsk: Encodable {
        let rpcUrl: String
        let blocks: String
        let leader: String
        let to: String
        let units: String
        var fee: String? = nil
    }

    struct OutQuote: Decodable, Equatable {
        /// The chain's fee, 8 decimals.
        let fee: String
        /// What the pool's holders keep of it, 8 decimals.
        let holders: String
        /// The most that can go back now, 8 decimals; nil before the
        /// account is open, when only the fee can be read.
        let most: String?
        /// Notes merged before it can go, and their fee (8 decimals): a
        /// spend proves two notes at most. Nil when none are needed.
        var merge: Merge? = nil

        struct Merge: Decodable, Equatable {
            let steps: Int
            let fee: String
        }
    }

    struct OutProved: Decodable, Equatable {
        let proveMs: Int
    }

    struct OwedAsk: Encodable {
        let rpcUrl: String
        let blocks: String
        let leader: String
        let address: String
    }

    struct Owed: Decodable, Equatable {
        /// TAC wei (18 decimals), 0x-hex.
        let wei: String
    }

    struct ShieldQuote: Decodable, Equatable {
        /// The chain's fee, in its 8-decimal units, taken from the shares.
        let fee: String
        /// What lands, in TAC (8 decimals).
        let arrives: String
        /// The most one deposit may be, in TAC (8 decimals); nil for none.
        let cap: String?
        /// The leader's fee for sweeping the permit, in TAC wei (18 decimals).
        let sweepFee: String
    }

    struct Deposit: Codable, Equatable {
        let shares: String
        let amount: String
        let cx: String
        let cy: String
        let body: String
    }

    struct ShieldProved: Decodable, Equatable {
        /// What the permit lets take the TAC: the deposit's inbox.
        let inbox: String
        /// The return path: a deposit the chain does not take goes back to
        /// Tacit's DeFi pool under your key, at this commitment.
        let back: String
        let index: Int
        /// The permit's deadline, seconds since 1970.
        let deadline: Int
        /// The permit's value, TAC wei: the amount and the leader's fee.
        let value: String
        let sweepFee: String
        let fee: String
        let shares: String
        let units: String
        let proveMs: Int
        let deposit: Deposit
    }

    struct ShieldHand: Encodable {
        let owner: String
        let v: Int
        let r: String
        let s: String
    }

    struct ShieldHanded: Decodable, Equatable {
        let id: String
        /// The handed deposit as the chain client keeps it, to hand again.
        let kept: String
    }

    struct ShieldStatusAsk: Encodable {
        let leader: String
        let id: String
    }

    struct ShieldAgainAsk: Encodable {
        let leader: String
        let kept: String
    }

    struct ShieldAgain: Decodable, Equatable {
        let landed: Bool
    }

    struct ShieldStatus: Decodable, Equatable {
        let ok: Bool
        let http: Int
        let status: String?
        let error: String?
        let height: Int?

        /// Refused only for now: one that paid more took its place, or the
        /// queue was full. Tacit's own wallet hands such a spend over again
        /// (its `EVICTED`), so it is not one that never left.
        var evicted: Bool {
            status == "refused" && error?.range(of: "took its place|mempool is full", options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    struct BitcoinAddress: Decodable, Equatable { let address: String }

    /// What a public explorer says the key's Bitcoin address holds, as the
    /// explorer's own JSON text, and the node the attested digest is read at.
    struct BitcoinTacAsk: Encodable {
        let rpcUrl: String
        let utxos: String
        let txs: String
    }

    /// TAC held on Bitcoin, read only. `units` (0x-hex, 8 decimals) counts
    /// only notes the key opens that Tacit's Ethereum-attested set holds;
    /// `unverified` is what the key opens that the set does not hold, never
    /// counted; `unread` is notes the set holds that this read cannot open.
    struct BitcoinTac: Decodable, Equatable {
        let units: String
        let notes: Int
        let unverified: String
        let unverifiedNotes: Int
        let unread: Int
        /// False when the set could not be checked against Ethereum: then
        /// nothing was counted, and the read is not a reading.
        let attested: Bool
        /// Bitcoin (0x-hex sats) in confirmed outputs that carry no note.
        let sats: String
        /// Every other Tacit token held, by the same checks, with where
        /// Tacit says it was made (believed only once it hashes to the id).
        let others: [BitcoinToken]
        /// Tokens held whose making Tacit could not point to: not shown.
        let unnamed: Int
    }

    struct BitcoinToken: Codable, Equatable {
        let asset: String
        let units: String
        let notes: Int
        let etchTxid: String
        let etchVout: Int
    }

    /// The transactions that made the tokens, as the explorer's JSON text.
    struct BitcoinNamesAsk: Encodable {
        let tokens: [BitcoinToken]
        let txs: String
    }

    /// A token's name and decimals, read from the transaction that made it.
    struct BitcoinNames: Decodable, Equatable {
        struct Name: Decodable, Equatable { let asset: String; let ticker: String; let decimals: Int }
        let names: [Name]
    }

    /// Your private TAC in Tacit's DeFi pool, its private pool on Ethereum.
    struct DefiReading: Decodable, Equatable {
        /// 0x-hex, 8 decimals: your unspent cTAC.
        let worth: String
        let notes: Int
        let leaves: Int
        /// False when the library stopped before reading every note.
        let whole: Bool
        let errors: [String]
        let passes: Int
        let ms: Int
        /// Everything the pool holds for you, by asset: what a
        /// farm you left paid back. Nil from a page built before it.
        let held: [Held]?
    }

    /// One asset Tacit's DeFi pool holds for you: its ticker, 0x-hex value in
    /// the pool's own units, and how many decimals those units carry.
    struct Held: Decodable, Equatable {
        let ticker: String
        let value: String
        let decimals: Int

        /// The amount in whole coins; nil for a value that is not 0x-hex.
        var amount: Double? {
            TacitEngineWire.number(value).map { $0 / pow(10, Double(decimals)) }
        }
    }

    /// The farm a leave step acts on, by its pool's LP-share asset id.
    struct FarmAsk: Encodable {
        let lpAsset: String
        /// The take-out alone: the shares just released, as `farmRelease`
        /// said them, and the relay's fee you were shown.
        var shares: String? = nil
        var fee: String? = nil
    }

    /// What taking a farm's shares out costs now: Tacit's relay fee, 0x-hex
    /// in `ticker`'s pool units of `decimals`.
    struct FarmQuote: Decodable, Equatable {
        let fee: String
        let ticker: String
        let decimals: Int
    }

    /// **ETH INTO A FARM (2026-12-08), Tacit's own zap.** What `wei` of ETH
    /// (0x-hex) from your account buys in the farm whose share is `lpAsset`,
    /// priced against the market from these figures (0 when unknown).
    struct FarmJoinAsk: Encodable {
        let rpcUrl: String
        let lpAsset: String
        let wei: String
        let from: String
        var tacEth: Double = 0
        var ethUsd: Double = 0
        var btcUsd: Double = 0
    }

    /// The zap's quote: the ETH it takes, the shares and network fee, all
    /// 0x-hex wei; `cost` what it gives up against the market (%), `off` how
    /// far the pool's price is from the market's (%), `ack` what Tacit asks
    /// first ("box" a tick, "type" the figure typed, nil nothing); `over` the
    /// account holds too little. `plan` false: the amount buys no share.
    struct FarmJoinQuote: Decodable, Equatable {
        let plan: Bool
        var value: String? = nil
        var shares: String? = nil
        var fee: String? = nil
        var over: Bool? = nil
        var cost: Double? = nil
        var off: Double? = nil
        var ack: String? = nil
        var checked: Bool? = nil
    }

    /// The one transaction the zap asks your account to send, to Tacit's
    /// router, with the proved share's settle in it.
    struct FarmJoinTx: Decodable, Equatable {
        let to: String
        let data: String
        let value: String
    }

    struct FarmJoinSent: Encodable { let hash: String }

    /// Where the zap stands (`step`: prepare, proving, check, confirm, sent,
    /// landed, bonding, done); `error` in Tacit's words when `said`; `share`
    /// when the ETH is already a private share a later bond farms; `kept`
    /// when a proof waits for another press of the same amount.
    struct FarmJoinStatus: Decodable, Equatable {
        struct Done: Decodable, Equatable { let hash: String; let bond: String? }
        let step: String?
        var hash: String? = nil
        var done: Done? = nil
        var error: String? = nil
        var said: Bool? = nil
        var share: Bool? = nil
        var stopped: Bool? = nil
        var kept: Bool? = nil
    }

    /// **ETH INTO PRIVATE TAC, USD OR BTC (2026-12-08), Swap's private
    /// choice.** What `wei` of ETH from your account buys of `to` (TAC, USD,
    /// BTC) in Tacit's DeFi pool, priced against these market figures.
    struct SwapAsk: Encodable {
        let rpcUrl: String
        let to: String
        let wei: String
        let from: String
        var tacEth: Double = 0
        var ethUsd: Double = 0
        var btcUsd: Double = 0
    }

    /// The pool's quote: `out` in the token's own units (a decimal string);
    /// the relay's tip, the network fee and what the account sends (ETH and
    /// tip), 0x-hex wei; `cost` what it gives up against the market (%),
    /// nil when no price could check it; `over` the account holds too little.
    struct SwapQuote: Decodable, Equatable {
        let out: String
        let tip: String
        let fee: String
        let value: String
        var over: Bool? = nil
        var checked: Bool? = nil
        var cost: Double? = nil
    }

    /// The one transaction: Tacit's router wraps the ETH and settles the
    /// proved swap; `out` what the proof pays.
    struct SwapTx: Decodable, Equatable {
        let to: String
        let data: String
        let value: String
        var out: String? = nil
    }

    /// A farm's claim: wTAC earned, 0x-hex value units, and
    /// whether there was a position at all.
    struct FarmClaimed: Decodable, Equatable {
        let claimed: String
        let position: Bool
        let tx: String?
    }

    /// A farm's shares released back as an LP-share note.
    struct FarmReleased: Decodable, Equatable {
        let shares: String
        let position: Bool
        let tx: String?
    }

    /// What taking a pool's shares out paid back, coin by coin; `found`
    /// false when no share of that pool was there to take out.
    struct FarmTakenOut: Decodable, Equatable {
        let out: [Held]
        let found: Bool
    }

    /// Tacit's farms as its farm program reads them. Every
    /// figure is 0x-hex: TAC per year and reserves in value units (8
    /// decimals), shares as the pool counts them.
    /// The pool's public Wrap logs read ahead, no key.
    struct Warmed: Decodable, Equatable { let ms: Int }

    struct Farms: Decodable, Equatable {
        struct Pool: Decodable, Equatable {
            let pair: String
            let lpAsset: String
            let perYear: String
            let staked: String
            let shares: String
            /// The pool's two assets by ticker; empty when Tacit names none.
            let a: String
            let b: String
            let reserveA: String
            let reserveB: String
            /// When its rewards end or ended, in Unix seconds; nil unread.
            let ends: Double?
        }
        let pools: [Pool]
        let ms: Int
    }

    /// Your farm positions: LP shares bonded, and TAC earned, unclaimed.
    struct Farmed: Decodable, Equatable {
        struct Position: Decodable, Equatable {
            let pair: String
            let lpAsset: String
            let shares: String
            /// 0x-hex value units (8 decimals) of TAC.
            let pending: String
            /// Every share of it is in no farm: yours, and earning nothing.
            var loose: Bool? = nil
        }
        let positions: [Position]
        let ms: Int
    }

    /// A 0x-hex whole number as a Double; nil for anything else.
    static func number(_ hex: String) -> Double? {
        guard hex.hasPrefix("0x"), hex.count > 2, hex.count <= 66 else { return nil }
        var n = 0.0
        for character in hex.dropFirst(2) {
            guard let digit = character.hexDigitValue else { return nil }
            n = n * 16 + Double(digit)
        }
        return n
    }

    /// 0x-hex chain units (8 decimals) as TAC; nil for anything else.
    static func tac(_ hex: String) -> Decimal? {
        eth(hex).map { $0 * pow(Decimal(10), 10) }
    }

    /// 0x-hex wei as a decimal amount of ETH; nil for anything else.
    static func eth(_ hex: String) -> Decimal? {
        guard hex.hasPrefix("0x"), hex.count > 2, hex.count <= 66 else { return nil }
        var wei = Decimal(0)
        for character in hex.dropFirst(2) {
            guard let digit = character.hexDigitValue else { return nil }
            wei = wei * 16 + Decimal(digit)
        }
        return wei / pow(Decimal(10), 18)
    }
}

/// One network Tacit's private-ETH pool stands on, and where the engine reads
/// it: the network's own node, and Tacit's history feed for that network. The
/// wallet keeps a page of the feed only if the tree it builds is one the pool
/// itself has held, so the feed is checked against the chain, never trusted.
///
/// Ethereum and Robinhood. Base is left out on purpose: its pool holds
/// 274,000 entries, and a first read of them took 190 s and 120 MB on a Mac
/// (measured 2026-11-20); these two take about 2 s and under 1 MB.
/// The Tacit chain, where private TAC is held: its contract on Ethereum and
/// Tacit's server for its notes (`TACIT_CHAIN` in Tacit's own
/// `dapp/tacit-chain-config.js`, read 2026-11-24).
enum TacitChain {
    static let blocks = "0x00000000000a9147ffd8d41d152d730ca5f84e6c"
    static let leader = "https://tacit-chain-leader.onrender.com"
}

/// **WHAT TACIT'S SERVERS MUST NOT SEE SIDE BY SIDE.** Requests to one host
/// share one Tor route, so the ask that names your Tacit key stood beside your
/// private sends. An ask for an address keeps a route of its own, and so does
/// each send, which its receipts are read on.
enum TacitRoute: Equatable {
    case address(String)
    case spend
    case receipt(String)

    /// Tacit's own servers: its chain's leader, and Starfish's and the Tide
    /// Pool's. Any other host keeps the route it has.
    static let hosts: Set<String> = ["tacit-chain-leader.onrender.com", "api.tacit.finance"]

    static func of(_ url: URL, method: String) -> TacitRoute? {
        let parts = url.path.split(separator: "/").map(String.init)
        guard let host = url.host?.lowercased(), hosts.contains(host), let last = parts.last else { return nil }
        if method == "POST", last == "spend" || last == "forced" { return .spend }
        if parts.count > 1, parts[parts.count - 2] == "receipt" { return .receipt(id(last)) }
        if parts.contains("address") { return .address(host + url.path) }
        return nil
    }

    /// A send's number, as the answer and the receipt's path both name it.
    static func id(_ raw: String) -> String {
        let s = raw.lowercased()
        return s.hasPrefix("0x") ? String(s.dropFirst(2)) : s
    }
}

struct TacitNetwork: Codable, Equatable, Identifiable {
    let chainId: Int
    let name: String
    let rpcUrl: String
    let relayUrl: String

    var id: Int { chainId }

    static let ethereum = TacitNetwork(chainId: 1, name: "Ethereum",
                                       rpcUrl: "https://rpc.mevblocker.io",
                                       relayUrl: "https://tacit-evm-pool-keeper.onrender.com/evm-pool/keeper")
    static let robinhood = TacitNetwork(chainId: 4663, name: "Robinhood",
                                        rpcUrl: "https://rpc.mainnet.chain.robinhood.com",
                                        relayUrl: "https://tacit-evm-pool-keeper-robinhood.onrender.com/evm-pool/keeper")

    static let all: [TacitNetwork] = [.ethereum, .robinhood]
}
