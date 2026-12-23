import SwiftUI
import SwiftData
import UIKit

/// **MOVE IS A SENTENCE YOU FILL IN (prd §1438)**, from the 2026-10-19 canvas
/// (user: "its still intimidating like a form"; "oooooh i like this").
///
///     Swap  Send  Receive
///     0.004 USDC
///     for ≈ 12.1 AERO
///     on Base.
///
/// The verbs stand on their own line, the picked one bright (§1438a); under
/// them every blank is a word: the amount, the token you spend, what you
/// want or who it goes to, the network. Tap a word and its choices open in the space under
/// the sentence — what you hold, Uniswap's list, your addresses — and typing only
/// narrows them; nothing slides over the page. One grey line says the rest:
/// the other unit (tap it to type in it), what you have, the fee.
///
/// The foot holds two words: the
/// verb, which signs, and **Add**, which keeps the sentence as a line at the
/// top and starts the next one in the same transaction — keeping what it is
/// for or who it is to, and the network, so three tokens for one, or several
/// tokens to one person, is Add and a number each time.
struct MoveSentence: View, Equatable {
    /// **THE PAGE OVER IT NEVER REDRAWS IT (user, 2026-12-01: "its
    /// jittery").** Measured: every redraw of `MoveScreen` re-evaluated
    /// this whole view, though what it is opened with (a verb, a private
    /// mode) only seeds its state. Its own state and what it observes
    /// redraw it, as before.
    nonisolated static func == (a: MoveSentence, b: MoveSentence) -> Bool {
        a.account == b.account && a.inTray == b.inTray && a.arrival == b.arrival && a.picksUpDraft == b.picksUpDraft
    }

    let account: String
    /// In `MoveTray` (prd §1442): the tray brings its own side padding and
    /// there is no tab bar to clear.
    var inTray = false

    /// The account was just brought to this phone (§1442j): the sentence
    /// opens on Receive and finishes itself, "Your account" turning into
    /// "Ready …3416", the verbs arriving. A made account has no arrival here:
    /// it ends on the walk's own Created page (prd §1501), and its line about
    /// what the first move activates went with it — the co-signer step says it.
    enum Arrival { case broughtHere }
    var arrival: Arrival?

    init(account: String, inTray: Bool = false, arrival: Arrival? = nil, opening: Verb? = nil,
         asked: Verb? = nil, privately: PrivateMove.Mode? = nil, lending: LendMove.Mode? = nil,
         aztecPrivately: AztecMove.Mode? = nil, railgunPrivately: RailgunMove.Opening? = nil,
         tacitOut: Bool = false, tacitIn: Bool = false, tacitFarm: String? = nil, poolsSwap: String? = nil) {
        self.account = account
        self.inTray = inTray
        self.arrival = arrival
        let mode = PrivateMove.available ? privately : nil
        // Holdings' Aztec placeholder opens Send onto your private account
        // on Aztec (prd §1718), as `privately` opens it onto Privacy Pools.
        let aztec = AztecProver.isAvailable && mode == nil ? aztecPrivately : nil
        // A Railgun row in Holdings opens Send onto taking it back (prd §1721).
        let railgun = RailgunPocket.available && mode == nil && aztec == nil ? railgunPrivately : nil
        let lends = AaveLend.on && lending != nil && mode == nil && aztec == nil && railgun == nil
        let opensTacit = tacitOut && mode == nil && aztec == nil && railgun == nil && !lends
        // A failed Make private's capsule opens its sheet again (prd §2005).
        let opensTacitIn = tacitIn && mode == nil && aztec == nil && railgun == nil && !lends && !opensTacit
        // A farm row in Holdings, or its capsule, opens Withdraw on it (prd §2006).
        let opensFarm = tacitFarm != nil && mode == nil && aztec == nil && railgun == nil && !lends && !opensTacit && !opensTacitIn
        // A private row's Swap in Holdings, or its capsule (2026-12-14).
        let opensPools = poolsSwap != nil && PoolsSwap.offers(poolsSwap ?? "") && mode == nil && aztec == nil && railgun == nil
            && !lends && !opensTacit && !opensTacitIn && !opensFarm
        _poolsSwapFrom = State(initialValue: opensPools ? poolsSwap : nil)
        _verb = State(initialValue: railgun?.swap == true || opensPools ? .swap : mode != nil || aztec != nil || railgun != nil || opensTacit || opensTacitIn ? .send : lends || opensFarm ? .lend : opening ?? asked ?? (arrival == nil ? .swap : .receive))
        // **THE MENU'S VERB IS THE FIRST FRAME (user, 2026-12-01: "when i tap
        // send in move, it pulls up swap for a second and or its jittery").**
        // The sentence was born on Swap and turned to the asked verb in
        // `onAppear`, a frame late and animated: Swap's page drew, then
        // crossfaded to Send's while the sheet was still rising. `asked`
        // only sets the first verb; `onAppear` still clears the ask and the
        // other page's draft, and `picksUpDraft` is as it was.
        _tacitOpen = State(initialValue: opensTacitIn)
        _lendMove = State(initialValue: LendMove(mode: lending ?? .lend, opens: lends))
        // A private TAC row's Send opens Tacit's own Send in Move.
        _tacitOutOpen = State(initialValue: opensTacit)
        _tacitFarm = State(initialValue: opensFarm ? tacitFarm : nil)
        _tacitFromEarn = State(initialValue: opensFarm)
        _fresh = State(initialValue: arrival != nil)
        _privateMode = State(initialValue: mode)
        _privateMove = State(initialValue: PrivateMove(mode: mode ?? .deposit))
        _aztecMode = State(initialValue: aztec)
        // A send still going, or failed, behind its sheet is the sentence
        // Move opens on (prd §1777).
        let aztecMove = (aztec == .send ? AztecMove.kept : nil) ?? AztecMove()
        aztecMove.mode = aztec ?? .deposit
        _aztecMove = State(initialValue: aztecMove)
        // A send to someone still going, or failed, behind its sheet is the
        // sentence Move opens on (prd §1806).
        // A send or a swap kept behind its sheet opens as it stands, its
        // reason and Try again included (prd §1806, §1885).
        // Only the kept send to THIS recipient (prd §1988): a failed send to
        // Ana never opens under a new send to Ben.
        let keptRailgun = railgun?.takeBack == true && railgun?.recipient != nil ? RailgunMove.kept(for: railgun?.recipient)
            : railgun?.swap == true && RailgunMove.kept?.mode == .swap ? RailgunMove.kept : nil
        let railgunMove = keptRailgun ?? RailgunMove()
        if keptRailgun == nil {
            railgunMove.mode = railgun?.swap == true ? .swap : railgun?.takeBack == true ? .takeBack : .deposit
            railgunMove.wanted = railgun?.contract
            railgunMove.recipient = railgun?.recipient
        }
        _railgunMove = State(initialValue: railgunMove)
        _railgunOpen = State(initialValue: railgun != nil)
        picksUpDraft = mode == nil && aztec == nil && railgun == nil && opening == nil && arrival == nil && !lends && !opensTacit && !opensTacitIn && !opensFarm && !opensPools
    }

    /// **LEND (prd §1674): a verb.** Picked, `MoveLendSentence` draws under
    /// these verbs over the account's sentence, which stays as it was.
    @State private var lendMove: LendMove

    /// **SEND, PRIVATELY (prd §1554): a recipient and a switch, never a
    /// verb.** "Your private balance" leads Send's recipients (`.deposit`);
    /// the Private switch under any other recipient sends from it (`.send`).
    /// Either draws `MovePrivateSentence` under these verbs, over the
    /// account's sentence, which stays as it was. Never remembered on.
    @State private var privateMode: PrivateMove.Mode?
    /// Your private balance on Aztec, in (`.deposit`) or from (`.send`): its
    /// own sentence, as 0xBow's is (prd §1700f items 11–14).
    @State private var aztecMode: AztecMove.Mode?
    @State private var aztecMove: AztecMove
    @State private var privateMove = PrivateMove()

    /// Receive's open private card (`ReceiveCard`); nil opens none. Public
    /// stands open always (owner, 2026-12-10).
    @State private var receiveFront: String?
    /// Your private balance on Ethereum for any token but ETH and USDC:
    /// Railgun's sentence, in or back (prd §1713, §1721).
    @State private var railgunOpen = false
    /// TAC into Tacit (prd §1976): Tacit's own Send, mounted over this one.
    @State private var tacitOpen = false
    /// Private TAC back to public (prd §1977): Tacit's other Send.
    @State private var tacitOutOpen = false
    /// Tacit's sheets opened from Earn (prd §2005): they wear Earn's title.
    @State private var tacitFromEarn = false
    /// An ETH farm's Deposit from Earn (2026-12-08): its share id and name.
    @State private var tacitFarmJoin: [String]? = nil
    /// **SEND TO A PAYMENT-APP HANDLE (prd §2034).** The handle picked in To:
    /// Peer's own Send, mounted over this one as Tacit's is.
    @State private var peerPick: PeerPick?
    /// An app tapped in To's row of apps: the field takes that app's handle.
    @State private var peerApp: PeerApp?
    /// Chip lines stand over the deck's body (`MoveChipLinesKey`): the
    /// receipt's words line up under them; under the pad, by their marks.
    @State private var chipLinesShown = false
    /// The apps Peer found the typed handle on, and the handle they answer.
    @State private var peerFound: (handle: String, apps: [PeerApp]) = ("", [])
    /// Withdraw from a Tacit farm (prd §2006), by its pool's LP-share id.
    @State private var tacitFarm: String?
    /// Swap's private choice picked (TAC, USD, BTC): its page is up.
    @State private var tacitSwapTo: String?
    /// The Privacy Pools token a swap inside the pool sells (2026-12-14).
    @State private var poolsSwapFrom: String?
    /// A Tacit address typed in To (prd §1982): the private send's recipient.
    @State private var tacitPayTo: String?
    /// Someone else's Ethereum address Tacit's page pays (2026-12-14); set
    /// where From picks Tacit, nil at every other door to the page.
    @State private var tacitElse: Recipient?
    /// .wei names whose owner published a Tacit address on them (prd §2031),
    /// by lowercased name: kept by name, so an old answer never stands for a
    /// different name in the field.
    @State private var tacitByName: [String: String] = [:]
    @State private var tacitAgainAmount: String?
    @State private var railgunMove: RailgunMove

    /// `recipient`: out to someone else through a broadcaster (prd §1721
    /// item 3); nil or your own account is taking it back.
    private func goRailgun(_ mode: RailgunMove.Mode, contract: String?, recipient: String? = nil) {
        if mode == .takeBack, recipient != nil, let kept = RailgunMove.kept(for: recipient) {
            // The one behind its sheet, as it stands (prd §1806), only when
            // it goes to this recipient (prd §1988).
            railgunMove = kept
            withAnimation(DS.Motion.standard) { open = nil; railgunOpen = true }
            DSHaptic.selection()
            return
        }
        // Never write a new recipient onto the kept move, which may still be proving.
        if railgunMove === RailgunMove.kept { railgunMove = RailgunMove() }
        railgunMove.mode = mode
        railgunMove.wanted = contract
        railgunMove.recipient = mode == .takeBack ? recipient : nil
        withAnimation(DS.Motion.standard) { open = nil; railgunOpen = true }
        DSHaptic.selection()
        Task { await railgunMove.read() }
    }

    /// Send from your private ETH to a new claim link.
    private func goPrivateLink() {
        privateMove.mode = .send
        do {
            try privateMove.payLink()
        } catch {
            chrome.flash(ClaimLinks.words(error), tone: .failure)
            return
        }
        withAnimation(DS.Motion.standard) { open = nil; privateMode = .send }
        DSHaptic.selection()
    }

    private func goPrivate(_ mode: PrivateMove.Mode) {
        privateMove.mode = mode
        // **A TAG GOES AS A TAG (prd §1874).** Its deposit address was handed
        // over as a plain address, where ETH could be picked and paid to an
        // address that takes dollars only. The private sentence asks for a
        // fresh one itself, in USDC; never a deposit address on Sepolia.
        if mode == .send, paysZkMoney {
            privateMove.pay(tag: privateMove.onEthereum ? ZkMoneyWire.tag(resolved?.name ?? "") : nil)
        } else {
            privateMove.pay(tag: nil, address: mode == .send ? resolved?.address : nil)
        }
        // Moving in, the token picked in Send is the one Privacy Pools takes
        // (2026-12-17: USDC picked opened on ETH).
        if mode == .deposit, let picked = with?.token.symbol.uppercased(),
           picked == "ETH" || PrivateMove.isDollar(picked), picked != privateMove.symbol {
            privateMove.pick("", of: picked)
        }
        withAnimation(DS.Motion.standard) { open = nil; privateMode = mode }
        DSHaptic.selection()
    }

    /// Into your private balance on Aztec, or from it to `recipient`.
    private func goAztec(_ mode: AztecMove.Mode, recipient: String? = nil) {
        if mode == .send, let kept = AztecMove.kept(for: recipient) {
            // The one behind its sheet, as it stands (prd §1777), only when
            // it goes to this recipient (prd §1988).
            aztecMove = kept
        } else {
            var fresh = false
            if aztecMove === AztecMove.kept { aztecMove = AztecMove(); fresh = true }
            aztecMove.mode = mode
            aztecMove.recipient = mode == .send ? recipient : nil
            if fresh { let m = aztecMove; Task { await m.read() } }
        }
        withAnimation(DS.Motion.standard) { open = nil; aztecMode = mode }
        DSHaptic.selection()
    }

    /// Still the arrival's sentence: until a verb is picked.
    @State private var fresh = false
    /// The beat has played: the past tense is said and the verbs are in.
    @State private var arrived = false
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    typealias Op = YourAccountOp
    typealias Chain = YourAccountChain
    typealias Tokens = YourAccountTokens

    /// `buy` is Bitrefill's gift cards, drawn **Spend**; `deposit` is a card
    /// buying crypto, drawn **Buy** (prd §1599: money in is Buy, money out
    /// is Spend). The cases keep their first names.
    enum Verb: CaseIterable { case swap, send, receive, buy, sweep, deposit, lend }
    enum Blank: Equatable { case verb, with, buy, to, network, destination, elsewhere, group, merchant, depositCoin, depositNetwork, when, until, from, amount, under }
    enum Field: Hashable { case amount, search, to, price }

    struct Recipient: Equatable {
        let address: String
        let name: String?
        /// A book entry this raw address imitates (address poisoning).
        let imitates: String?
    }

    @State private var verb: Verb = .swap
    @State private var network: Op.Network = Op.base
    /// The network is a blank too until it is picked (§1438c): the sentence
    /// starts "0 token for token on network." and the network comes first.
    @State private var networkPicked = false
    /// Opened by Make private: the page is its thread (`MakePrivateChat`)
    /// until a place is tapped, and again when its page is left.
    @State private var privateOnly = false
    /// The token the thread was answered with, by `chatTokens`' id.
    @State private var chatToken: String?
    /// What Send's Private rows answer once a token is picked: nil is
    /// Earns, as Make private's cards (`PrivatePlaceTopics`). Observed, not
    /// `@State`: To's list is drawn in a host this page's own state change
    /// did not redraw (the chip lit, the rows kept saying Earns).
    private var sendTopic: PrivatePlaces.Question? { PrivateCompare.shared.send }
    private var sendTopicBinding: Binding<PrivatePlaces.Question?> {
        Binding(get: { PrivateCompare.shared.send }, set: { PrivateCompare.shared.send = $0 })
    }
    /// **MAKE PRIVATE REMEMBERS ITS SWAP (owner, 2026-12-17).** A token on
    /// Base or Robinhood went to Swap, filled to the same token on Ethereum,
    /// and the plan was dropped there; this is the symbol the swap was for,
    /// so its receipt offers Make private once it lands.
    @State private var privateAfterSwap: String?
    /// The thread's rates are being asked for.
    @State private var chatRatesReading = false
    /// Every network has answered once: a choice of one can be told from a read still landing.
    @State private var readWhole = false
    /// A swap's "To" network is picked, by its own menu or by a token
    /// picked on it (prd §1794): nothing is picked for you.
    @State private var destinationPicked = false
    @State private var heldBy: [Int: [Tokens.Held]] = [:]
    /// The networks no node answered for: their empty list is unknown,
    /// never "nothing there".
    @State private var unread: Set<Int> = []
    /// **THE LAST READING AT ANY AGE, DATED (spec 2026-12-10 item 33).**
    /// When Move opened on a reading older than the warm-up's, when it was
    /// read and the networks still showing it; each leaves as it answers.
    @State private var olderReadingAt: Date?
    @State private var olderNetworks: Set<Int> = []
    @State private var olderReading = true
    /// The networks this phone can use the account on (§1442k); nil until
    /// read, and every network on the phone that made the account.
    @State private var reach: [Op.Network]?
    /// Uniswap's token list for each network, read at once (prd §1542).
    @State private var listedBy: [Int: [Tokens.Listed]] = [:]
    /// The list's matches for what is typed in For (prd §1542), per network:
    /// every network until one is picked (§1442a).
    @State private var found: [Int: [Tokens.Listed]] = [:]
    @State private var with: Tokens.Held?
    /// The To whose address named its network (`ChainAddress`): Send stays
    /// on that network.
    @State private var networkFromAddress: String?
    @State private var buy: Tokens.Listed?
    /// Where what Swap buys arrives, when that is another network (prd
    /// §1555): picked from "Get <token> on"; nil is the sending network.
    /// While it is set, `buy` is a token of that network (prd §1566).
    @State private var buyOn: Op.Network?
    /// A swap to another network that landed: its fill is read until it
    /// arrives (prd §1555).
    @State private var crossingWatch: YourAccountAcross.Crossing?
    /// Across's "about N seconds" for the move being watched, counted
    /// against on the receipt (prd §1586).
    @State private var crossingSeconds: Int?
    /// The receipt the watched move wrote: the count goes on that one only.
    @State private var crossingReceipt: UUID?
    /// **MAKE PRIVATE WAITS FOR THE MONEY (2026-12-17).** A swap Make private
    /// sent across to Ethereum lands on Base before its token reaches
    /// Ethereum; the offer is held here until the crossing is filled, so
    /// Make private never opens on a token that is not there yet.
    @State private var privateOnArrival: String?
    /// The address the receipt's "Name …a3f1" is naming, and the name typed.
    @State private var naming: String?
    @State private var nameDraft = ""
    /// The pairs priced once this visit: the first price lands with a tick.
    @State private var pricedPairs: Set<String> = []
    /// What the last quote bought (base units), kept while the next one is
    /// asked, so the figure dims in place and never blanks on a key
    /// (2026-12-08; it was kept and never drawn). Nothing signs against it:
    /// the foot waits for the price while it stands (`pricing`).
    @State private var staleBack: (id: String, units: String)?
    /// Who To held when it opened: opening it to look and closing it again
    /// gives them back (prd §1586).
    @State private var toBefore: (text: String, resolved: Recipient?)?
    /// To's Paste put the field's text there: once it resolves, the list
    /// closes on its own.
    @State private var pastedTo = false
    /// The clipboard looks like it holds a link (prd §1752): asked of the
    /// system as a pattern, never read, so nothing is taken before the tap.
    @State private var clipboardLink = false
    /// The last people this account sent to, newest first (prd §1752).
    @State private var recentTo: [String] = []
    @State private var people: [ToPerson] = []
    /// A name in To being asked of its resolver, or one none answered for:
    /// said under the sentence, never a grey word left to guess (prd §1586).
    enum Lookup: Equatable { case looking(String), missing(String), refused(String) }
    @State private var lookup: Lookup?
    /// **PAY A zk.money TAG (prd §1692).** The deposit addresses zk.money's
    /// resolver proved for a tag this visit, lowercased: each is single-use
    /// (a second payment to one is marked recoverable and never arrives), so
    /// one a kept or sent line took is `zkMoneyUsed`, and To asks for a
    /// fresh one (`zkMoneyFresh` re-runs `resolve`).
    @State private var zkMoneyDeposits: Set<String> = []
    @State private var zkMoneyUsed: Set<String> = []
    @State private var zkMoneyFresh = 0
    @State private var amount = ""
    /// Dollars first (§1442a, user: "user may want to say a dollar value
    /// before they choose token"): the amount can be typed before anything
    /// is picked, and the token it buys is worked out once one is.
    @State private var inDollars = true
    @State private var to = ""
    @State private var resolved: Recipient?
    @State private var malformed = false
    @State private var open: Blank?
    /// A pick just closed its list (prd §1782): the next row still to be
    /// filled opens by itself, once. A list closed by hand sets nothing.
    @State private var advances = false
    /// A row's menu is on screen (prd §1784).
    @State private var menuUp = false
    @State private var search = ""
    @State private var pasted: [Int: Tokens.Listed] = [:]
    @State private var items: [Chain.Item] = []
    /// Where the line being filled stands among the kept swaps (§1442g): a
    /// kept line tapped to edit takes its own place, not the bottom.
    @State private var slot = 0
    @State private var quote: YourAccountSwap.Quote?
    /// The `quoteKey` that `quote` answers: the preview goes at once on it.
    @State private var quotedFor = ""
    @State private var quoteNote: String?
    /// The swap a zk.money tag's payment makes first (prd §1768): what you
    /// send, into USDC, in the same transaction.
    @State private var tagSwap: YourAccountSwap.Quote?
    @State private var tagSwapNote: String?
    /// Whose words `quoteNote` is, drawn as its mark (§1442n), when they are
    /// a service's rather than the app's.
    @State private var quoteFrom: String?
    @State private var stage: Chain.Stage?
    /// Face ID, asked at the tap, has passed (prd §1687): the foot no longer
    /// says "Confirm with Face ID" once preparing is done.
    @State private var faceIDPassed = false
    /// Which send `faceIDPassed` is about: a Face ID answering late for a
    /// send that already ended never marks the next one.
    @State private var faceIDSend: UUID?
    /// Where this send's time is going, from the tap (prd §1602), and its
    /// requests (prd §1605).
    @State private var clock: MoveClock?
    @State private var trips: IngestSupport.TripLog?
    /// What a signed transaction became, said in the sentence's place (§1438b).
    @State private var receipt: Receipt?
    /// What the sentence says back for a moment — what is missing, what
    /// failed — in its own line, because a toast draws under the tray
    /// (§1442c). Cleared after a few seconds, or by the next one.
    struct Hint: Equatable {
        let text: String; let failure: Bool; var from: String? = nil
        let id = UUID()
    }
    @State private var hint: Hint?

    // MARK: - When (prd §1673)

    /// Swap's last word: Now, or a price CoW fills at. Nothing is signed
    /// until it is answered, and it is answered for one pair of tokens on
    /// one network (`whenFor`): another pair asks again.
    enum WhenPick: Equatable { case now, price }
    @State private var whenPick: WhenPick?
    @State private var whenFor = ""
    /// The price typed, in dollars, or the percent from today's when
    /// `priceInPercent` (the grey line's pink figure and the list's % | $
    /// trade them). Percent first, as the presets are (prd §1683).
    @State private var priceText = ""
    @State private var priceInPercent = true
    /// The priced token's dollars now, and the sold one's when neither is a
    /// dollar (the rate a price for the bought token is turned into).
    @State private var nowPrice: Double?
    @State private var sellDollars: Double?
    /// The order a receipt is following, until it fills, expires or is cancelled.
    @State private var orderShown: YourAccountOrders.Placed?
    /// How long the order waits to fill: a week unless "Until" is changed
    /// (prd §1673 item 5).
    @State private var orderSeconds: UInt32 = YourAccountOrder.defaultSeconds
    #if DEBUG || TESTS
    @State private var whenDraftPending: String?
    #endif

    // MARK: - Details (prd §1509)

    /// What signing the sentence would do now (`Chain.preview`), and the
    /// sentence it was read for: a preview of another sentence is never drawn.
    @State private var preview: Chain.Preview?
    @State private var previewFor = ""
    /// Details open under the grey line; Raw transaction, a page deeper.
    @State private var details = false
    /// Details folded under its chip at Ready (prd §1932).
    @State private var receiptDetails = false
    /// The pick's flight from its row into its chip (prd §1933).
    @Namespace private var flight
    /// Bumped as the amount goes over what there is: the chip shakes once.
    @State private var overShakes = 0
    /// Done: the receipt shrinking into Activity (prd §1935).
    @State private var folding = false
    /// The receipt's lines as they stood when the move was signed, so the
    /// page keeps them, flat, once it is done (prd §1932); and when.
    @State private var doneLines: [LedgerRow] = []
    @State private var doneAt: Date?
    /// The receipt's paper is out and stamped: what comes next shows under it.
    @State private var receiptPrinted = false
    @State private var rawOpen = false

    // MARK: - Warnings (prd §1509 item 2, §1513)

    @Environment(\.modelContext) private var context
    /// What `MoveChecks` found about the sentence's addresses and token, the
    /// sentence it was read for, and what Details says was checked.
    @State private var findings: [MoveWarnings.Finding] = []
    @State private var checkedWith: [String] = []
    @State private var findingsFor = ""

    // MARK: - Buy (prd §1473)

    /// Buy stands on the verbs' line only with an account on this phone —
    /// known from the first frame (one `UserDefaults` read), never after the
    /// balances load: Buy arriving a second late read as an error (user,
    /// 2026-10-24: "it takes a second or two before it does so it looks like
    /// an error").
    @State private var buyAvailable = BitrefillX402.available
    /// What a card buys on Buy (prd §1599).
    @State private var depositCoin: CardOnramp.Coin = .usdc
    @State private var buyGroup: BitrefillBuy.Group?
    @State private var buyProduct: BitrefillBuy.Product?
    /// Bitrefill's 25 most popular in the country, read once per visit.
    @State private var popular: [BitrefillBuy.Product] = []
    /// What searches found: a group's seed words, a typed word, a place's name.
    @State private var foundProducts: [BitrefillBuy.Product] = []
    @State private var buyReading = false
    /// Why the catalogue could not be read (the sign-in refused, the account
    /// not on Base, Bitrefill silent), drawn in the merchant list in place of
    /// "Nothing here yet", with Try again; nil once a read answers.
    @State private var buyFailure: String?
    /// The popular read in flight, so a category's seed searches wait on its
    /// sign-in instead of starting a second one.
    @State private var catalogueRead: Task<Void, Never>?
    /// The names Casberi already knows you pay: Spending's places,
    /// Subscriptions, what you bought here before.
    @State private var spendNames: [String] = []
    /// After the payment: Bitrefill delivering, said at the foot.
    @State private var delivering = false
    /// Before it: the swap into USDC on Base landing there (prd §1666).
    @State private var toppingUp = false

    // MARK: - Sweep (prd §1537)

    /// $1 or $5, round-ups' two steps.
    @State private var sweepUnder = DustSweep.under
    /// What on the network is swept and what stays, and why; nil until read.
    @State private var sweepPlan: DustSweep.Plan?
    /// The pools are pricing the plan's sweeps.
    @State private var sweepPricing = false
    /// The swaps Sweep signs, one per swept token, in the plan's order.
    @State private var sweepItems: [Chain.Item] = []
    /// What you took out of this sweep, by token id.
    @State private var sweepLeftOut: Set<String> = []

    private func say(_ text: String, failure: Bool = false, seconds: Double = 3, from: String? = nil) {
        let h = Hint(text: text, failure: failure, from: from)
        withAnimation(DS.Motion.standard) { hint = h }
        // A refusal is felt as well as read (prd §1586).
        if failure { DSHaptic.failure() }
        Task {
            // A door stays long enough to be taken.
            try? await Task.sleep(for: .seconds(seconds))
            if hint?.id == h.id { withAnimation(DS.Motion.standard) { hint = nil } }
        }
    }

    /// The marks a swap's lines wear, by the name the line says (prd §1675).
    /// Sushi has none here, so its line stands on its words.
    static let exchangeMarks: [String: String] = [
        "Uniswap": "brand-uniswap",
        "Aerodrome": "brand-aerodrome",
        "Across": "brand-across",
    ]

    /// A service's mark, in place of its name before its own words (§1442n):
    /// Relay's star on its white circle, as its credit draws it.
    @ViewBuilder static func mark(of service: String) -> some View {
        if service == "Bitrefill" {
            Image("brand-bitrefill")
                .resizable()
                .scaledToFill()
                .frame(width: 16, height: 16)
                .clipShape(Circle())
                .accessibilityLabel(Text(verbatim: service))
        } else if service == "Stripe" {
            Image("brand-stripe")
                .resizable()
                .scaledToFill()
                .frame(width: 16, height: 16)
                .clipShape(Circle())
                .accessibilityLabel(Text(verbatim: service))
        } else if service == "CoW Swap" {
            Image("brand-cowswap")
                .resizable()
                .scaledToFill()
                .frame(width: 16, height: 16)
                .clipShape(Circle())
                .accessibilityLabel(Text(verbatim: service))
        } else if let asset = exchangeMarks[service] {
            // The exchanges and Across, on the swap's own lines (prd §1675).
            Image(asset)
                .resizable()
                .scaledToFill()
                .frame(width: 16, height: 16)
                .clipShape(Circle())
                .accessibilityLabel(Text(verbatim: service))
        } else if service == "Relay" {
            Image("brand-relay")
                .resizable()
                .scaledToFit()
                .frame(width: 10, height: 10)
                .frame(width: 16, height: 16)
                .background(Circle().fill(.white))
                .accessibilityLabel(Text(verbatim: service))
        } else if let mark = ProtocolMark.mark(forVenue: service), let image = BrandMark.image(for: mark) {
            // Every other protocol whose mark ships (Aave, 0xBow, prd §1685).
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 16, height: 16)
                .clipShape(Circle())
                .accessibilityLabel(Text(verbatim: service))
        }
    }

    private func hintText(_ h: Hint) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                if let from = h.from { Self.mark(of: from) }
                Text(verbatim: h.text)
                    .dsText(.body20)
                    .foregroundStyle(h.failure ? DS.attentionInk : DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // At the column's left edge, never floated to a parent's middle: on
        // a ready Send the demo's words stood a third of the way in (walked
        // 2026-12-10).
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
    }

    /// Bumped to shake the To word once: an address that imitates a book entry.
    @State private var shake = 0
    /// The text fields' focus (To, a search, a price).
    @FocusState private var textFocus: Field?
    /// **THE AMOUNT IS TYPED ON MOVE'S OWN KEYS (prd §1897 item 4).** No field
    /// holds it, so its "focus" is the deck's keypad being up.
    @State private var keying = false
    /// One focus for the page: the keypad's for the amount, the system's for
    /// the rest. Setting it puts the other away.
    private var focus: Field? {
        get { keying ? .amount : textFocus }
        nonmutating set {
            keying = newValue == .amount
            textFocus = newValue == .amount ? nil : newValue
        }
    }

    /// The sentence in the past tense, and how it went.
    struct Receipt: Equatable {
        /// One line: its small word for the gutter, and its value.
        struct Line: Equatable {
            var glue: String?
            var text: String
            /// A second sentence starts here: its glue is its verb ("Then
            /// sent"), grey, on a line of its own (prd §1494).
            var starts = false
        }
        let past: String
        let lines: [Line]
        var detail: String
        var link: URL? = nil
        var linkName: String? = nil
        /// Said instead of "View on <name>" when the door is not an explorer.
        var linkTitle: String? = nil
        /// Addresses this landed send paid that have no name yet: the
        /// receipt offers to name each (prd §1586).
        var names: [String] = []
        /// The zk.money tags this send paid that are not yet a contact
        /// (prd §1767): each gets a Save row, as an unnamed address gets Name.
        var tags: [String] = []
        /// The TAC this swap bought: the receipt offers Make private (prd §2069).
        var tac: String? = nil
        /// The token a swap Make private started brought to Ethereum: the
        /// receipt offers Make private again, the token answered (2026-12-17).
        var makePrivate: String? = nil
        /// Which move this receipt is: two alike sentences are two receipts,
        /// and a watch writes only on its own.
        var id = UUID()
    }

    /// **"SWEPT 3 TOKENS FOR 0.0004 ETH ON BASE." (prd §1586).** A sweep's
    /// receipt counts what it took; the tokens are the list it just showed.
    static func swept(_ r: Receipt, count: Int) -> Receipt {
        // Not yet seen stays "Sent, not yet seen" (prd §1988): never "Swept"
        // over "Check before sending again".
        if r.past == String(localized: "Sent,") { return r }
        let back = r.lines.first { $0.glue == String(localized: "for") }
        let on = r.lines.last
        let n = count == 1 ? String(localized: "1 token") : String(localized: "\(count) tokens")
        return Receipt(past: String(localized: "Swept"),
                       lines: [Receipt.Line(glue: nil, text: n)] + [back, on].compactMap { $0 },
                       detail: r.detail, link: r.link, linkName: r.linkName, linkTitle: r.linkTitle)
    }

    /// What Round-ups did with this send, on its receipt (prd §1586, §1690):
    /// "+$0.40 to Round-ups · $6.60 of $10", the change waiting for the next
    /// send when it could not go with this one, and a move into your private
    /// balance. nil when there is nothing to say.
    static func roundUpWords(_ step: RoundUpsPot.Step, setAside: Bool, pot: String, target: String, moved: String?,
                             crossed: String? = nil, stayed: String? = nil) -> String? {
        var parts: [String] = []
        if step.change != "0" {
            let change = money(RoundUpsPot.dollars(step.change))
            // Moved with it, nothing is left to count toward the next move.
            parts.append(setAside && pot == "0" ? String(localized: "+\(change) to Round-ups") : setAside
                ? String(localized: "+\(change) to Round-ups · \(money(RoundUpsPot.dollars(pot))) of \(target)")
                : String(localized: "\(change) rounded up, to Round-ups with your next send"))
        }
        if let moved {
            parts.append(String(localized: "\(money(RoundUpsPot.dollars(moved))) of Round-ups moved to Privacy Pools"))
        } else if let crossed {
            parts.append(String(localized: "\(money(RoundUpsPot.dollars(crossed))) of Round-ups is on its way. Finish it in Needs you"))
        } else if let stayed {
            parts.append(stayed == RoundUpsPot.waitsForBase ? stayed : String(localized: "Round-ups did not move. \(stayed)"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The addresses a batch sent to that your book has no name for.
    /// The tags a batch paid that are not saved contacts yet, as `bob.zk.money`.
    static func unsavedTags(_ batch: [Chain.Item]) -> [String] {
        var out: [String] = []
        for item in batch {
            let named: String? = { switch item { case .send(let p): p.toName; case .swap(let s): s.payeeName } }()
            guard let bare = named.flatMap({ ZkMoneyWire.tag($0) }) else { continue }
            let tag = ZkMoneyWire.display(bare)
            if !out.contains(tag), !ContactBook.shared.has(Identity.key(.zkMoney, tag)) { out.append(tag) }
        }
        return out
    }

    /// The tags a batch paid and the one-time address each was paid at, for
    /// Activity to name the person (prd §1767).
    static func paidTags(_ batch: [Chain.Item]) -> [(address: String, tag: String)] {
        batch.compactMap { item in
            switch item {
            case .send(let p):
                guard let name = p.toName, ZkMoneyWire.tag(name) != nil else { return nil }
                return (p.to, name)
            case .swap(let s):
                // Paid from another network (prd §1770).
                guard let to = s.payee, let name = s.payeeName, ZkMoneyWire.tag(name) != nil else { return nil }
                return (to, name)
            }
        }
    }

    static func unnamed(_ batch: [Chain.Item]) -> [String] {
        var out: [String] = []
        for item in batch {
            guard case .send(let p) = item, p.toName == nil, AddressBook.shared.name(for: p.to) == nil,
                  !out.contains(where: { WalletWatch.sameAddress($0, p.to) }) else { continue }
            out.append(p.to)
        }
        return out
    }
    #if DEBUG || TESTS
    @State private var drafted = false
    #endif

    /// **A SWIPE DOWN IS NOT A CANCEL (prd §1586).** What the tray held when
    /// it closed, picked up by the next open within five minutes: the line
    /// being filled only, since a kept line's quote goes stale.
    struct Draft {
        let verb: Verb
        let network: Op.Network
        let networkPicked: Bool
        let amount: String
        let inDollars: Bool
        let withID: String?
        let buy: Tokens.Listed?
        let buyOn: Op.Network?
        let to: String
        let at: Date
        /// The zk.money request Pay wrote this draft for (prd §1745).
        var request: PayingRequest? = nil
        /// Again (prd §1752): the token a sent row names, by its symbol; it
        /// is matched to one you hold once the holdings land.
        var symbol: String? = nil
        /// The blank that stands open when the sentence appears (a door's
        /// Token, prd §1776).
        var opens: Blank? = nil
        /// The sentence Move itself kept when its sheet closed, as against
        /// one a door wrote (Pay, Again): it comes back under the
        /// verbs, never in place of them (prd §1779).
        var kept = false
        /// A gift card's category and merchant (best-wallet spec 47): going
        /// back from Buy kept the amount and dropped what it was for.
        var buyGroup: BitrefillBuy.Group? = nil
        var buyProduct: BitrefillBuy.Product? = nil
        /// Make private's door (2026-12-17): the page is its thread.
        var privateOnly = false
    }

    /// **PAY A zk.money REQUEST (prd §1745).** The saved row Pay opened Send
    /// for: its tag in To, the amount asked plus the deposit's fee, the
    /// token asked for. The line says the fee was added while the amount
    /// and To still stand as written; the row is marked paid when a send
    /// to an address resolved for that tag is taken (`settleRequest`).
    struct PayingRequest: Equatable {
        /// The saved row, when Pay opened this; nil for a link pasted into To.
        let thing: UUID?
        let to: String
        let amount: String
        /// "20.5 DAI"; nil when the request named no amount, so nothing was added.
        let asked: String?
    }

    /// Send written for a saved request: on Ethereum, in the token's own
    /// units. A short link's row hands its link to To, which reads it there
    /// (prd §1748).
    static func payDraft(_ payable: ZkMoney.Payable, thing: UUID) -> Draft {
        switch payable {
        case .written(let pay, let symbol):
            return Draft(verb: .send, network: Op.ethereum, networkPicked: true, amount: pay.amount, inDollars: pay.token == nil,
                         withID: pay.token, buy: nil, buyOn: nil, to: pay.to, at: Date(),
                         request: paying(pay, symbol: symbol, thing: thing))
        case .link(let url):
            return Draft(verb: .send, network: Op.ethereum, networkPicked: true, amount: "", inDollars: true,
                         withID: nil, buy: nil, buyOn: nil, to: url, at: Date(),
                         request: PayingRequest(thing: thing, to: "", amount: "", asked: nil))
        }
    }

    /// "20.5 DAI", or "$0.01" for a request that names no token: that one is
    /// written in dollars and you pick which token pays.
    static func paying(_ pay: ZkMoneyWire.RequestPayment, symbol: String?, thing: UUID?) -> PayingRequest {
        let asked = pay.asked.map { a in symbol.map { "\(a) \($0.uppercased())" } ?? "$\(a)" }
        return PayingRequest(thing: thing, to: pay.to, amount: pay.amount, asked: asked)
    }

    /// **A REQUEST LINK IN To WRITES THE SENTENCE (prd §1748; user,
    /// 2026-11-11: "we need to be able to paste it in to").** Pasted or
    /// typed, long or short: the tag takes To, the amount asked plus the
    /// deposit's fee takes the amount, the token is picked when you hold it.
    /// A short link is looked up on Aztec first. True when `text` was a
    /// request link, read or not: To then holds the tag (or says why not).
    private func takeRequestLink(_ text: String) async -> Bool {
        var link = ZkMoneyLink.link(text)
        if case .shortRequest(let seed)? = link {
            withAnimation(DS.Motion.standard) { lookup = .looking(String(localized: "this request")) }
            link = await ZkMoney.request(short: ZkMoneyLink.Short(kind: ZkMoneyLink.Short.request, seed: seed))
            guard !Task.isCancelled, text == to.trimmingCharacters(in: .whitespacesAndNewlines) else { return true }
            if link == nil {
                withAnimation(DS.Motion.standard) {
                    lookup = .refused(String(localized: "This request link could not be read. Open it in zk.money."))
                }
                return true
            }
        }
        guard case .request(let tag, let asked, let symbol, _, let expires)? = link else { return false }
        guard ZkMoneyWire.requestOpen(expires: expires, now: .now) else {
            withAnimation(DS.Motion.standard) { lookup = .refused(String(localized: "This request has expired.")) }
            return true
        }
        let pay = ZkMoneyWire.requestPayment(tag: tag, amount: asked, symbol: symbol)
        // **THE TOKEN IS PICKED, AND NEVER LEFT FROM ANOTHER NETWORK (prd
        // §1749; user, on build 980, of a request pasted with Base's token
        // still picked: "it doesn't show the token just the address
        // resolved", then, DAI picked by hand, "it still didn't say how
        // much").** The request is paid on Ethereum, so the token Send held
        // for another network goes; the one asked for is picked when you
        // hold it there, and a request in dollars takes the deposit token
        // you hold (USDC, then DAI, then USDT). Each of the three is a
        // dollar, so with one picked the amount is its own units, and it is
        // in dollars only while none is.
        let onEthereum = heldBy[Op.ethereum.chainId] ?? []
        // The token asked for first; holding none of it, another a deposit
        // takes (zk.money swaps USDC and USDT to DAI on the way in).
        let wanted = (pay.token.map { [$0] } ?? []) + ZkMoneyWire.payOrder
        let pick = wanted.lazy.compactMap { id in onEthereum.first { $0.id == id && left($0) != "0" } }.first
        withAnimation(DS.Motion.standard) {
            lookup = nil
            if network != Op.ethereum {
                network = Op.ethereum
                buy = nil
                buyOn = nil
                quote = nil
            }
            networkPicked = true
            with = pick
            inDollars = pick == nil
            if !pay.amount.isEmpty { amount = pay.amount }
            payingRequest = Self.paying(pay, symbol: symbol, thing: payingRequest?.thing)
            // The tag in To is resolved as a typed one is (prd §1692).
            to = pay.to
        }
        #if DEBUG
        NSLog("zkMoneyPay| link read | %@ | %@ | %@", pay.to, pay.amount.isEmpty ? "-" : pay.amount, pick?.token.symbol ?? "no token picked")
        #endif
        return true
    }

    /// Opened plainly, from the tab: no arrival, no private mode, no verb
    /// asked for. Only such an open picks a draft up.
    private let picksUpDraft: Bool
    @State private var draftWithID: String?
    @State private var draftSymbol: String?
    @State private var payingRequest: PayingRequest?
    /// The deposit addresses resolved for the request's tag this visit.
    @State private var requestDeposits: Set<String> = []

    private var keptDraft: Draft? {
        guard receipt == nil, stage == nil, privateMode == nil, !fresh else { return nil }
        // Only what was filled in is a sentence to come back to (prd §1779):
        // a verb picked and nothing else kept Move on that verb for five
        // minutes, and a tester took it for stuck ("it opens on send every
        // time", "restart app to access anything else").
        let gift = verb == .buy && (buyProduct != nil || buyGroup != nil)
        let filled = !amount.isEmpty || with != nil || buy != nil || !to.isEmpty || gift
        guard filled else { return nil }
        var draft = Draft(verb: verb, network: network, networkPicked: networkPicked, amount: amount, inDollars: inDollars,
                          withID: with?.id, buy: buy, buyOn: buyOn, to: to, at: Date(), request: payingRequest)
        draft.kept = true
        if verb == .buy {
            draft.buyGroup = buyGroup
            draft.buyProduct = buyProduct
        }
        return draft
    }

    /// A Send with To filled, for "Send" on a transfer's sheet (prd §1587).
    static func sendDraft(to address: String, on network: Op.Network? = nil) -> Draft {
        Draft(verb: .send, network: network ?? Op.base, networkPicked: network != nil, amount: "", inDollars: true,
              withID: nil, buy: nil, buyOn: nil, to: address, at: Date())
    }

    /// Send, filled with the ETH a one-time address is short of (prd §1779),
    /// for Pay the gas on Move's screen.
    static func gasDraft(to address: String, eth: String) -> Draft {
        var draft = Draft(verb: .send, network: Op.ethereum, networkPicked: true, amount: eth, inDollars: false,
                          withID: nil, buy: nil, buyOn: nil, to: address, at: Date())
        draft.symbol = "ETH"
        return draft
    }

    /// **SEND AGAIN (prd §1752).** A transfer your own account sent, on a
    /// network Move sends on: the same person, the same amount, the same
    /// token. nil for any other row, which keeps Send with To alone. The
    /// row's amount is the one it shows, so it is only taken under 1,000,
    /// where the row writes every digit it rounds to.
    static func againDraft(_ thing: Thing) -> Draft? {
        guard thing.transferDirection == "sent", let to = sendableCounterparty(thing), let net = network(of: thing),
              let account = YourAccountDemo.shownAddress, WalletWatch.sameAddress(thing.walletAddress ?? "", account) else { return nil }
        let (amount, symbol) = WalletFlow.parseAmount(thing.transferAmount ?? "")
        guard let amount, amount > 0, amount < 1_000, !symbol.isEmpty else { return nil }
        return Draft(verb: .send, network: net, networkPicked: true, amount: againAmount(amount), inDollars: false,
                     withID: nil, buy: nil, buyOn: nil, to: to, at: Date(), symbol: symbol)
    }

    /// "25", "0.0123": the amount field's own text, no grouping, no trailing zeros.
    static func againAmount(_ amount: Double) -> String {
        var text = String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), amount)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// **SEND OR SWAP FROM A HOLDING'S LONG PRESS (prd §1609).** The token on
    /// the network where `account` holds the most of it, picked, the amount
    /// left blank; nil when `account` holds none of it on a network Move
    /// signs on, so a holding Move cannot spend offers no verb (§83).
    static func holdingDraft(_ verb: Verb, symbol: String, parts: [WalletPortfolio.Part], account: String?) -> Draft? {
        guard let account, verb == .send || verb == .swap else { return nil }
        for part in parts.filter({ WalletWatch.sameAddress($0.holder, account) }).sorted(by: { $0.usd > $1.usd }) {
            let bits = part.key.split(separator: ":", maxSplits: 1).map(String.init)
            guard bits.count == 2,
                  let net = Op.networks.first(where: { !$0.isTest && Op.appName($0)?.lowercased() == bits[0] }) else { continue }
            // `Tokens.Held.id`: a contract, lowercased, or the coin's symbol.
            let withID = bits[1] == "native" ? symbol : bits[1].lowercased()
            return Draft(verb: verb, network: net, networkPicked: true, amount: "", inDollars: true,
                         withID: withID, buy: nil, buyOn: nil, to: "", at: Date())
        }
        return nil
    }

    /// **MAKE PRIVATE, WITH THE TOKEN ALREADY SAID (owner, 2026-12-17).** A
    /// token's page, its long press and Home's arrival open Make private's
    /// thread (`MakePrivateChat`) with the token as your first answer, so
    /// the places answer at once; nothing is picked for you (12-07). `parts`
    /// nil (an arrival) matches the token by its symbol once the holdings
    /// land. nil where your account holds none of it on Ethereum, or no
    /// private place takes it.
    static func privateDraft(symbol: String, parts: [WalletPortfolio.Part]?, account: String?) -> Draft? {
        guard let account else { return nil }
        let sym = symbol.uppercased()
        var withID: String?
        if let parts {
            let eth = (Op.appName(Op.ethereum) ?? "").lowercased() + ":"
            guard let part = parts.first(where: { WalletWatch.sameAddress($0.holder, account) && $0.key.lowercased().hasPrefix(eth) })
            else { return nil }
            let tail = String(part.key.split(separator: ":", maxSplits: 1).last ?? "")
            withID = tail == "native" ? symbol : tail.lowercased()
        }
        guard takesPrivately(sym) else { return nil }
        var d = Draft(verb: .send, network: Op.ethereum, networkPicked: true, amount: "", inDollars: true,
                      withID: withID, buy: nil, buyOn: nil, to: "", at: Date())
        if withID == nil { d.symbol = sym }
        d.privateOnly = true
        return d
    }

    /// **MAKE SOMETHING PRIVATE, FROM MOVE (owner, 2026-12-17: "today they
    /// go to move to move their money … they may not even think of 'send'
    /// as how to make something private").** The thread, asking which token
    /// (docs/specs/make-private-chat-spec.md).
    static func makePrivateDraft() -> Draft {
        var d = Draft(verb: .send, network: Op.ethereum, networkPicked: true, amount: "", inDollars: true,
                      withID: nil, buy: nil, buyOn: nil, to: "", at: Date())
        d.privateOnly = true
        return d
    }

    /// The toast where the sheet closed before the swap landed: Make private,
    /// the token answered.
    static func offerPrivate(_ symbol: String, after seconds: Double, account: String, in chrome: ShellChrome) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            guard !chrome.moveTray, let draft = privateDraft(symbol: symbol, parts: nil, account: account) else { return }
            chrome.flash(String(localized: "Your \(symbol) is on Ethereum"),
                         action: .init(label: String(localized: "Make private")) {
                             chrome.toast = nil
                             chrome.toastAction = nil
                             chrome.moveDraft = draft
                             chrome.moveTray = true
                         }, seconds: TacitAfterSwap.stands)
        }
    }

    /// Some private place takes this Ethereum token: Railgun any (prd
    /// §1976), Privacy Pools ETH, USDC and USDT, Aztec ETH, USDC and WETH,
    /// Tacit TAC.
    static func takesPrivately(_ sym: String) -> Bool {
        RailgunPocket.available
            || (PrivateMove.available && ["ETH", "USDC", "USDT"].contains(sym))
            || (AztecProver.isAvailable && ["ETH", "USDC", "WETH"].contains(sym))
            || (sym == "TAC" && TacitAccount.shared.connected)
    }

    /// **A WATCHED TOKEN, BOUGHT (prd §1968).** Swap with the watched token
    /// as what it buys, on the network it lives on, the token paid with
    /// left open (the token is never chosen for you, §1782). A contract
    /// (`base:0x…`) is that network's entry; a coin (a CoinGecko id) is the
    /// first network, in Move's order, whose open list carries its symbol.
    /// nil with no account, or where Move swaps none of it: no door then.
    static func watchedDraft(id: String, symbol: String) async -> Draft? {
        guard YourAccountDemo.shownAddress != nil else { return nil }
        // A contract is `<chain>:0x…`, its chain a `WatchlistRules.chains`
        // key; anything else (`coingecko:<id>`) is a coin, found by symbol.
        let tail = id.split(separator: ":", maxSplits: 1).last.map(String.init) ?? ""
        let chain = WatchlistRules.network(of: id)
        let contract = chain != nil && WatchlistRules.isEVMAddress(tail) ? tail.lowercased() : nil
        if chain != nil, contract == nil { return nil }
        let nets: [Op.Network] = Op.networks.filter { !$0.isTest && (chain == nil || $0.name == chain) }
        for net in nets where YourAccountSwap.supported(net) {
            let list = await Tokens.list(net, term: contract ?? symbol)
            let match = contract.map { c in list.first { $0.token.contract?.lowercased() == c } }
                ?? list.first { $0.onList && $0.token.symbol.uppercased() == symbol.uppercased() }
            if let match {
                return Draft(verb: .swap, network: net, networkPicked: true, amount: "", inDollars: true,
                             withID: nil, buy: match, buyOn: nil, to: "", at: Date(), opens: .with)
            }
        }
        return nil
    }

    /// The network a wallet row moved on, read off its explorer link; nil
    /// when the row names none Move sends on, so the sentence asks.
    static func network(of thing: Thing) -> Op.Network? {
        guard let host = Capture.detectURL(in: thing.content)?.host?.lowercased() else { return nil }
        let id: Int? = host.hasSuffix("basescan.org") && !host.hasPrefix("sepolia") ? 8453
            : host.hasSuffix("etherscan.io") && !host.contains("sepolia") ? 1
            : host.hasPrefix("robinhoodchain") ? 4663 : nil
        return id.flatMap { id in Op.networks.first { $0.chainId == id } }
    }

    /// The other side of a wallet transfer you could send to: an address,
    /// not yours, not flagged, with an account on this phone to send from.
    static func sendableCounterparty(_ thing: Thing) -> String? {
        // **A TAG YOU PAID IS SOMEONE TO PAY AGAIN (prd §1767).** The row
        // went to a one-time address nobody may send to twice, so the door
        // names the tag, and Send resolves a fresh address for it.
        if thing.source == "Wallet", !thing.isFlagged, thing.transferDirection == "sent",
           YourAccountDemo.shownAddress != nil, let tag = ZkMoney.paidTag(at: thing.counterpartyAddress ?? "") {
            return tag
        }
        // A plain transfer only: a swap's router, an approval's spender or a
        // grant's contract is a counterparty too, and money sent there is lost.
        guard thing.source == "Wallet", !thing.isFlagged, YourAccountDemo.shownAddress != nil,
              thing.transferDirection == "sent" || thing.transferDirection == "received",
              SwapStage(thing) == nil, thing.grantedAt == nil,
              // A round-up's buy went to a Relay deposit address and a zk.money
              // move to a one-time address or a portal (prd §1752): nobody to pay.
              SpendingSource.roundUp(of: thing) == nil, ZkMoney.knownName(for: thing.counterpartyAddress ?? "") == nil,
              !WalletIngest.isWorldGrantHolder(thing.counterpartyAddress),
              !WalletFlow.parseAmount(thing.transferAmount ?? "").symbol.isEmpty,
              // Something moved, and a received row more than dust (security
              // review 2026-12-18): a poisoner's zero or dust row from a
              // look-alike must not be the newest door to pay.
              (WalletFlow.parseAmount(thing.transferAmount ?? "").amount ?? 0) > 0,
              thing.transferDirection == "sent" || (thing.transferUSD.map { $0 >= 0.5 } ?? true),
              // A pool the app names by address, or a book entry known to be a
              // contract, is no one to send to; Move still warns on any other
              // contract before Face ID (prd §1513).
              !Tacit.pools.contains(where: { WalletWatch.sameAddress($0, thing.counterpartyAddress ?? "") }),
              AddressBook.shared.entry(for: thing.counterpartyAddress ?? "")?.kind != .contract,
              let address = thing.counterpartyAddress, ENS.isHexAddress(address),
              !WalletStore.shared.addresses.contains(where: { WalletWatch.sameAddress($0.address, address) }),
              !(YourAccountDemo.shownAddress.map { WalletWatch.sameAddress($0, address) } ?? false) else { return nil }
        return address
    }

    private func pickUpDraft() {
        guard picksUpDraft, let d = chrome.moveDraft else { return }
        chrome.moveDraft = nil
        guard Date().timeIntervalSince(d.at) < 5 * 60 else { return }
        verb = d.verb
        network = d.network
        networkPicked = d.networkPicked
        inDollars = d.inDollars
        // The token is matched once the holdings land (`readHoldings`).
        draftWithID = d.withID
        draftSymbol = d.symbol
        buy = d.buy
        buyOn = d.buyOn
        amount = d.amount
        to = d.to
        payingRequest = d.request
        privateOnly = d.privateOnly
        chatToken = nil
        if d.verb == .buy, d.buyGroup != nil || d.buyProduct != nil {
            buyGroup = d.buyGroup
            buyProduct = d.buyProduct
            // Category opened on arrival (`pickVerb`); the merchant is picked.
            if d.buyProduct != nil, open == .group { open = nil }
        }
        if let which = d.opens { open = which }
    }

    /// "20.5 DAI asked, plus zk.money's $0.35 fee": said while the sentence
    /// still pays the request as Pay wrote it (prd §1745).
    private var requestPrint: String? {
        guard verb == .send, let request = payingRequest, let asked = request.asked,
              amount == request.amount, to.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == request.to else { return nil }
        return String(localized: "\(asked) asked, plus zk.money's $0.35 fee")
    }

    /// The fee is more than the amount asked (prd §1752): amber, over the
    /// line, while the sentence pays the request as written.
    private var requestFeeWarning: String? {
        guard requestPrint != nil, let request = payingRequest else { return nil }
        return ZkMoneyWire.feeWarning(total: request.amount)
    }

    /// A request Pay wrote this send for is paid once a send to an address
    /// resolved for its tag is taken (prd §1745): landed, or taken and not
    /// yet seen, never a dry run. Its row is marked done and undated, so Pay
    /// leaves it and it leaves what's ahead, and its body says the day.
    private func settleRequest(_ lines: [Chain.Item], outcome: Chain.Sent.Outcome) {
        guard let request = payingRequest, outcome != .dryRun else { return }
        let paid = lines.contains { item in
            if case .send(let p) = item { return requestDeposits.contains(p.to.lowercased()) }
            if case .swap(let s) = item, let to = s.payee { return requestDeposits.contains(to.lowercased()) }
            return false
        }
        guard paid else { return }
        payingRequest = nil
        // A link pasted into To has no row to mark.
        guard let id = request.thing else { return }
        guard let thing = try? context.fetch(FetchDescriptor<Thing>(predicate: #Predicate { $0.id == id })).first else { return }
        thing.mark = .done
        thing.dueAt = nil
        thing.enrichedText = [thing.enrichedText, ZkMoneyLink.paidNote(on: .now)].compactMap { $0 }.joined(separator: "\n")
        // **A PAID REQUEST SAYS PAID (prd §1752):** its title leads with the
        // word, in the Feed and on its sheet, and a send seen on chain
        // leaves its explorer page as the row's door.
        thing.title = ZkMoneyLink.paidTitle(thing.title, asked: request.asked, to: request.to)
        if case .landed(let transaction?, _) = outcome {
            thing.externalLink = "https://etherscan.io/tx/\(transaction)"
        }
        context.saveHonestly()
        #if DEBUG
        NSLog("zkMoneyPay| request paid | %@", thing.title)
        #endif
    }

    // MARK: - What the sentence says

    private var held: [Tokens.Held] { heldBy[network.chainId] ?? [] }
    private var listed: [Tokens.Listed] { listedBy[network.chainId] ?? [] }
    /// Where a token list looks: the picked network, or all of them, the
    /// one holding the most first (§1442a: a token is tapped before a
    /// network as often as after).
    private var lookIn: [Op.Network] {
        // **A TOKEN'S LIST IS EVERY NETWORK'S (prd §1909, §1910):** Send's
        // With, Swap's From and For, Spend's Pay with; one pick answers the
        // network and the token. Lines already kept hold it to their
        // network: one transaction is one network.
        if verb == .send || verb == .swap || verb == .buy, items.isEmpty { return networksByWorth }
        return networkPicked ? [network] : networksByWorth
    }
    /// What For's search looks in: the network a swap arrives on, once
    /// another is picked (prd §1566).
    private var searchedIn: [Op.Network] {
        if open == .buy, crossesInFor { return destinations }
        return lookIn
    }

    /// **FOR LISTS EVERY NETWORK IT CAN ARRIVE ON (user, on picking the
    /// token, then the sentence's last word: "too confusing"; "yes we need
    /// the other networks' token in for").** Once what is sold is picked,
    /// For lists this network's tokens, then each other network's that
    /// Across reaches, named by network; picking one sets where it arrives.
    /// A network picked for it to arrive on counts as well (prd §1600).
    private var crossesInFor: Bool { verb == .swap && networkPicked && (with != nil || buyOn != nil) }

    /// Read, and nothing anywhere: there is nothing to spend yet. A network
    /// no node answered for is not nothing, so it never says so.
    private var emptyEverywhere: Bool {
        heldEverywhere && unread.isEmpty && heldBy.values.allSatisfy(\.isEmpty)
    }

    /// Every network has answered or been given up on: networks fill in
    /// one by one (prd §1586), and one answered is not all.
    private var heldEverywhere: Bool {
        Op.networks.allSatisfy { heldBy[$0.chainId] != nil }
    }

    /// Nothing found, because a read failed: the line says which networks
    /// and offers the read again, never "Receive something first".
    private var readFailed: Bool {
        heldEverywhere && !unread.isEmpty && heldBy.values.allSatisfy(\.isEmpty)
    }

    private func unreadNames(_ ids: Set<Int>) -> String {
        ListFormatter.localizedString(byJoining: Op.networks.filter { ids.contains($0.chainId) }.map(\.name))
    }

    /// **TOR, NAMED WHEN IT IS WHY (prd §1549, user, on "Couldn't read Base,
    /// Ethereum, and Robinhood": "can't read networks why").** Every read
    /// here leaves by Tor (§1495), so while Tor is still connecting, or could
    /// not, the networks are not what failed and are not named.
    /// Every failed read in Move says it in these words (spec 2026-12-10
    /// item 37): `ids` are the networks the line is about, and Tor is named
    /// in their place when it is why.
    private func readFailedWords(_ ids: Set<Int>) -> String {
        switch TorStatus.shared.state {
        case .connecting: String(localized: "Connecting to Tor: try again")
        case .failed: String(localized: "Couldn't reach Tor: try again")
        // **EVERY NETWORK AT ONCE IS TOR'S CIRCUIT (prd §1597, user: "but
        // why").** Tor said ready and every node failed together; each
        // answers over ten circuits from a desk (360 of 360, measured
        // 2026-10-28), so naming the three networks blamed the wrong thing.
        // Try again builds new circuits. A network on your own node is not
        // read through Tor and keeps its name.
        default: unreadThroughTor ? String(localized: "Tor couldn't get through: try again")
                                  : String(localized: "Couldn't read \(unreadNames(ids)): try again")
        }
    }

    /// A failed read, in the attention ink, whose tap reads again: never a
    /// dead end (spec 2026-12-10 item 37).
    private func readFailedLine(_ ids: Set<Int>) -> some View {
        Button {
            DSHaptic.selection()
            Task { await readHoldings() }
        } label: {
            Text(verbatim: readFailedWords(ids)).dsText(.body20).foregroundStyle(DS.attentionInk)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44, alignment: .leading)
        }
        .buttonStyle(RowPress())
    }

    /// Move waiting on a read: a spinner and what is being done, and the
    /// last reading's age while an older one stands (spec 2026-12-10 items
    /// 33, 41).
    private var readingLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            DSSpinner()
            Text("Reading…").dsText(.body20).foregroundStyle(DS.textSecondary)
        }
        .frame(minHeight: 44, alignment: .leading)
    }

    /// "as of 14m ago · reading now", as Home dates its balance, while a
    /// network still shows a reading older than the warm-up's
    /// (`MoveWarm.shownLife`) and Move is reading it again.
    @ViewBuilder private var olderReadingStamp: some View {
        if let at = olderReadingAt, !olderNetworks.isEmpty,
           !networkPicked || olderNetworks.contains(network.chainId) {
            (olderReading ? Text("as of \(AccountPageShape.ago(at)) · reading now")
                          : Text("as of \(AccountPageShape.ago(at))"))
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Every network went unread, and every one is read through Tor.
    private var unreadThroughTor: Bool {
        TorRoute.available && Op.networks.allSatisfy {
            unread.contains($0.chainId) && OwnNodeStore.settings.address(for: $0.chainId) == nil
        }
    }

    /// What is left of a holding once the transaction's earlier lines are
    /// taken from it.
    private func left(_ h: Tokens.Held) -> String {
        let spent = items.reduce("0") { sum, item in
            switch item {
            case .send(let p) where p.token == h.token: Op.sum(sum, p.amount)
            case .swap(let s) where s.sell == h.token: Op.sum(sum, s.amount)
            default: sum
            }
        }
        return Op.difference(h.units, spent)
    }

    /// The amount in the token's base units, whichever unit it was typed in.
    private var units: String? {
        guard let with else { return nil }
        if inDollars {
            // **THE NETWORK'S DOLLAR IS A DOLLAR (user: "fix the usdc make it
            // exact").** $1.30 of USDC is 1.30 USDC, never 1.300712 off a
            // price a hair under $1, which also made its round-up $0.6993.
            if with.token.contract?.lowercased() == Op.dollar(on: network).contract?.lowercased() {
                return Op.baseUnits(amount, decimals: with.token.decimals)
            }
            guard let price = with.price else { return nil }
            return Op.baseUnits(dollars: amount, price: price, decimals: with.token.decimals)
        }
        return Op.baseUnits(amount, decimals: with.token.decimals)
    }

    /// More than is left of the token: refused before Add or Swap (§1442c).
    private var over: Bool {
        guard let with, let units, units != "0" else { return false }
        return !Op.atMost(units, left(with))
    }

    /// Several for one (§1442c, user: "otherwise may confuse a user"): once
    /// a swap is kept, every swap in the transaction buys what it buys.
    private var lockedBuy: Op.Token? {
        for item in items { if case .swap(let s) = item { return s.buy } }
        return nil
    }

    /// **A SWAP TO ANOTHER NETWORK (prd §1555, §1566).** The network what
    /// Swap buys arrives on, when Across carries it there: ETH and the
    /// network's dollar arrive as themselves, any other token there is
    /// bought on arrival by its pools. Nil keeps the swap on its own network.
    private var crossTo: Op.Network? {
        guard verb == .swap, let on = buyOn, on != network,
              buy.map({ Self.arrives($0.token, from: network, on: on) }) ?? true else { return nil }
        return on
    }

    /// Whether `token`, a token of `on`, can be what a swap from `from`
    /// buys there: ETH or `on`'s dollar crossing, or any other token bought
    /// on arrival where the account swaps.
    static func arrives(_ token: Op.Token, from: Op.Network, on: Op.Network) -> Bool {
        if let asset = YourAccountAcross.asset(of: token, on: on) {
            return YourAccountAcross.carries(asset, from: from.chainId, to: on.chainId)
        }
        return token.contract != nil && YourAccountSwap.supported(on)
            && YourAccountAcross.carries(.eth, from: from.chainId, to: on.chainId)
    }

    /// What arrives there: a token of that network (USDC on Base arrives as
    /// USDG on Robinhood; prd §1566, anything on its list).
    private var crossBuy: Op.Token? {
        guard crossTo != nil else { return nil }
        return buy?.token
    }

    /// The network `buy` belongs to.
    private var buyHome: Op.Network { buyOn ?? network }

    /// Where a swap's token can arrive from this network: this network
    /// first, then every network of the account's that Across reaches and
    /// that swaps (prd §1566: anything on its list can be bought there).
    private var destinations: [Op.Network] {
        let usable = reach ?? Op.networks
        return [network] + Op.networks.filter { n in
            n != network && usable.contains(n) && YourAccountSwap.supported(n)
                && YourAccountAcross.carries(.eth, from: network.chainId, to: n.chainId)
        }
    }

    /// The same token on another network, as For would list it there: ETH
    /// is ETH, a network's dollar is the other's (USDC → USDG), anything
    /// else the list's own entry of that symbol; nil when it has none.
    private func equivalent(_ token: Op.Token, from: Op.Network, to: Op.Network) -> Tokens.Listed? {
        if token.contract == nil { return Tokens.Listed(token: Op.eth, name: "Ether", onList: true) }
        if token.contract?.lowercased() == from.dollar.lowercased() {
            let d = Op.dollar(on: to)
            return (listedBy[to.chainId] ?? []).first { $0.token == d } ?? Tokens.Listed(token: d, name: d.symbol, onList: true)
        }
        let list = listedBy[to.chainId] ?? []
        return list.first { $0.token.symbol == token.symbol && $0.onList } ?? list.first { $0.token.symbol == token.symbol }
    }

    private var pendingItem: Chain.Item? {
        guard let with, let units, units != "0", !over else { return nil }
        switch verb {
        case .swap:
            guard let buy, let quote, lockedBuy.map({ $0 == buy.token }) ?? true,
                  buyOn == nil || buyOn == network || crossTo != nil else { return nil }
            return .swap(Chain.Swap(network: network, sell: with.token, buy: crossBuy ?? buy.token, amount: units, quote: quote,
                                    to: crossTo))
        case .send:
            // A lookalike no longer blocks the line (prd §1509 item 2, amends
            // §1438b): it warns, and the verb takes a second tap.
            guard let r = resolved, stands(r), !zkMoneyUsed.contains(r.address.lowercased()),
                  zkMoneyRefusal == nil else { return nil }
            // A tag paid from a token a deposit does not take (prd §1768):
            // the line is the swap into USDC, and `tagTail` pays the tag.
            if tagConverts {
                guard let q = tagSwap, q.sellAmount == units else { return nil }
                return .swap(Chain.Swap(network: network, sell: with.token, buy: Op.dollar(on: network), amount: units, quote: q))
            }
            // A tag paid from another network (prd §1770): the line is the
            // crossing, Across paying the tag's address on Ethereum.
            if tagCrosses {
                guard let q = tagSwap, q.sellAmount == units, q.across?.payee?.lowercased() == r.address.lowercased() else { return nil }
                return .swap(Chain.Swap(network: network, sell: with.token, buy: Op.dollar(on: Op.ethereum), amount: units, quote: q,
                                        to: Op.ethereum, payee: r.address, payeeName: r.name))
            }
            return .send(Op.Payment(network: network, token: with.token, amount: units, to: r.address, toName: r.name))
        case .receive, .buy, .sweep, .deposit, .lend:
            return nil
        }
    }

    /// The recipient stands for what the field says NOW: a pasted address
    /// is resolved on the next pass, and until then the last person must
    /// not take the line (§1442l).
    private func stands(_ r: Recipient) -> Bool {
        let text = to.trimmingCharacters(in: .whitespacesAndNewlines)
        return WalletWatch.sameAddress(text, r.address) || r.name?.caseInsensitiveCompare(text) == .orderedSame
    }

    private var all: [Chain.Item] { items + (pendingItem.map { [$0] } ?? []) + (tagTail.map { [$0] } ?? []) }

    /// **PAY A TAG FROM ANY TOKEN ON ETHEREUM (prd §1768, user: "and or
    /// paying from eth or other network?").** A deposit takes DAI, USDC or
    /// USDT; ETH, or any other token Swap sells on Ethereum, was refused.
    /// Now the one transaction swaps it into USDC and pays the tag: the swap
    /// first, then exactly the USDC the swap must return (its minimum) to the
    /// tag's address. What the pool pays over that minimum stays yours, as
    /// USDC. It goes alone: no kept lines, and Add is refused.
    private var tagConverts: Bool {
        guard verb == .send, paysZkMoney, items.isEmpty, network == Op.ethereum, YourAccountSwap.supported(network),
              let with else { return false }
        return !ZkMoneyWire.payTokens.contains(with.id)
    }

    /// The payment a converted tag payment ends with.
    private var tagTail: Chain.Item? {
        guard tagConverts, pendingItem != nil, let q = tagSwap, let r = resolved else { return nil }
        return .send(Op.Payment(network: network, token: Op.dollar(on: network), amount: q.minimumBuy, to: r.address, toName: r.name))
    }

    /// **PAY A TAG FROM ANOTHER NETWORK (prd §1770, user: "ok lets do the
    /// pay a tag from another network").** A tag is paid on Ethereum; most
    /// money here is on Base. From a network Across carries the dollar from,
    /// the one transaction is the crossing (what you send swapped into that
    /// network's dollar first, if it is not it), with the tag's one-time
    /// address as the recipient on Ethereum: a relayer pays the tag exactly
    /// what Across quoted. It goes alone, as every crossing does, and a
    /// crossing nobody fills comes back to you.
    private var tagCrosses: Bool {
        guard verb == .send, paysZkMoney, items.isEmpty, network != Op.ethereum, !network.isTest, with != nil,
              YourAccountAcross.carries(.dollar, from: network.chainId, to: Op.ethereum.chainId) else { return false }
        return true
    }

    private var tagSwapKey: String {
        guard tagConverts || tagCrosses, let with else { return "" }
        return "\(network.chainId)|\(with.id)|\(units ?? "")|\(resolved?.address ?? "")"
    }

    private func requoteTag() async {
        tagSwap = nil
        tagSwapNote = nil
        let crossing = tagCrosses
        guard tagConverts || crossing, let with, let units, units != "0", !over, let payee = resolved?.address else { return }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        do {
            let q = crossing
                ? try await Chain.crossQuote(network, to: Op.ethereum, sell: with.token, buy: Op.dollar(on: Op.ethereum), amount: units,
                                             account: account, payee: payee)
                : try await Chain.swapQuote(network, sell: with.token, buy: Op.dollar(on: network), amount: units, account: account)
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.standard) { tagSwap = q }
            #if DEBUG
            NSLog("zkMoneyPay| %@ | %@ %@ | min %@ USDC | calls=%d", crossing ? "from \(network.name)" : "swapped first", units,
                  with.token.symbol, q.minimumBuy, q.calls.count)
            #endif
        } catch let failure as Chain.Failure {
            if !Task.isCancelled { tagSwapNote = failure.message }
        } catch {}
    }

    /// To holds a deposit address zk.money's resolver proved for a tag.
    private var paysZkMoney: Bool {
        verb == .send && resolved.map { zkMoneyDeposits.contains($0.address.lowercased()) } == true
    }

    /// A deposit's own limits, said before the tap (DAI, USDC or USDT on
    /// Ethereum, over the $0.35 fee, under $5,000); nil once a token is
    /// picked and they pass.
    private var zkMoneyRefusal: String? {
        guard paysZkMoney, let with else { return nil }
        // Swapped into USDC first (prd §1768): the limits are the deposit's
        // own, checked on what the swap must return.
        if tagConverts || tagCrosses {
            let usd = tagSwap.map { Op.dollars($0.minimumBuy, decimals: 6, price: 1) }
            return ZkMoneyWire.payRefusal(chainId: Op.ethereum.chainId, token: ZkMoneyWire.usdc, usd: usd)
        }
        // The three tokens it takes are dollars: with no price read, a token
        // is a dollar, so the cap never goes unchecked.
        let usd = units.map { Op.dollars($0, decimals: with.token.decimals, price: with.price ?? 1) }
        return ZkMoneyWire.payRefusal(chainId: network.chainId, token: with.token.contract, usd: usd)
    }

    /// The deposit addresses `lines` pay are spent: To asks for a fresh one
    /// if it holds one of them.
    ///
    /// **A TYPED TAG SETS UP ITS OWN PAYMENT (prd §1767).** A tag is paid in
    /// DAI, USDC or USDT on Ethereum and nowhere else. A pasted request moved
    /// Send there and picked the dollar you hold (§1749); a typed tag left
    /// whatever stood, Base's USDC by default, and then refused it. Now a
    /// tag that resolves does the same: Ethereum, the dollar you hold (USDC,
    /// then DAI, then USDT). Only when what stands could not pay it, so a
    /// token you picked that a deposit takes is left alone; an amount in
    /// dollars or in a dollar token stands, any other is cleared.
    private func setUpTagPayment() {
        // A request Pay wrote has set itself up (§1749), and a draft whose
        // own dollar is still being matched to a holding (Again) keeps it.
        guard verb == .send, payingRequest == nil else { return }
        if network == Op.ethereum {
            if let symbol = draftSymbol?.uppercased(), ["USDC", "USDT", "DAI"].contains(symbol) { return }
            if let id = draftWithID, ZkMoneyWire.payTokens.contains(id) { return }
        }
        // Any token picked on Ethereum stands: one a deposit takes is sent
        // as it is, another is swapped into USDC first (prd §1768). So does
        // one picked on a network Across carries the dollar from: the tag is
        // paid from where your money is (prd §1770).
        let fits = with != nil && (network == Op.ethereum
            || (!network.isTest && YourAccountAcross.carries(.dollar, from: network.chainId, to: Op.ethereum.chainId)))
        guard !fits else { return }
        let onEthereum = heldBy[Op.ethereum.chainId] ?? []
        // The dollar you hold; with none, the most of anything you hold
        // there, which the same transaction swaps.
        let pick = ZkMoneyWire.payOrder.lazy.compactMap { id in onEthereum.first { $0.id == id && self.left($0) != "0" } }.first
            ?? onEthereum.filter { self.left($0) != "0" }.max { ($0.usd ?? 0) < ($1.usd ?? 0) }
        let dollars = inDollars || ["USDC", "USDT", "DAI"].contains(with?.token.symbol.uppercased() ?? "")
        if network != Op.ethereum {
            network = Op.ethereum
            buy = nil
            buyOn = nil
            quote = nil
        }
        networkPicked = true
        if !dollars { amount = "" }
        with = pick
        // An amount that stood was dollars; a token that is not a dollar
        // keeps it as dollars, or loses it where the token has no price.
        let pickIsDollar = pick.map { ZkMoneyWire.payTokens.contains($0.id) } ?? false
        if pick != nil, !pickIsDollar, pick?.price == nil { amount = "" }
        inDollars = pick == nil || (!pickIsDollar && pick?.price != nil)
        // The list of what you hold opened because nothing was picked
        // (§1534); with the dollar picked it steps aside for the amount.
        if pick != nil, open == .with { open = nil }
        #if DEBUG
        NSLog("zkMoneyPay| tag set up | %@", pick?.token.symbol ?? "no token held")
        #endif
    }

    private func spendZkMoney(_ lines: [Chain.Item]) {
        let paid = lines.compactMap { item -> String? in
            if case .send(let p) = item, zkMoneyDeposits.contains(p.to.lowercased()) { return p.to.lowercased() }
            if case .swap(let s) = item, let to = s.payee?.lowercased(), zkMoneyDeposits.contains(to) { return to }
            return nil
        }
        guard !paid.isEmpty else { return }
        zkMoneyUsed.formUnion(paid)
        if let r = resolved, zkMoneyUsed.contains(r.address.lowercased()) { zkMoneyFresh += 1 }
    }

    // MARK: - Round-ups (prd §1452, §1690)

    /// **ROUND-UPS, SET ASIDE AS YOU GO (prd §1690).** This act's round-up:
    /// its change to the next dollar, what it sets aside with what was owed,
    /// and whether Round-ups already holds enough to move into your private
    /// balance with it. nil when round-ups are off or nothing here is dollars.
    private var roundUpStep: RoundUpsPot.Step? {
        // A price's order is CoW's to fill later: nothing rides it, so no
        // round-up or total is said (prd §1673, §83).
        if limiting { return nil }
        guard RoundUps.setting.on, !network.isTest else { return nil }
        let dollar = Op.dollar(on: network)
        let sent: String
        switch verb {
        case .send:
            // **ETH AND ANY PRICED TOKEN ROUND UP TOO (owner, 2026-12-19):**
            // in dollars, as a swap's sale does; no price, no round-up.
            var dollars = "0"
            var usd = 0.0
            for item in all {
                guard case .send(let p) = item else { continue }
                if p.token == dollar { dollars = Op.sum(dollars, p.amount) }
                else { usd += sentDollars(p) ?? 0 }
            }
            sent = Op.sum(dollars, RoundUps.soldUnits(usd: usd, wrap: false) ?? "0")
        case .swap:
            // **A SWAP ROUNDS UP WHAT IT SELLS (prd §1561)**, in dollars, on
            // the network it leaves from; no price or a wrap, no round-up.
            let usd = signing.compactMap { item -> Double? in
                guard case .swap(let s) = item else { return nil }
                return s.quote.wrap == nil ? soldDollars(s) : nil
            }.reduce(0, +)
            sent = RoundUps.soldUnits(usd: usd, wrap: false) ?? "0"
        case .buy:
            // A Buy rounds up its price in the dollar it pays (prd §1561).
            sent = buyPackage.flatMap { Op.baseUnits(BitrefillBuy.Product.valueText($0.price), decimals: 6) } ?? "0"
        default:
            return nil
        }
        guard sent != "0" else { return nil }
        // A Buy carries no call of ours, so it never moves Round-ups.
        let act = roundUpAct
        return RoundUpsPot.step(change: RoundUps.change(sent, step: RoundUps.setting.step), owed: RoundUpsPot.owed, pot: RoundUpsPot.shownPot,
                                moveAt: act == .buy ? nil : RoundUpsPot.moveAt(poolMinimum: RoundUpsFirstMove.minimum),
                                joins: network.chainId == RoundUpsPot.home && RoundUps.carriesBuy(act))
    }

    /// Whether this act's operation can carry the change into Round-ups.
    private var roundUpCarries: Bool {
        guard let step = roundUpStep else { return false }
        return RoundUps.carriesBuy(roundUpAct) && RoundUpsPot.carries(step.carry, from: network.chainId)
    }

    /// What rounds up here, for whether its transaction can set the change aside: one
    /// that spends the dollar (a send of it, a swap selling it); a Buy never.
    private var roundUpAct: RoundUps.Act {
        switch verb {
        case .swap:
            let dollar = Op.dollar(on: network)
            return .swap(sellsDollar: signing.allSatisfy { item in
                if case .swap(let s) = item { return s.sell == dollar }
                return false
            })
        case .buy: return .buy
        default:
            let dollar = Op.dollar(on: network)
            return all.contains { item in
                if case .send(let p) = item { return p.token == dollar }
                return false
            } ? .send : .otherSend
        }
    }

    /// **THE EXCHANGE THAT DOES IT (prd §1539, user ruling).** "On Uniswap ·
    /// 0.05% pool fee" for one swap, "On Uniswap and Aerodrome" for several
    /// on both: the foot's credit for a swap or a sweep, in Relay's old
    /// place, with no "powered by". The pool fee is in the price.
    ///
    /// A send whose round-up buys on the exchanges (prd §1545) says it the
    /// same way, from the preview's own quote: "On Aerodrome · 0.01% pool fee".
    ///
    /// **EACH LINE WEARS ITS EXCHANGE'S MARK (prd §1675, user: "should we
    /// have their logos there").** One line per leg, the marks of the
    /// services it names before its words, as Relay's and CoW Swap's credits
    /// carry theirs.
    private var exchangeCredit: [CreditLine] {
        // A price's order credits CoW Swap with its mark, in `foot` (prd §1673).
        if limiting { return [] }
        guard verb == .swap || verb == .sweep || tagConverts || tagCrosses else { return [] }
        // **"THROUGH ACROSS · 0.06% FEE · ABOUT 10 SECONDS" (prd §1555).**
        // A swap to another network: Across's fee, rounded as a pool's is,
        // and its time; under the pool's words when a token is swapped first.
        // "Unwraps WETH · no fee" (prd §1559): one for one through the
        // network's WETH, no pool and no fee but the network's.
        if signing.count == 1, case .swap(let s) = signing[0], let w = s.quote.wrap {
            return [CreditLine(marks: [], text: YourAccountSwap.words(w))]
        }
        for item in signing {
            guard case .swap(let s) = item, let leg = s.quote.across else { continue }
            let across = [YourAccountAcross.words(leg), YourAccountAcross.about(leg.seconds)].compactMap { $0 }.joined(separator: " · ")
            // In the order it happens: the pools here, Across, the pools
            // there (prd §1566: "On Uniswap · 0.05% pool fee on Ethereum").
            var lines = s.quote.route.map { CreditLine.of([$0]) } ?? []
            lines.append(CreditLine(marks: ["Across"], text: across))
            if let words = YourAccountAcross.arrivalWords(leg), let there = leg.swap?.route {
                lines.append(CreditLine(marks: [there.venue.exchange], text: words))
            }
            return lines
        }
        let routes = signing.compactMap { item -> YourAccountSwap.Route? in
            if case .swap(let s) = item { return s.quote.route }
            return nil
        }
        return CreditLine.of(routes)
    }

    /// The most any swap here moves its pools' price, in words, from 1%
    /// (prd §1683); a price's order fills at its price, so says nothing.
    private var impactWarning: String? {
        guard !limiting, verb == .swap || verb == .sweep else { return nil }
        let worst = signing.compactMap { item -> Double? in
            if case .swap(let s) = item { return s.quote.impact }
            return nil
        }.max()
        return YourAccountSwap.impactWords(worst)
    }

    /// The most any swap here pays under the market price, in words, once
    /// the price check warns (`Quote.offMarket`, `SwapPriceCheck`); said as
    /// the price it moves is, in the same ink and place.
    private var offMarketWarning: String? {
        guard verb == .swap || verb == .sweep else { return nil }
        let worst = signing.compactMap { item -> Double? in
            if case .swap(let s) = item { return s.quote.offMarket }
            return nil
        }.max()
        return worst.flatMap { SwapPriceCheck.words(.warn($0)) }
    }

    /// One line of the swap's credit: its words and the services they name,
    /// whose marks lead it (prd §1675).
    struct CreditLine: Hashable {
        let marks: [String]
        let text: String
        /// The pools' own credit: its row is "Through" and the exchanges'
        /// names (prd §1754); every other line keeps its words.
        var pools = false

        /// The pools' credit as one line, every exchange it names marked.
        static func of(_ routes: [YourAccountSwap.Route]) -> [CreditLine] {
            guard let text = YourAccountSwap.credit(routes) else { return [] }
            return [CreditLine(marks: YourAccountSwap.exchanges(routes), text: text, pools: true)]
        }
    }

    /// The small print's word on Round-ups (prd §1690): what it holds after
    /// this send, toward the move, or that this send moves it.
    private var roundUpPrint: [String] {
        guard let step = roundUpStep else { return [] }
        let target = RoundUpsPot.targetWords
        if step.moves {
            return [String(localized: "Moves \(Self.money(RoundUpsPot.dollars(step.moving(RoundUpsPot.shownPot)))) of Round-ups to Privacy Pools")]
        }
        let after = roundUpCarries ? RoundUpsPot.sum(RoundUpsPot.shown, step.carry) : RoundUpsPot.shown
        return [String(localized: "Round-ups \(Self.money(RoundUpsPot.dollars(after))) of \(target)")]
    }

    // MARK: - The page

    var body: some View { page.modifier(DSBubbleClock()) }

    @ViewBuilder private var page: some View {
        // The verbs open on the account page over any verb's own sentence
        // (Lend, Send privately, a fresh Receive), so every verb word opens
        // the one list (prd §1681).
        let ownSentence = coveredByAnother
        ZStack {
            accountPage
                .opacity(ownSentence ? 0 : 1)
                .allowsHitTesting(!ownSentence)
                .accessibilityHidden(ownSentence)
            if verb == .lend, privateMode == nil, open != .verb {
                // Its page is named as the menu names it (prd §1896): "Earn",
                // where it said "Lend"; the sentence keeps the verb.
                MoveLendSentence(move: lendMove, account: account, inTray: inTray, title: pageTitle(.lend), tacit: { mode in
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) {
                        tacitFromEarn = true
                        if mode == .lend { tacitOpen = true } else { tacitPayTo = nil; tacitElse = nil; tacitOutOpen = true }
                    }
                }, farm: { lpAsset in
                    // Withdraw from a Tacit farm (prd §2006), Earn's title over it.
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { tacitFromEarn = true; tacitFarm = lpAsset }
                }, farmJoin: { lpAsset, name in
                    // Into a farm, in the tray as its Withdraw is.
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { tacitFromEarn = true; tacitFarmJoin = [lpAsset, name] }
                }, privately: { mode in
                    // Aave, privately: Privacy Pools' move in, or its Send
                    // back to your account (2026-11-27).
                    if mode == .lend {
                        goPrivate(.deposit)
                    } else {
                        goPrivate(.send)
                        privateMove.pay(tag: nil, address: YourAccountKey.address)
                    }
                }, swapFor: { token, chainId in
                    // **EARN'S "SWAP FOR IT" (prd §2000):** Swap on that network,
                    // the token Earn takes as what you get; From opens on what
                    // you hold, as every Swap does (§1913).
                    pickVerb(.swap)
                    if let n = Op.networks.first(where: { $0.chainId == chainId }) { switchNetwork(n) }
                    buy = Tokens.Listed(token: token, name: token.symbol, onList: true)
                    buyOn = nil
                }) { verbWord(lendWord) }
                    .opacity(tacitOpen || tacitOutOpen || tacitFarm != nil || tacitFarmJoin != nil ? 0 : 1)
                    .transition(.opacity)
            }
            if railgunOpen, privateMode == nil, open != .verb {
                MoveRailgunSentence(move: railgunMove, inTray: inTray, leave: { why in
                    withAnimation(DS.Motion.standard) {
                        railgunOpen = false
                        switch why {
                        // Under $10: get more of it (prd §1728 item 2).
                        case .receive: verb = .receive
                        case .swap: verb = .swap
                        case .pickRecipient, .switchOff:
                            open = privateOnly ? nil : why == .pickRecipient ? .to : .with
                            if why == .pickRecipient { search = "" }
                        }
                    }
                }) { verbWord(title(railgunMove.mode == .swap ? .swap : .send)) }
                .transition(.opacity)
            }
            if tacitOutOpen, privateMode == nil, open != .verb {
                TacitOutSheet(leave: { withAnimation(DS.Motion.standard) { tacitOutOpen = false; tacitPayTo = nil; tacitElse = nil; tacitAgainAmount = nil; tacitFromEarn = false } },
                              payTo: tacitPayTo, payName: tacitName(tacitPayTo), elseTo: tacitElse?.address, elseName: tacitElse?.name,
                              startAmount: tacitAgainAmount,
                              header: tacitFromEarn && tacitPayTo == nil && tacitElse == nil ? earnKinds(.takeBack) : nil)
                    .transition(.opacity)
            }
            if let lpAsset = tacitFarm, privateMode == nil, open != .verb {
                TacitFarmOutSheet(lpAsset: lpAsset,
                                  leave: { withAnimation(DS.Motion.standard) { tacitFarm = nil; tacitFromEarn = false } },
                                  header: farmKinds(.takeBack))
                    .transition(.opacity)
            }
            if let join = tacitFarmJoin, privateMode == nil, open != .verb {
                TacitFarmJoinSheet(lpAsset: join[0], name: join[1], header: farmKinds(.lend),
                                   leave: { withAnimation(DS.Motion.standard) { tacitFarmJoin = nil; tacitFromEarn = false } },
                                   have: ethOnEthereum)
                    .transition(.opacity)
            }
            if let pick = peerPick, privateMode == nil, open != .verb {
                PeerSendSheet(app: pick.app, handle: pick.handle, leave: {
                    // Its To line goes back to Send's To, on that app.
                    withAnimation(DS.Motion.standard) { peerPick = nil; peerApp = pick.app; to = pick.handle; open = .to }
                }, finished: {
                    // Done: Send again, empty (user, 2026-12-01).
                    withAnimation(DS.Motion.standard) { peerPick = nil; peerApp = nil; to = ""; resolved = nil; open = nil }
                }, draft: pick.amount)
                .transition(.opacity)
            }
            if let to = tacitSwapTo, privateMode == nil, open != .verb {
                TacitSwapSheet(to: to, leave: { withAnimation(DS.Motion.standard) { tacitSwapTo = nil } },
                               header: kindsShown ? AnyView(MoveDeckKinds(title: pageTitle(verb), kinds: verbKinds.sorted { kindWord($0).localizedStandardCompare(kindWord($1)) == .orderedAscending }.map { v in
                                   MoveKindTitle.Kind(id: kindWord(v), word: kindWord(v), on: v == verb) {
                                       withAnimation(DS.Motion.standard) { tacitSwapTo = nil }
                                       pickVerb(v)
                                   }
                               }, disabled: TacitSwap.shared.busy)) : nil,
                               have: ethOnEthereum)
                    .transition(.opacity)
            }
            if let from = poolsSwapFrom, privateMode == nil, open != .verb {
                PoolsSwapSheet(from: from, leave: { withAnimation(DS.Motion.standard) { poolsSwapFrom = nil } },
                               header: kindsShown ? AnyView(MoveDeckKinds(title: pageTitle(verb), kinds: verbKinds.sorted { kindWord($0).localizedStandardCompare(kindWord($1)) == .orderedAscending }.map { v in
                                   MoveKindTitle.Kind(id: kindWord(v), word: kindWord(v), on: v == verb) {
                                       withAnimation(DS.Motion.standard) { poolsSwapFrom = nil }
                                       pickVerb(v)
                                   }
                               }, disabled: PoolsSwap.shared.busy)) : nil)
                    .transition(.opacity)
            }
            if chatShown {
                MakePrivateChat(tokens: chatTokens, places: chatPlaces, held: chatHeldFigures, reading: !heldEverywhere, chosen: $chatToken, open: chatOpen,
                                read: chatRead(chatToken.flatMap { id in chatTokens.first { $0.id == id }?.symbol }),
                                pick: chatPick, go: chatGo, swap: { t in chatSwap(t) }, leave: { withAnimation(DS.Motion.standard) { chatLeave() } },
                                swapForTAC: { t in chatSwapForTAC(t) },
                                addCoSigner: {
                                    DSHaptic.selection()
                                    chrome.moveTray = false
                                    chrome.openYourAccount(at: FeedScreen.SecurityAnchor.account.id)
                                },
                                ratesReading: chatRatesReading)
                    .transition(.opacity)
                    .task {
                        chatRatesReading = true
                        await PrivateMoneyStore.shared.readYield(including: .ethereum)
                        chatRatesReading = false
                    }
            }
            if tacitOpen, privateMode == nil, open != .verb {
                TacitShieldSheet(leave: { withAnimation(DS.Motion.standard) { tacitOpen = false; tacitFromEarn = false } },
                                 header: tacitFromEarn ? earnKinds(.lend) : nil)
                    .transition(.opacity)
            }
            if aztecMode != nil, privateMode == nil, open != .verb {
                MoveAztecPrivateSentence(move: aztecMove, inTray: inTray, leave: { why in
                    withAnimation(DS.Motion.standard) {
                        aztecMode = nil
                        open = privateOnly ? nil : why == .pickRecipient ? .to : .with
                        if why == .pickRecipient { search = "" }
                    }
                }) { verbWord(title(.send)) }
                .transition(.opacity)
            }
            if privateMode != nil, open != .verb {
                MovePrivateSentence(move: privateMove, inTray: inTray, leave: { why in
                    withAnimation(DS.Motion.standard) {
                        privateMode = nil
                        // Its recipient opens Send's recipients; its "from"
                        // opens the token list, where private money is one
                        // of the rows (prd §1719).
                        open = privateOnly ? nil : why == .pickRecipient ? .to : .with
                        if why == .pickRecipient { search = "" }
                    }
                }) { verbWord(title(.send)) }
                .transition(.opacity)
            }
        }
        // Every sentence Move mounts leads its foot with the way back to
        // the menu (prd §1781): the verb in the sentence no longer opens it.
        .environment(\.moveBack, {
            withAnimation(DS.Motion.standard) { backToMenu() }
        })
        .animation(DS.Motion.standard, value: privateMode)
        .animation(DS.Motion.standard, value: aztecMode)
        .animation(DS.Motion.standard, value: railgunOpen)
        .animation(DS.Motion.standard, value: tacitOpen)
        .animation(DS.Motion.standard, value: peerPick)
        .animation(DS.Motion.standard, value: tacitOutOpen)
        .animation(DS.Motion.standard, value: tacitFarm)
        .animation(DS.Motion.standard, value: tacitSwapTo)
        .animation(DS.Motion.standard, value: poolsSwapFrom)
        .animation(DS.Motion.standard, value: verb)
    }

    /// **THE TITLE STAYS, THE ROWS PASS UNDER IT (prd §1892).** A page
    /// longer than the sheet (Swap's six rows, any page with the keys up)
    /// scrolled its name away and cut its top row against the grabber,
    /// which read as a fault; the foot already fades what passes under it
    /// (§1610), and the head now does the same.
    private var titlePinned: Bool { sentenceLow && open != .verb && !rawOpen }

    /// The verb's two kinds are drawn under the title (`verbKindRow`).
    private var kindsShown: Bool { verbKinds.count == 2 && stage == nil && receipt == nil }

    /// How far under the title its ground fades out.
    static let headFade: CGFloat = 16

    private var pinnedTitle: some View {
        MovePinnedHead(inTray: inTray) {
            word(pageTitle(verb), ink: DS.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// Scroll the page to its end once the foot has taken its new height.
    private func showLimitLine(_ reader: ScrollViewProxy) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(DS.Motion.standard) { reader.scrollTo("movePage", anchor: .bottom) }
        }
    }

    private var accountPage: some View {
        // The sentence stands at the top and never moves: a blank's choices
        // open under it, down toward the foot (§1442b, user: "it can't extend
        // up and then extend down ... this is just too jittery").
        GeometryReader { geo in
            ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if rawOpen {
                        rawPage
                            // Its last row clears the foot's back arrow.
                            .padding(.bottom, MoveDeck.footHeight)
                            .transition(.opacity)
                    } else if open == .verb {
                        // The menu stands under Move's own name (prd §1781).
                        // What was being filled is kept, and its verb's row
                        // goes back to it.
                        word(String(localized: "Move"), ink: DS.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        space(room: geo.size.height, inset: listReach(geo))
                            .padding(.top, DS.Space.s4)
                    } else {
                        // **THE SENTENCE STANDS STILL ON TOP (prd §1897 item
                        // 1).** It begins with the verb, so the page has no
                        // title; the facts stand under it on the page, and the
                        // deck (`deck`) on the panel under them.
                        // **NO SENTENCE WHILE CHOOSING (prd §1931).** It is
                        // still laid out, unseen, because the receipt's lines
                        // are read off its words (`sentenceBlanks`).
                        sentence
                            .onPreferenceChange(MoveSentenceBlanksKey.self) { sentenceBlanks = $0 }
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sentenceHeight = $0 }
                            .opacity(0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        // The facts are the deck's now (prd §1929).
                    }
                }
                .padding(.horizontal, Self.sideInset(inTray))
                .padding(.top, inTray ? DS.Space.s2 : DS.Space.s6)
                .padding(.bottom, DS.Space.s4)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .id("movePage")
            }
            // A limit order's line stands clear of the sentence: its four
            // lines leave less room than the rows and the line need, and
            // "Until Nov 22" wrapped under the foot's fade, half hidden.
            .onChange(of: limiting, initial: true) { _, now in
                guard now else { return }
                showLimitLine(reader)
            }
            .onChange(of: open) { _, now in
                guard now == nil, limiting else { return }
                showLimitLine(reader)
            }
            // The row a figure is typed in stands clear of the keys and the
            // foot (prd §1791): the system brings the cursor into view, and
            // the foot's fade then covered the row.
            .onChange(of: items.count) { was, now in
                guard now > was else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(250))
                    withAnimation(DS.Motion.standard) { reader.scrollTo("moveCurrentLine", anchor: .top) }
                }
            }
            .onChange(of: focus) { _, now in
                guard now == .amount else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    withAnimation(DS.Motion.standard) { reader.scrollTo("moveAmountRow", anchor: .center) }
                }
            }
            }
        }
        // **A LANDING RAINS (prd §1904 item 10, user: "rain is good if they
        // use the same rain our pull to refresh does"):** the pull's own
        // shower, over this page, once when a move lands.
        .overlay { TileRain(trigger: landedPulse, roster: [Self.rainSeat]) }
        // An open list reaches the sheet's bottom edge: past the tray's own
        // air and under the home bar (prd §1616 item 5).
        .ignoresSafeArea(.container, edges: reachesEdge ? .bottom : [])
        .padding(.bottom, reachesEdge ? -DSTray<EmptyView>.bottomPadding : 0)
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        // **THE DECK, ON HOME'S PANEL (prd §1900 item 1).** Where the move is
        // changed: its steps, what the step on asks, and the foot.
        // **THE RECEIPT IS THE PAGE (prd §1931).** It covers the unseen
        // sentence, edge to edge, from the top.
        .overlay { if open != .verb, !rawOpen { deck.transition(.opacity) } }
        // **RAW TRANSACTION HAS THE FOOT'S BACK ARROW (user, 2026-11-21:
        // "add the back arrow").** The deck, and its foot, step aside for
        // the page; the arrow stands where the deck's does, so the way back
        // is where it is on every other Move page, not only the grey "Move".
        .overlay(alignment: .bottom) {
            if rawOpen {
                MoveDeckFoot(back: {
                    withAnimation(DS.Motion.standard) { rawOpen = false }
                }) { EmptyView() }
                .padding(.horizontal, Self.sideInset(inTray))
                .background { DS.surfaceSheet.padding(.horizontal, inTray ? -DS.Space.s4 : 0).ignoresSafeArea(edges: .bottom) }
                .modifier(MoveFootClearance(inTray: inTray, intoBody: true))
                .transition(.opacity)
            }
        }
        // A network picked is read again; the first pass is `readHoldings`'
        // (prd §1586: Base was read twice on every open).
        .task(id: network.chainId) { if !heldBy.isEmpty { await readNetwork() } }
        // Never closed by a swipe while Face ID or the network has it.
        .interactiveDismissDisabled(stage != nil)
        // Two heights (prd §1681, §1681b): short when Move opens; the first
        // word's choices or the keys make it whole, and it stays whole —
        // coming back down at every pick was the jitter. Dragged short, what
        // was open closes, so a list never stands cut off in the short sheet.
        .onChange(of: open) { _, now in if now != nil { chrome.moveTall = true } }
        .onChange(of: focus) { _, now in if now != nil { chrome.moveTall = true } }
        // Every verb's page opens whole, as the private sends do (prd §1866
        // for Send; prd §1869 for the rest: Buy's Amount row stood under its
        // sentence in the short sheet).
        .onChange(of: verb, initial: true) { _, _ in if inTray { chrome.moveTall = true } }
        // **THE PAD IS WHOLE (prd §2076):** its keys stand on the foot, so a
        // short tray cut them off; the pad's page always opens tall.
        .onChange(of: padShown, initial: true) { _, on in if on, inTray, open != .verb { chrome.moveTall = true } }
        // A price typed over is no longer the preset it started as (prd §1683).
        .onChange(of: priceText) { if focus == .price { whenPreset = nil } }
        .onChange(of: chrome.moveTall) { _, tall in
            guard !tall, open != nil || focus != nil else { return }
            focus = nil
            withAnimation(DS.Motion.standard) { open = nil }
        }
        // EVERY Move opens on the verbs (prd §1736, amending §1681 item 4's
        // "once"): the menu of what Move does is seen each time, Swap's
        // sentence live above it, so a tap on a blank still goes straight on.
        // Only a plain open from the tab: a verb asked for, an arrival or a
        // private move has its verb already, and so has a draft a door
        // carried in. **A sentence Move kept comes back UNDER the verbs
        // (prd §1779, amending §1736's "or a sentence left half-filled"):**
        // it stands above the menu as Swap's does, a tap on any of its words
        // goes on with it, and every other verb is one tap away. Reopening
        // straight onto it hid the menu behind a word nobody knew to tap.
        .onAppear {
            // The phone's menu already asked which verb (prd §1852).
            if let raw = chrome.moveAsk, let v = Self.asked(raw) {
                chrome.moveAsk = nil
                // A sentence kept on another verb stays behind: Buy picked
                // after a half-filled Send opened Send (prd §1867).
                if let d = chrome.moveDraft, Self.page(d.verb) != Self.page(v) { chrome.moveDraft = nil }
                pickVerb(v)
                return
            }
            guard picksUpDraft, receipt == nil, stage == nil else { return }
            if let d = chrome.moveDraft, Date().timeIntervalSince(d.at) < 5 * 60, !d.kept { return }
            // **ON THE PHONE THE VERBS ARE THE MENU (prd §1852; user,
            // 2026-11-19, of the old list page: "this is old build").** A
            // door that opens Move with no verb raises the menu over the
            // page, never the list of verbs in the tray.
            if inTray, MoveMenu.rises {
                // Not while the tray is going: a page swiped away (Add, Take
                // out) mounts this for a moment, and it left the menu up.
                guard chrome.moveTray else { return }
                chrome.moveTray = false
                withAnimation(DS.Motion.standard) { chrome.moveMenu = true }
                return
            }
            open = .verb
        }
        .onDisappear { chrome.moveDraft = keptDraft }
        // **THE NEXT LIST OPENS BY ITSELF (prd §1782).** After a pick, the
        // first row still saying "Choose" opens its list, so a send is pick,
        // pick, pick with no row tapped in between. Only after a pick: a
        // list closed by its name, the keys raised, or a sheet made short
        // leaves the rows as they are.
        .onChange(of: open) { _, now in
            // A menu's pick waits for the menu to be gone (`menuGone`): the
            // next one cannot rise while it is still leaving (prd §1784).
            guard now == nil, advances, !menuUp else { return }
            advances = false
            Task { @MainActor in
                // The rows are read off the sentence, which draws the pick first.
                try? await Task.sleep(for: .milliseconds(280))
                advance()
            }
        }
        .alert("Name this address", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $nameDraft)
                .textInputAutocapitalization(.words)
            Button("Save") {
                let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let address = naming, !name.isEmpty else { return }
                AddressBook.shared.setName(name, for: address)
                // To says the name from now on, the tail beside it in the list.
                if let r = resolved, WalletWatch.sameAddress(r.address, address) {
                    resolved = Recipient(address: r.address, name: name, imitates: r.imitates)
                }
                CounterpartyRetitle.applyCurrentName(for: address, in: context)
                withAnimation(DS.Motion.standard) {
                    receipt?.names.removeAll { WalletWatch.sameAddress($0, address) }
                }
                DSHaptic.success()
                say(String(localized: "Named \(name)"))
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Next time it is one tap in To.")
        }
        .task {
            // The sentence finishes itself a moment after it lands (§1442j);
            // with Reduce Motion it is simply finished.
            guard fresh, !arrived else { return }
            if reduceMotion { arrived = true; return }
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(DS.Motion.standard) { arrived = true }
            DSHaptic.success()
        }
        .onChange(of: verb) { was, now in
            if fresh { withAnimation(DS.Motion.standard) { fresh = false; arrived = true } }
            if now == .buy { enterBuy() }
            if now == .deposit { enterDeposit() }
            if now == .sweep { enterSweep() }
            // Back from Receive: what was sent meanwhile is spendable.
            if was == .receive { Task { await readHoldings() } }
            // Details stays open across edits of the sentence, and closes
            // when the verb changes (prd §1509).
            details = false
            rawOpen = false
        }
        .onChange(of: open) { was, now in
            guard was == .to, now != .to else { return }
            if to.isEmpty, let before = toBefore {
                to = before.text
                resolved = before.resolved
            }
            toBefore = nil
            pastedTo = false
        }
        .onChange(of: resolved) { _, now in
            // A pasted address that resolved is the pick (prd §1586).
            guard pastedTo, open == .to, let now, now.imitates == nil else { return }
            pastedTo = false
            pick {}
        }
        .onChange(of: scenePhase) { _, now in
            // Face ID's own sheet passes through here (prd §1687: it rises at
            // the tap now): while the send prepares and signs it reads its own
            // balances, so nothing competes with it; back from the Signer's
            // wallet the page reads as before.
            if now == .active { Task { await readClipboard() } }
            if now == .active, stage == nil { Task { await reprice() } }
            if now == .active, stage != .preparing, stage != .signing, !heldBy.isEmpty {
                Task { await readHoldings() }
                if !YourAccountDemo.isDemo(account) { Task { [account, network] in await Chain.readAhead(account, on: network) } }
            }
        }
        // A move landing behind this page changes what it can spend: what
        // a swap just bought is there to pick (2026-12-15).
        .onChange(of: PrivateSendSteps.shared.away?.ok) { _, ok in
            if ok == true, stage == nil, !heldBy.isEmpty { Task { await readHoldings(); await readSettled() } }
        }
        // Tor connecting late reads what failed again, unasked (prd §1549).
        .onChange(of: TorStatus.shared.state) { _, now in
            if case .ready = now, !unread.isEmpty { Task { await readHoldings() } }
        }
        .task(id: quoteKey) {
            await requote()
            // The figure shown is priced again while the sentence stands
            // (prd §1966): signing always asks afresh, the sentence did not.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Chain.quoteLife))
                await reprice()
            }
        }
        .task(id: tagSwapKey) { await requoteTag() }
        .task(id: limitKey) { await readLimitPrices() }
        .task(id: orderShown?.uid) { await followOrder() }
        // What the account is on this network, read before the tap (prd §1602).
        .task(id: "\(network.chainId)|\(account)") {
            guard !YourAccountDemo.isDemo(account) else { return }
            await Chain.readAhead(account, on: network)
            // Kept fresh while Move is open, a minute before they would
            // lapse, never mid-send (prd §1610).
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Chain.factsLife - 60))
                guard !Task.isCancelled else { return }
                if stage == nil { await Chain.refreshFacts(account, on: network) }
            }
        }
        .task(id: crossingWatch?.id) { await watchCrossing() }
        .task(id: sweepKey) { await resweep() }
        .task(id: previewKey) { await repreview() }
        // The phone's own number for opening Move (prd §2007).
        .onAppear {
            guard let raised = chrome.moveRaisedAt else { return }
            chrome.moveRaisedAt = nil
            PerfReadings.record("MoveOpen", ms: Date().timeIntervalSince(raised) * 1000, note: "\(verb)")
        }
        .task(id: checkKey) { await recheck() }
        .task(id: "\(to)|\(zkMoneyFresh)") { await resolve() }
        // A deposit address's proof holds for its day, and how long the
        // operator watches one is unmeasured: one left standing ten minutes
        // is spent and asked for afresh (prd §1692).
        .task(id: paysZkMoney ? resolved?.address : nil) {
            guard paysZkMoney, let address = resolved?.address.lowercased() else { return }
            try? await Task.sleep(for: .seconds(600))
            guard !Task.isCancelled, resolved?.address.lowercased() == address else { return }
            zkMoneyUsed.insert(address)
            zkMoneyFresh += 1
        }
        .task(id: network.chainId) {
            // The light client stays synced while Move is open on Ethereum.
            guard network.chainId == ChainVerify.chainId else { return }
            while !Task.isCancelled {
                await ChainVerifyStore.warm()
                try? await Task.sleep(for: .seconds(ChainVerify.keepWarmEvery))
            }
        }
        .task {
            // What you hold opens the first list; Uniswap's lists, which only
            // For and a pasted contract need, follow (prd §1586).
            pickUpDraft()
            readRecentTo()
            Task { await readClipboard() }
            await readHoldings(shared: true)
            if Tokens.unsettled { Task { await readSettled() } }
            if with == nil, let id = draftWithID {
                with = heldBy[network.chainId]?.first { $0.id == id }
            }
            draftWithID = nil
            // Again (prd §1752): the row names its token by symbol alone, so
            // it is picked only when one token you hold there wears it; with
            // none or two, the amount goes too and the sentence asks.
            if let symbol = draftSymbol {
                let named = (heldBy[network.chainId] ?? []).filter { $0.token.symbol.caseInsensitiveCompare(symbol) == .orderedSame }
                if with == nil, named.count == 1 {
                    with = named[0]
                } else if with == nil {
                    amount = ""
                    inDollars = true
                }
            }
            draftSymbol = nil
            // A door that named its token answers the thread with it.
            if privateOnly, chatToken == nil, let w = with { chatToken = "\(network.chainId)|\(w.id)" }
            // A token a draft picked is on this network: Send asks no
            // network apart from its token (prd §1909).
            if verb == .send, with != nil { networkPicked = true }
            #if DEBUG || TESTS
            if Self.drafting {
                await readLists()
                draft()
            }
            #endif
            // **THE FIRST BLANK OPENS ITSELF (prd §1534, user: "make sure …
            // that its very easy to use").** Swap and Send landed as a grey
            // sentence and nothing said the words were the controls. With
            // money to spend and nothing picked, what you hold is shown —
            // shown, not chosen (§1438c), and with the keyboard down.
            openTokens()
            // No keyboard on its own: Move is a page, and a keyboard raised
            // on arrival covers the tab bar until it is swiped away (user,
            // 2026-10-19). A tap on the amount, or a token picked, raises it.
            if listedBy.isEmpty { await readLists() }
        }
    }

    // MARK: - The sentence

    /// **ONE RUNNING SENTENCE (prd §1466, user: "my brain tells me the gutter
    /// is better but my heart tells me the sentence is").** The gutter of
    /// §1442f is gone: the sentence is a flow of CLAUSES at one size — a
    /// number with its token, a small word with the value it introduces —
    /// that never split across a line. A value grows to the right and only
    /// the clauses after it move; a clause that stops fitting hops to the
    /// next line whole, animated. The money is one line of small print
    /// under it, never a column.
    static let clauseGap: CGFloat = 9

    /// A line under the sentence (the numbered kept list, the round-up
    /// rows): its small word inline, then its content, flush left.
    private func row<Value: View>(_ glue: String?, ink: Color = DS.textPrimary,
                                  @ViewBuilder _ value: () -> Value) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            if let glue {
                Text(verbatim: glue)
                    .dsText(.heading20)
                    .foregroundStyle(ink)
            }
            value()
        }
    }

    private var sentence: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            // What Add kept of the other verb stands over the sentence,
            // numbered, quieter than the sentence being filled (§1442c) —
            // on Receive and Buy; Swap and Send say it as a sentence of
            // its own (prd §1494).
            if receipt == nil, verb == .receive || verb == .buy || verb == .sweep, !keptLines.filter(showsKept).isEmpty {
                kept
                    .padding(.bottom, DS.Space.s4)
            }
            MoveFlow {
                // The verb is the sentence's first word (prd §1681): pink, it
                // opens the verbs as any word opens its choices. An arrival's
                // sentence has none until it has finished itself (§1442j); a
                // sentence after one Add kept leads with "Then swap" instead.
                if receipt == nil, thenWord == nil, !fresh || arrived {
                    // **THE VERB CHANGES TENSE WHERE IT STANDS (prd §1754):**
                    // "Send", "Sending" while it goes, then the receipt's
                    // "Sent", the last two in the pick's pink.
                    verbWord((stage == nil ? title(verb) : going(verb)) + (verbStops ? "." : ""),
                             ink: stage == nil ? MoveSentence.settledInk : DS.moveInk)
                        .contentTransition(.interpolate)
                }
                if let receipt {
                    receiptClauses(receipt)
                } else if emptyEverywhere, verb != .receive, verb != .deposit {
                    MovePhrase(nothingYet, ink: DS.textSecondary)
                } else {
                    switch verb {
                    case .swap:
                        otherSentence
                        swapClauses(lead: thenWord)
                    case .send:
                        otherSentence
                        sendClauses(lead: thenWord)
                    // While its places are listed, the sentence is the verb
                    // alone (prd §1901 item 4).
                    case .receive: if !receiveList { receiveClauses }
                    case .buy: buyClauses
                    case .sweep: sweepClauses
                    case .deposit: depositClauses
                    // Lend draws its own sentence over this one (prd §1674).
                    case .lend: EmptyView()
                    }
                }
            }
            // A clause hops to the next line as one piece, and the hop is a
            // move, never a snap: every change that can re-wrap the flow
            // animates it, typed digits included.
            .animation(DS.Motion.standard, value: layoutKey)
            // What is not picked is not in the sentence (prd §1791); its row
            // is still reported, from here.
            .background { Color.clear.preference(key: MoveSentenceBlanksKey.self, value: hiddenBlanks) }
            // Round-ups (prd §1452): the change, then what the whole send
            // comes to with it (user: "needs to be clear that the 5$ is
            // the total tx").
            // No Private switch in Send (prd §1700f item 11): the network list
            // is where the money is, the two private balances among it.
            // No Private switch in Receive either (prd §1719, retiring
            // §1560's): your private balance is a place in Receive's "on"
            // list, on Ethereum (a fresh address) and on Aztec.
            // The change and the total are rows of the ledger under the
            // sentence (prd §1754): `ledgerRows`.
            // The sentence says the move and is no control (prd §1781): no
            // word, figure or kept line in it takes a touch. The rows under
            // it do; the amount's field is focused from its row.
            .allowsHitTesting(false)
            // The hold fills it, left to right (prd §1904 item 6).
            .moveHoldFill()
        }
        .animation(DS.Motion.standard, value: verb)
        .animation(DS.Motion.standard, value: receipt)
    }

    /// Everything that can change where the flow breaks a line.
    private var layoutKey: String {
        [amount, with?.token.symbol ?? "", buy?.token.symbol ?? "", String(network.chainId),
         String(items.count), String(slot), to, resolved?.name ?? "", inDollars ? "$" : "",
         quote?.buyAmount ?? staleBack?.units ?? "", String(reach?.count ?? -1),
         buyGroup?.rawValue ?? "", buyProduct?.id ?? "", stage == nil ? "" : "going"].joined(separator: "|")
    }

    /// **A SWAP IS A SENTENCE (§1466, amends §1442g's "no and").** What you
    /// sell, joined as a list reads — commas between, "and" before the last
    /// — then "for" what you get, "on" the network.
    @ViewBuilder private func swapClauses(lead: String?) -> some View {
        let order = sellOrder
        ForEach(Array(order.enumerated()), id: \.element) { n, line in
            let join = Self.joiner(n, of: order.count)
            let glue = n == 0 ? lead : join.glue
            switch line {
            case .kept(let id): keptSellClause(id, glue: glue, trail: join.trail, leads: n == 0 && lead != nil)
            case .current: currentSellClauses(glue: glue, trail: join.trail, leads: n == 0 && lead != nil)
            }
        }
        // "Swap 0.01 ETH on Ethereum for USDC on Base." (prd §1555): both
        // networks are words, the first the one it leaves — always, so a
        // swap to another network is a choice you can see (prd §1600).
        // **THE NETWORK IS SAID ONCE (prd §1754, amending §1600's "always"):**
        // "Swap 0.005 ETH for 19.2 USDC on Base." The network it leaves is a
        // word only when it differs from the one it arrives on; the token
        // you pick names where it comes from, and the last word still opens
        // "Get <token> on". Before anything is picked the sentence is
        // "Swap token for token." and "now" is the ledger's When row.
        // **BOTH NETWORKS, ALWAYS (prd §1793, restoring §1600 over §1754's
        // "said once"):** "Swap $20 of USDC on Base for ETH on Ethereum."
        // Each token is said with where it is, so a swap to another
        // network reads as any other swap does.
        // Said once when both sides are on one network: "Swap 20 USDC for
        // ETH on Base." reads; "on Base for ETH on Base." does not.
        if networkPicked, buy == nil || buyHome != network { MoveClause(glue: String(localized: "on")) { originWord } }
        if buy != nil {
            MoveClause(glue: String(localized: "for")) { buyWord }
        } else if swapGap == .buy {
            MoveClause(glue: String(localized: "for")) { word(String(localized: "a token."), ink: DS.moveInk) }
        }
        if networkPicked, buy != nil { MoveClause(glue: String(localized: "on")) { destinationWord } }
        if whenSpoken { whenClause }
    }

    /// "when ETH is $4,042." ends the sentence only once a price is picked
    /// (prd §1754): at rest the sentence says nothing of when.
    private var whenSpoken: Bool { whenDrawn && when == .price }

    /// **A SEND IS THE SAME SENTENCE, PERSON BY PERSON (§1466, amends
    /// §1442h).** Each person's tokens, then "to" them; the next person's
    /// first token follows an "and" of its own.
    @ViewBuilder private func sendClauses(lead: String?) -> some View {
        let groups = sendGroups
        ForEach(Array(groups.enumerated()), id: \.element.id) { g, group in
            // The line being filled is drawn once it says something.
            let lines = group.lines.filter { $0 != .current || sellShown }
            ForEach(Array(lines.enumerated()), id: \.element) { n, line in
                let join = Self.joiner(n, of: lines.count)
                let first = n == 0 && g == 0
                let glue = first ? lead : n == 0 ? String(localized: "and") : join.glue
                switch line {
                case .kept(let id): keptSellClause(id, glue: glue, trail: join.trail, leads: first && lead != nil)
                case .current: currentSellClauses(glue: glue, trail: join.trail, leads: first && lead != nil)
                }
            }
            // Nothing of the line is picked yet and the token is the gap.
            if group.hasCurrent, lines.isEmpty, sendGap == .with {
                MoveClause(glue: g == 0 ? lead : String(localized: "and")) {
                    word(String(localized: "a token"), ink: DS.moveInk)
                }
            }
            // **PUBLIC IS SAID (prd §1904 item 8, user: "the word public is
            // important for privacy and security and users need to be
            // aware"):** where the money leaves from, once, after what goes.
            if g == 0, sellShown || !lines.isEmpty {
                MoveClause(glue: String(localized: "from")) {
                    word(String(localized: "your public account"), ink: MoveSentence.settledInk)
                }
            }
            if !group.hasCurrent || toShown {
                MoveClause(glue: String(localized: "to")) {
                    if group.hasCurrent {
                        toWord
                    } else {
                        word(group.name ?? "", ink: MoveSentence.settledInk)
                    }
                }
            } else if sendGap == .to {
                MoveClause(glue: String(localized: "to")) {
                    // An address, never "someone": it may not be a person (prd §1889).
                    word(String(localized: "an address") + (networkPicked ? "" : "."), ink: DS.moveInk)
                }
            }
        }
        if networkPicked {
            MoveClause(glue: String(localized: "on")) { networkWord }
        } else if sendGap == .network {
            MoveClause(glue: String(localized: "on")) { word(String(localized: "a network."), ink: DS.moveInk) }
        }
    }

    /// **A SECOND MOVE IS A SECOND SENTENCE (prd §1494, user: "this should
    /// turn into two separate sentences if someone is adding a second swap
    /// or send").** What Add kept of the other verb reads first, as a
    /// sentence of its own — its verb grey, as the receipt's is — and the
    /// one being filled starts a new line with "Then": "Swap 0.0004 ETH for
    /// ≈ 0.99 USDC. Then send $5 of USDC to ana.eth on Base." The network
    /// is said once, at the end: one transaction is on one network. Hold a
    /// kept line to take it out.
    @ViewBuilder private var otherSentence: some View {
        let pieces = otherPieces
        ForEach(Array(pieces.enumerated()), id: \.offset) { n, piece in
            MoveClause(glue: piece.glue, glueInk: n == 0 ? DS.textSecondary : MoveSentence.glueInk) {
                MoveWord(piece.text + (n == pieces.count - 1 ? "." : ""), ink: DS.textPrimary)
            }
            .contextMenu {
                Button(role: .destructive) {
                    withAnimation(DS.Motion.standard) {
                        items.removeAll { piece.ids.contains($0.id) }
                        slot = min(slot, items.count)
                    }
                    DSHaptic.selection()
                } label: { Label("Remove", systemImage: "trash") }
            }
            .disabled(stage != nil)
            .transition(.opacity.combined(with: .offset(y: -8)))
        }
    }

    /// The other verb's sentence as clauses, so it wraps as this one does:
    /// each token once with its amounts summed, joined as a list reads, then
    /// "for ≈ what comes back" or "to whom". A piece removes its group.
    private var otherPieces: [(glue: String?, text: String, ids: [UUID])] {
        func amount(_ units: String, _ token: Op.Token) -> String { Self.figure(units, decimals: token.decimals) + " " + token.symbol }
        var out: [(glue: String?, text: String, ids: [UUID])] = []
        if verb == .send {
            let swaps = keptSwaps
            let buys = swaps.reduce(into: [Op.Token]()) { if !$0.contains($1.buy) { $0.append($1.buy) } }
            for (b, buyToken) in buys.enumerated() {
                let group = swaps.filter { $0.buy == buyToken }
                let ids = group.map(\.id)
                let sells = group.reduce(into: [Op.Token]()) { if !$0.contains($1.sell) { $0.append($1.sell) } }
                for (n, sell) in sells.enumerated() {
                    let units = group.filter { $0.sell == sell }.reduce("0") { Op.sum($0, $1.amount) }
                    let join = Self.joiner(n, of: sells.count)
                    out.append((n == 0 ? (b == 0 ? String(localized: "Swap") : String(localized: "and")) : join.glue,
                                amount(units, sell) + (join.trail ?? ""), ids))
                }
                let back = group.reduce("0") { Op.sum($0, $1.quote.buyAmount) }
                out.append((String(localized: "for"), "≈ " + amount(back, buyToken), ids))
            }
        } else if verb == .swap {
            let sends = keptSends
            var at = 0
            while at < sends.count {
                let to = sends[at].to
                var end = at
                while end < sends.count, WalletWatch.sameAddress(sends[end].to, to) { end += 1 }
                let group = Array(sends[at..<end])
                let ids = group.map(\.id)
                for (n, p) in group.enumerated() {
                    let join = Self.joiner(n, of: group.count)
                    out.append((n == 0 ? (at == 0 ? String(localized: "Send") : String(localized: "and")) : join.glue,
                                amount(p.amount, p.token) + (join.trail ?? ""), ids))
                }
                out.append((String(localized: "to"), sends[at].toName ?? YourAccount.short(to), ids))
                at = end
            }
        }
        return out
    }

    /// "Then send" or "Then swap", when the other verb's sentence stands
    /// before this one; nil when this is the only sentence.
    private var thenWord: String? {
        let other = verb == .swap ? !keptSends.isEmpty : !keptSwaps.isEmpty
        guard other else { return nil }
        return verb == .swap ? String(localized: "Then swap") : String(localized: "Then send")
    }

    // MARK: - Sweep (prd §1537)

    /// What the sentence says with nothing to spend anywhere.
    private var nothingYet: String {
        switch verb {
        case .swap, .buy, .sweep: String(localized: "needs money first.")
        case .send, .receive, .deposit, .lend: String(localized: "needs money first.")
        }
    }

    /// **SWEEP IS A SENTENCE TOO (prd §1537):** "3 tokens under $1 for
    /// ≈ 0.0004 ETH on Base." The line is round-ups' own menu, $1 or $5; ETH
    /// is what comes back, so it is a word, not a choice; the network is the
    /// sentence's own blank. What is swept and what stays is listed under it.
    @ViewBuilder private var sweepClauses: some View {
        if sweepsNothing {
            // An empty sweep says so, never "Nothing under $1 for ETH",
            // which reads as an order (user: "as in leave nothing?"); the
            // line under it keeps the $1 menu.
            MoveClause { word(String(localized: "Nothing to sweep"), ink: DS.textPrimary) }
            MoveClause(glue: String(localized: "on")) { networkWord }
        } else {
            sweepAmountClauses
        }
    }

    /// **"SWEEP 2 TOKENS UNDER $1 INTO ETH ON BASE." (prd §1799).** It says
    /// what it does: tokens under a line, into ETH. The line is a row
    /// ("Tokens under"), as every choice is; what comes back is the line
    /// "You get" under the rows, dollars first.
    @ViewBuilder private var sweepAmountClauses: some View {
        MoveClause { word(sweepCountWord, ink: DS.textPrimary) }
        MoveClause(glue: String(localized: "under")) {
            blank("$\(sweepUnder)", ink: MoveSentence.settledInk, .under, label: Text("Sweep what is under $\(sweepUnder)"))
        }
        MoveClause(glue: String(localized: "into")) { word(Op.eth.symbol, ink: DS.textPrimary) }
        MoveClause(glue: String(localized: "on")) { networkWord }
    }

    /// The line's choices, $1 or $5.
    private var underList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(DustSweep.choices, id: \.self) { step in
                // The token rows' anatomy: a 30pt lead, the word in the
                // rows' column (2026-12-08, user: "is this indenting good";
                // the lines stood at the page's edge with no lead, over
                // tokens that had one).
                listRow("$\(step)", symbol: "dollarsign", picked: sweepUnder == step, home: true) {
                    pick {
                        sweepUnder = step
                        DustSweep.under = step
                    }
                }
            }
            // What falls under the line, each swept or staying and why: a
            // tap leaves one out or puts it back (2026-12-08; they stood
            // under the slip, a third size of mark on one page).
            if let plan = sweepPlan, !plan.rows.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(plan.rows) { row in sweepRow(row) }
                }
                .padding(.top, MoveDeck.sectionAir)
            }
        }
        // On the fields' edge, as Swap's lists stand under theirs.
        .padding(.horizontal, MovePad.inset)
    }

    /// The network is read and nothing on it would be swept.
    private var sweepsNothing: Bool {
        guard let plan = sweepPlan else { return false }
        return (sweepPricing ? plan.sweeps.count : sweepItems.count) == 0
    }

    /// "Everything" until the network is read, then what is swept.
    private var sweepCountWord: String {
        // Lower case mid-sentence (user, 2026-11-19, of "Sweep Everything").
        guard let plan = sweepPlan else { return String(localized: "everything") }
        let swept = sweepPricing ? plan.sweeps.count : sweepItems.count
        if swept == 1, let only = plan.sweeps.first { return only.symbol }
        return String(localized: "\(swept) tokens")
    }

    /// "≈ 0.0004 ETH" once the pools have priced it: short here, exact in Details.
    private var sweepBackWord: String {
        let back = sweepBack
        guard !sweepPricing, DustSweep.isPositive(back) else { return Op.eth.symbol }
        return "≈ " + Self.short(back, decimals: Op.eth.decimals) + " " + Op.eth.symbol
    }

    /// The ETH the sweep's quotes return, in wei.
    private var sweepBack: String {
        DustSweep.total(sweepItems.compactMap { if case .swap(let s) = $0 { s.quote.buyAmount } else { nil } })
    }

    /// The network's fee is more than the sweep returns (user: "and yes
    /// ethereum too"): said under the rows, and the verb dims.
    private var sweepFeeNote: String? {
        guard verb == .sweep, !sweepItems.isEmpty, let fee = networkFeeUSD else { return nil }
        let back = ethPrice.flatMap { DustSweep.dollars(sweepBack, decimals: Op.eth.decimals, price: $0) }
        guard !DustSweep.worthSigning(backUSD: back, feeUSD: fee) else { return nil }
        return String(localized: "\(network.name)'s fee, \(Self.money(fee)), is more than this sweep returns")
    }

    /// Under the sentence: each token, swept or staying and why, then the
    /// small print and Details. A swept token's tap leaves it out of this
    /// sweep, and a second tap puts it back; a staying one says why.
    @ViewBuilder private var sweepLine: some View {
        if !networkPicked {
            EmptyView()
        } else if !YourAccountSwap.supported(network) {
            Text("Swaps are not on \(network.name)").dsText(.body20).foregroundStyle(DS.textSecondary)
        } else if let plan = sweepPlan {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                if plan.rows.isEmpty {
                    Text("No tokens under \(Text(verbatim: "$\(sweepUnder)"))")
                        .dsText(.body20).foregroundStyle(DS.textSecondary)
                }
                // What is swept is the receipt's first rows, in the deck (prd
                // §1916): under the sentence it ran under the deck's edge.
                ledger(door: offersDetails)
                if let note = failNote ?? shownPreview?.refusal ?? sweepFeeNote {
                    Text(verbatim: note).dsText(.body20).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if heldBy[network.chainId] == nil {
            readingLine
        }
    }

    private func sweepRow(_ row: DustSweep.Row) -> some View {
        let h = row.holding
        let worth = h.usd.map { Self.money($0) }
        // A swept token names its exchange (prd §1539): "$0.42 · On Aerodrome".
        let exchange = sweepItems.lazy.compactMap { item -> String? in
            guard case .swap(let s) = item, (s.sell.contract?.lowercased() ?? s.sell.symbol) == h.id else { return nil }
            return s.quote.exchange.map(YourAccountSwap.on)
        }.first
        // Every row's dollars stand at the trailing edge (prd §1799); a
        // swept one's line names its exchange, a staying one's says why.
        // **THE ONE MOVE ROW (2026-12-08, user: "make sure you look at
        // sweep too"):** the token's row as Swap's and Send's lists draw it,
        // its grey words beside its name on one line; it was the name over
        // its line, two lines where every other token in Move is one.
        return Button {
            switch row.stay {
            case nil:
                withAnimation(DS.Motion.standard) { _ = sweepLeftOut.insert(h.id) }
                DSHaptic.selection()
            case .leftOut:
                withAnimation(DS.Motion.standard) { _ = sweepLeftOut.remove(h.id) }
                DSHaptic.selection()
            case .some(let stay):
                say(Self.sweepWhy(stay, h.symbol))
            }
        } label: {
            TokenRowLabel(symbol: h.symbol, line: row.stay.map(Self.sweepWords) ?? exchange, figure: worth, grid: true)
                // A token that stays is left out of this sweep.
                .opacity(row.stay != nil ? 0.4 : 1)
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [h.symbol, row.stay.map(Self.sweepWords) ?? exchange, worth].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityAddTraits(.isButton)
        .disabled(stage != nil)
        .accessibilityHint(row.stay == nil ? Text("Leaves it out of this sweep")
                           : row.stay == .leftOut ? Text("Puts it back in this sweep") : Text("Says why it stays"))
    }

    /// Why a token stays, in the row's grey line.
    static func sweepWords(_ stay: DustSweep.Stay) -> String {
        switch stay {
        case .noPrice: String(localized: "No price")
        case .notVerified: String(localized: "Not on Uniswap's list")
        case .roundUps: String(localized: "Holds your round-ups")
        case .nextSweep: String(localized: "In the next sweep")
        case .noRoute: String(localized: "No pool trades it")
        case .costsMore: String(localized: "Costs more than it returns")
        case .leftOut: String(localized: "Left out")
        }
    }

    /// The same, said in full when the row is tapped.
    static func sweepWhy(_ stay: DustSweep.Stay, _ symbol: String) -> String {
        switch stay {
        case .noPrice: String(localized: "Nothing prices \(symbol), so nothing says it is under the line")
        case .notVerified: String(localized: "\(symbol) is not on Uniswap's list, and selling it would run its own contract")
        case .roundUps: String(localized: "Your round-ups wait in \(symbol) until your next send sets them aside")
        case .nextSweep: String(localized: "Ten tokens a sweep: \(symbol) goes in the next one")
        case .noRoute: String(localized: "No pool here trades \(symbol) for ETH")
        case .costsMore: String(localized: "The pools would pay back less than half of what \(symbol) is worth")
        case .leftOut: String(localized: "Tap to put \(symbol) back")
        }
    }

    /// What the sweep sells, in dollars, for the small print.
    private var sweepSoldPrint: String? {
        guard let plan = sweepPlan else { return nil }
        let ids = Set(sweepItems.compactMap { item -> String? in
            if case .swap(let s) = item { return s.sell.contract?.lowercased() ?? s.sell.symbol }
            return nil
        })
        let usd = plan.sweeps.filter { ids.contains($0.id) }.compactMap(\.usd).reduce(0, +)
        return usd > 0 ? String(localized: "\(Self.money(usd)) in all") : nil
    }

    /// What this sweep sells, in dollars: the ledger's Total (prd §1754).
    private var sweepSoldUSD: Double? {
        guard let plan = sweepPlan else { return nil }
        let ids = Set(sweepItems.compactMap { item -> String? in
            if case .swap(let s) = item { return s.sell.contract?.lowercased() ?? s.sell.symbol }
            return nil
        })
        let usd = plan.sweeps.filter { ids.contains($0.id) }.compactMap(\.usd).reduce(0, +)
        return usd > 0 ? usd : nil
    }

    /// Face ID's words for a sweep: what it sells and what it buys.
    private func sweepFaceIDWords(_ batch: [Chain.Item]) -> String {
        batch.count == 1 ? faceIDWords(batch) : String(localized: "Sweep \(batch.count) tokens into ETH")
    }

    /// Sweep opens on the network list when none is picked (§1534's first
    /// blank, applied): a sweep is one network's.
    private func enterSweep() {
        details = false
        if !networkPicked, !heldBy.isEmpty {
            withAnimation(DS.Motion.standard) { open = .network; search = "" }
        }
    }

    /// The sweep is read again whenever what it would take changes.
    private var sweepKey: String {
        guard verb == .sweep, networkPicked, receipt == nil, let held = heldBy[network.chainId] else { return "" }
        let holds = held.map { "\($0.id)=\($0.units)" }.sorted().joined(separator: ",")
        return [String(network.chainId), String(sweepUnder), sweepLeftOut.sorted().joined(separator: ","), holds,
                String(listedBy[network.chainId]?.count ?? 0)].joined(separator: "|")
    }

    /// What is under the line, sorted by `DustSweep.plan`, then priced off
    /// the pools one token at a time, all at once, and judged: a token with
    /// no pool, or whose ETH is worth less than half of it, stays.
    private func resweep() async {
        let key = sweepKey
        guard !key.isEmpty else {
            sweepPlan = nil
            sweepItems = []
            sweepPricing = false
            return
        }
        let net = network
        let held = heldBy[net.chainId] ?? []
        guard YourAccountSwap.supported(net) else {
            sweepPlan = DustSweep.Plan(sweeps: [], stays: [])
            sweepItems = []
            sweepPricing = false
            return
        }
        let listed = listedBy[net.chainId] ?? []
        let bought = Set(Tokens.remembered(on: net).compactMap { $0.contract?.lowercased() })
        let dollar = Op.dollar(on: net).contract?.lowercased()
        let holdings = held.map { h -> DustSweep.Holding in
            let contract = h.token.contract?.lowercased()
            let isDollar = contract != nil && contract == dollar
            // On Uniswap's list, or a swap here bought it; the dollar is the account's own.
            let boughtHere = contract.map { bought.contains($0) } ?? false
            let verified = listed.contains { $0.onList && $0.id == h.id }
            return DustSweep.Holding(symbol: h.token.symbol, contract: h.token.contract, decimals: h.token.decimals,
                                     units: h.units, usd: h.usd, trusted: isDollar || boughtHere || verified,
                                     isDollar: isDollar)
        }
        let waiting = RoundUps.setting.on && DustSweep.isPositive(RoundUpsPot.owed)
        let plan = DustSweep.plan(holdings, under: sweepUnder, roundUpsWaiting: waiting, leftOut: sweepLeftOut)
        withAnimation(DS.Motion.standard) {
            sweepPlan = plan
            sweepItems = []
            sweepPricing = !plan.sweeps.isEmpty
        }
        guard !plan.sweeps.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        let tokens = Dictionary(held.map { ($0.id, $0.token) }, uniquingKeysWith: { first, _ in first })
        let owner = account
        var quotes: [String: YourAccountSwap.Quote] = [:]
        await withTaskGroup(of: (String, YourAccountSwap.Quote?).self) { group in
            for h in plan.sweeps {
                guard let token = tokens[h.id] else { continue }
                let units = h.units, id = h.id
                group.addTask { @MainActor in
                    let q = try? await Chain.swapQuote(net, sell: token, buy: Op.eth, amount: units, account: owner)
                    return (id, q)
                }
            }
            for await (id, q) in group { if let q { quotes[id] = q } }
        }
        guard !Task.isCancelled, key == sweepKey else { return }
        let judged = DustSweep.judged(plan, back: { quotes[$0]?.buyAmount }, ethPrice: ethPrice)
        let swaps: [Chain.Item] = judged.sweeps.compactMap { h in
            guard let token = tokens[h.id], let q = quotes[h.id] else { return nil }
            return .swap(Chain.Swap(network: net, sell: token, buy: Op.eth, amount: h.units, quote: q))
        }
        withAnimation(DS.Motion.standard) {
            sweepPlan = judged
            sweepItems = swaps
            sweepPricing = false
        }
        #if DEBUG
        NSLog("moveSweep| %@ under=$%d swept=%d stays=%d", net.name, sweepUnder, swaps.count, judged.stays.count)
        for row in judged.rows {
            NSLog("moveSweep| %@ | %@ | %@", row.holding.symbol, row.holding.usd.map { Self.money($0) } ?? "-",
                  row.stay.map(Self.sweepWords) ?? "swept")
        }
        #endif
    }

    @ViewBuilder private var receiveClauses: some View {
        if fresh {
            MoveClause {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    word(arrived ? String(localized: "Ready") : String(localized: "Your account"),
                         ink: arrived ? DS.textSecondary : DS.textPrimary)
                    if arrived {
                        // Never a copy without its network (prd §1488): the
                        // address opens the network list, and a pick there
                        // ends the arrival on Receive's own sentence.
                        // A word (prd §1781): the foot's Copy asks for the
                        // network, and opens its list.
                        word(YourAccount.short(account), ink: DS.textPrimary)
                            .accessibilityLabel(Text("Your address, \(account)"))
                            .transition(.asymmetric(insertion: .offset(y: 28).combined(with: .opacity), removal: .opacity))
                    }
                }
            }
            reachClauses
        } else {
            // **THE NETWORK IS PICKED, ALWAYS (prd §1486, user: "your address
            // is the same on other EVM chains … we should have them pick the
            // chain no matter what").** Until it is, the address is a word,
            // not a copy: a tap asks for the network first.
            MoveClause(glue: String(localized: "at")) {
                // A word (prd §1781): the foot's Copy copies it, and the
                // Network row picks where.
                word(YourAccount.short(account), ink: networkPicked ? MoveSentence.settledInk : DS.textPrimary)
                    .accessibilityLabel(Text("Your address, \(account)"))
            }
            MoveClause(glue: String(localized: "on")) { receiveNetworkWord }
        }
    }

    // MARK: - Receive's three addresses (prd §1803)

    /// **PAY THE GAS (prd §1779).** Send's own sentence, filled: a little ETH
    /// from your account to the one-time address that is waiting, yours to
    /// confirm like any send.
    private func payGas(_ address: String, _ eth: String) {
        withAnimation(DS.Motion.standard) {
            verb = .send
            network = Op.ethereum
            networkPicked = true
            to = address
            inDollars = false
            amount = eth
            open = nil
        }
        Task {
            await readNetwork()
            with = (heldBy[Op.ethereum.chainId] ?? []).first { $0.token.symbol.caseInsensitiveCompare("ETH") == .orderedSame }
        }
    }

    /// **A RECEIVE ROW'S WORDS (prd §1929):** its name, then each line (what
    /// it takes, where) at the fact rung, one line each, with air between
    /// rows; the body rung wrapped them into the next row.
    static func receiveLabel(_ name: String, nameInk: Color = DS.textPrimary, lines: [String],
                             lineInk: Color = DS.textSecondary) -> some View {
        // **NO MARK (prd §1929, user: "i don't think we can show these icons
        // … b/c they are also tokens"):** the places' logos are their tokens',
        // so a row is its words, as on Home.
        HStack(alignment: .center, spacing: MoveDeck.leadGap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).dsText(.heading20).foregroundStyle(nameInk).lineLimit(1)
                ForEach(lines, id: \.self) { line in
                    Text(verbatim: line).dsText(.label15).foregroundStyle(lineInk).lineLimit(1).minimumScaleFactor(0.85)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, DS.Space.s2)
        .frame(minHeight: receiveRow)
        .accessibilityElement(children: .combine)
    }

    /// The ways in from outside, each a door with its chevron (prd §1824).
    /// The one gap between Receive's places and doors (prd §1901 item 4).
    static let placeGap: CGFloat = DS.Space.s4


    /// A way in from outside: its words, and the chevron that says it opens.
    private func receiveDoor(_ name: String, sub: String? = nil) -> some View {
        // **A DOOR SAYS IT OPENS (prd §1929, amending §1272 for Receive; user:
        // "put a chevron … so user knows it is tappable and goes to another
        // screen"):** beside rows that copy, the one that opens a screen
        // wears the chevron.
        HStack(spacing: DS.Space.s2) {
            Self.receiveLabel(name, lines: sub.map { $0.components(separatedBy: "\n") } ?? [])
            Image(systemName: "chevron.right").dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.textTertiary)
                .frame(width: DS.Hit.min, height: DS.Hit.min, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    /// Every Receive row's height (prd §1916).
    static let receiveRow: CGFloat = 64

    /// **THE ADDRESS, ONE QUIET LINE (prd §1884, amending §1586; user: "the
    /// way the address looks makes it read busy").** A tap copies it, as the
    /// foot does.
    private func addressBlock(_ address: String) -> some View {
        Button { copy() } label: { AddressLine(address: address) }
        .buttonStyle(RowPress())
        .accessibilityLabel(Text(verbatim: address))
        .accessibilityHint(Text("Copies the address"))
    }


    /// Receive's one blank (prd §1486): the list it opens is your own
    /// networks.
    private var receiveNetworkWord: some View {
        Group {
            if networkPicked {
                blank(network.name + ".", ink: MoveSentence.settledInk, .elsewhere, label: Text("On \(network.name), change"))
            } else {
                blank(String(localized: "a network."), ink: DS.textTertiary, .elsewhere, empty: true, label: Text("Pick a network"))
            }
        }
    }

    /// Where this phone can receive (§1442k): only the networks it can use
    /// the account on, as clauses so the line wraps between them.
    @ViewBuilder private var reachClauses: some View {
        if let reach {
            MovePhrase(YourAccountReach.words(reach), glue: String(localized: "on"), ink: DS.textPrimary)
        } else {
            MoveClause(glue: String(localized: "on")) { word("…", ink: DS.textTertiary) }
        }
    }

    /// "Swapped 0.004 USDC for 12.3 AERO on Base." — the verb rolls to the
    /// past, the ≈ resolves to what was paid out. The receipt in the
    /// sentence's own grammar (§1442l, §1466): the past tense leads the
    /// first clause, grey; every value white.
    @ViewBuilder private func receiptClauses(_ r: Receipt) -> some View {
        ForEach(Array(r.lines.enumerated()), id: \.offset) { n, line in
            MovePhrase(line.text, glue: n == 0 ? r.past : line.glue,
                       // The past tense wears the pick's pink (prd §1754).
                       glueInk: n == 0 ? DS.moveInk : line.starts ? DS.textSecondary : MoveSentence.glueInk, ink: DS.textPrimary,
                       breaks: line.starts)
                .transition(.opacity.combined(with: .offset(y: 8)))
        }
    }

    /// **THE SENTENCE'S ONE SIZE (prd §1501).** Every word of every Move
    /// sentence, and of the create flow, wears it; nothing picks another.
    /// `heading34` since prd §1679 (was `heading52`): the verbs, the sentence,
    /// its choices and the foot are one size, a screen's name in the app.
    /// **THREE INKS (prd §1731):** a word you have settled is white, the
    /// one being asked is `DS.moveInk`, and what is still to come — an
    /// empty blank, a small word — is grey. Nothing dims: the open word is
    /// the only pink one, so it needs no help standing out (retires
    /// §1616's step-back).
    static var settledInk: Color { DS.textPrimary }
    /// **THE SMALL WORDS ARE GREY, WHAT YOU PICKED IS WHITE AND BOLD (prd
    /// §1917, amending §1888's one ink and regular weight; user, 2026-11-20,
    /// of the canvas "Move, next round": "i like all your suggestions").**
    /// The sentence reads as Home does: the figures and names you chose
    /// stand out, the words joining them step back.
    static var glueInk: Color { DS.textSecondary }
    static let rung: DSTextStyle = .sentence32
    /// A choice is the Wallet's own row (prd §1731, retiring §1681's
    /// heading24): the name at `body20` over its line at `subhead15`, the
    /// figure at `price20`, so a token reads here as it does in Holdings.
    static let choiceRung: DSTextStyle = .heading20
    /// A choice's mark: the Wallet's list size (prd §1681, was 44).
    static let listMark: CGFloat = MoveDeck.lead
    /// How many of your book To lists before you type (prd §2016): the list
    /// fits its screen, and the field finds everyone else.
    static let toRestContacts = 2
    /// A choice's row, at least: the word and its line with air (prd §1681).
    /// Move's list rows, the Wallet's 40pt pitch (prd §1984).
    static let listRowHeight: CGFloat = MoveDeck.rowHeight
    /// The space between a phrase's words, as a share of the size: Figtree's
    /// own space advance (measured 0.231em, Figtree Bold).
    static let wordSpace: CGFloat = 0.231

    /// A quote's figure for the sentence: three significant figures, whole
    /// above a hundred — "24.9 USDC", "0.00104 ETH", "1,235 USDC". The ≈ and
    /// the exact figure are the print line's (§1479), so the sentence's
    /// clauses stay short.
    static func short(_ units: String, decimals: Int) -> String {
        let v = Double(Op.display(units, decimals: decimals, places: min(decimals, 12))) ?? 0
        if v == 0 { return "0" }
        if v >= 100 { return v.formatted(.number.precision(.fractionLength(0))) }
        return v.formatted(.number.precision(.significantDigits(1...3)))
    }

    private func word(_ text: String, ink: Color) -> some View {
        MoveWord(text, ink: ink)
    }

    /// A word that opens its choices under the sentence.
    /// `lit` is the blank whose list lights the word; a word that opens
    /// another's list (an unanswerable "when") stays its own colour.
    /// A blank's tap, the word's in the sentence and its row's under it (prd
    /// §1779): the same refusals, the same list.
    private func tapBlank(_ which: Blank) {
        // One transaction is one network: with lines kept, the word says
        // so rather than doing nothing (prd §83).
        if which == .network, !items.isEmpty {
            say(String(localized: "One transaction is one network. Sign this one first"))
            return
        }
        if which == .destination, !items.isEmpty {
            say(String(localized: "A swap to another network goes alone"))
            return
        }
        // Nowhere else to arrive: the word says so rather than opening a
        // list of one (prd §83, §1600).
        if which == .destination, destinations.count < 2 {
            say(String(localized: "Swaps on \(network.name) stay on \(network.name)"))
            return
        }
        if which == .buy, lockedBuy != nil {
            say(String(localized: "One token for the whole swap"))
            return
        }
        // **THE AMOUNT'S ROW RAISES THE KEYS (prd §1892, retiring §1781's
        // list of sums):** the figure is typed large in the row and its
        // sums stand under it (`amountChips`), one screen where there were two.
        if which == .amount {
            withAnimation(DS.Motion.standard) { if open != nil { open = nil } }
            focus = .amount
            DSHaptic.selection()
            return
        }
        // A token tapped before a network opens the tokens of every
        // network, each row naming its own; picking one picks both
        // (§1442a, user: "i clicked token and network came up").
        withAnimation(DS.Motion.standard) {
            if open == which { open = nil } else {
                open = which
                search = ""
                // To opens on the whole book, the person above first
                // ("Same as above", §1442h): what the line carried is a
                // choice there, not a filter.
                if which == .to {
                    toBefore = (to, resolved)
                    to = ""
                    resolved = nil
                }
                // Every list opens with the keyboard down, so it has the
                // room to the foot; its search row raises the keys (§1442b).
                focus = nil
            }
        }
        DSHaptic.selection()
    }

    /// **A WORD OF THE SENTENCE THAT CAN CHANGE (prd §1781, amending §1438:
    /// user, 2026-11-13, "i don't think anything in the sentence should be
    /// tappable", "the user has to choose from the stuff below it").** It is
    /// drawn as a word and is no control. What it would have opened is a row
    /// under the sentence instead: every such word reports itself here
    /// (`MoveSentenceBlanksKey`), and `choiceRowList` draws one row for each,
    /// so a sentence can never hold a choice that has no row.
    private func blank(_ text: String, ink: Color, _ which: Blank, lit: Blank? = nil, empty: Bool = false, label: Text) -> some View {
        let lit = lit ?? which
        return word(text, ink: open == lit ? DS.moveInk : ink)
            // `empty` is said by the caller: two tertiary inks made apart do
            // not compare equal, and the To row read "address" for it.
            .preference(key: MoveSentenceBlanksKey.self,
                        value: [MoveSentenceBlank(opens: which, names: lit, text: text, empty: empty)])
            // A pick rises into its blank from the list under it (§1438b).
            .transition(.asymmetric(insertion: .offset(y: 28).combined(with: .opacity), removal: .opacity))
    }

    /// The amount's word, reported as a blank is: its row is Amount.
    private func amountBlank(dollars: Bool) -> some View {
        let shown = dollars ? "$" + amount : [amount, with?.token.symbol ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        return Color.clear.preference(key: MoveSentenceBlanksKey.self,
                                      value: [MoveSentenceBlank(opens: .amount, names: .amount, text: shown, empty: amount.isEmpty)])
    }

    // MARK: - The receipt (§1442g)

    enum SellLine: Hashable { case kept(UUID), current }

    private var keptSwaps: [Chain.Swap] {
        items.compactMap { if case .swap(let s) = $0 { s } else { nil } }
    }

    private var keptSends: [Op.Payment] {
        items.compactMap { if case .send(let p) = $0 { p } else { nil } }
    }

    /// The numbered kept lines show only the other verb's: this verb's are
    /// the receipt's own lines.
    private func showsKept(_ line: (id: String, words: String, ids: [UUID])) -> Bool {
        switch verb {
        case .swap: line.id.hasPrefix("to|")
        case .send: line.id.hasPrefix("for|")
        case .receive, .buy, .sweep, .deposit, .lend: true
        }
    }

    /// The kept swaps in order, the line being filled at its slot.
    private var sellOrder: [SellLine] {
        var lines = keptSwaps.map { SellLine.kept($0.id) }
        lines.insert(.current, at: min(slot, lines.count))
        return lines
    }

    /// One person's part of a send: their lines, in order, together.
    struct SendGroup: Identifiable {
        let id: String
        var lines: [SellLine]
        let address: String?
        let name: String?
        var hasCurrent: Bool
    }

    /// The send's lines, the one being filled at its slot, gathered into
    /// runs that go to the same address (§1442h). The line being filled
    /// joins the run before it when it goes to the same person; a new
    /// person, or none yet, starts a group of its own.
    private var sendGroups: [SendGroup] {
        let sends = keptSends
        var order = sends.map { SellLine.kept($0.id) }
        order.insert(.current, at: min(slot, order.count))
        var groups: [SendGroup] = []
        for line in order {
            let address: String?
            let name: String?
            switch line {
            case .kept(let id):
                guard let p = sends.first(where: { $0.id == id }) else { continue }
                address = p.to.lowercased()
                name = p.toName ?? YourAccount.short(p.to)
            case .current:
                address = resolved?.address.lowercased()
                name = nil
            }
            if let last = groups.last, let address, last.address == address {
                groups[groups.count - 1].lines.append(line)
                if line == .current { groups[groups.count - 1].hasCurrent = true }
            } else {
                let key: String
                switch line {
                case .kept(let id): key = id.uuidString
                case .current: key = "current"
                }
                groups.append(SendGroup(id: key, lines: [line], address: address, name: name, hasCurrent: line == .current))
            }
        }
        return groups
    }

    private func dollars(of group: SendGroup) -> Double? {
        let parts: [Double] = group.lines.compactMap { line in
            switch line {
            case .kept(let id): keptSends.first { $0.id == id }.flatMap(sentDollars)
            case .current: currentDollars
            }
        }
        let sum = parts.reduce(0, +)
        return sum > 0 ? sum : nil
    }

    private func sentDollars(_ p: Op.Payment) -> Double? {
        price(of: p.token).map { Op.dollars(p.amount, decimals: p.token.decimals, price: $0) }
    }

    /// How many people a send goes to, once it is more than one.
    private var peopleCount: Int {
        Set(sendGroups.compactMap(\.address)).count
    }

    private func price(of token: Op.Token) -> Double? {
        held.first { $0.token == token }?.price
    }

    private func soldDollars(_ s: Chain.Swap) -> Double? {
        price(of: s.sell).map { Op.dollars(s.amount, decimals: s.sell.decimals, price: $0) }
    }

    private var currentDollars: Double? {
        guard let with, let units, let p = with.price else { return nil }
        return Op.dollars(units, decimals: with.token.decimals, price: p)
    }

    /// What the whole swap sells, or the whole send sends, in dollars: the
    /// receipt's total.
    private var soldDollarsTotal: Double? {
        let kept = verb == .send ? keptSends.compactMap(sentDollars) : keptSwaps.compactMap(soldDollars)
        let parts = kept + (currentDollars.map { [$0] } ?? [])
        let sum = parts.reduce(0, +)
        return sum > 0 ? sum : nil
    }

    /// What the swap buys as drawn: the quote, or while the next one is
    /// asked the last one, held (`staleBack`). Drawing reads this; the
    /// signed amounts read `buyTotal`, which a held figure never reaches.
    private var shownBack: (units: String, held: Bool)? {
        if let total = buyTotal { return (total, false) }
        guard pricing, let buy, let kept = staleBack, kept.id == buy.id else { return nil }
        return (kept.units, true)
    }

    /// What the whole swap buys: every kept quote plus the line being filled.
    private var buyTotal: String? {
        let amounts = keptSwaps.map(\.quote.buyAmount) + (quote.map { [$0.buyAmount] } ?? [])
        guard !amounts.isEmpty else { return nil }
        return amounts.reduce("0") { Op.sum($0, $1) }
    }

    /// How a list reads inside a sentence: a comma after each but the last
    /// two, "and" before the last.
    static func joiner(_ n: Int, of count: Int) -> (glue: String?, trail: String?) {
        (count > 1 && n == count - 1 ? String(localized: "and") : nil,
         count > 2 && n < count - 2 ? "," : nil)
    }

    /// The line being filled: the amount with its token, one clause; typed
    /// in dollars, "of <token>" is the clause after it.
    @ViewBuilder private func currentSellClauses(glue: String?, trail: String?, leads: Bool = false) -> some View {
        // **WHAT IS NOT PICKED IS NOT SAID (prd §1791).** No "token", no
        // "0": the figure appears when there is one, the token when it is
        // picked, and the clause not at all until one of them is.
        let stop = trail ?? (sellStops ? "." : nil)
        let split = inDollars && !amount.isEmpty && with != nil
        if sellShown, with != nil, sendGap == .amount || swapGap == .amount {
            // The amount is the gap: "an amount of USDC" (prd §1805).
            MoveClause(glue: glue, glueInk: leads ? DS.textSecondary : MoveSentence.glueInk) {
                word(String(localized: "an amount"), ink: DS.moveInk)
                    .background { amountBlank(dollars: inDollars) }
            }
            .layoutValue(key: FlowBreak.self, value: leads)
            MoveClause(glue: String(localized: "of"), trail: stop) { withWord }
        } else if sellShown {
            MoveClause(glue: glue, glueInk: leads ? DS.textSecondary : MoveSentence.glueInk, trail: split ? nil : stop) {
                // The figure and its token wrap between them when the two are
                // wider than a line ("1234567.89" over "USDC"), never truncate.
                MoveClauseLayout(spacing: 8) {
                    if !amount.isEmpty { amountFigure(dollars: inDollars) }
                    if with != nil, !split { withWord }
                }
                .background { amountBlank(dollars: inDollars) }
            }
            .layoutValue(key: FlowBreak.self, value: leads)
            if split {
                MoveClause(glue: String(localized: "of"), trail: stop) { withWord }
            }
        }
    }

    /// The line being filled says something: a token, or a figure.
    private var sellShown: Bool { with != nil || !amount.isEmpty }

    /// Someone to send to is typed or found.
    private var toShown: Bool { resolved != nil || !to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// The line being filled ends the sentence: nothing picked follows it.
    private var sellStops: Bool {
        switch verb {
        // A gap's clause follows it (prd §1805): the stop is that clause's.
        case .send: sendGap == nil && !networkPicked && !toShown
        case .swap: !networkPicked && buy == nil
        default: false
        }
    }

    /// **"SEND." (prd §1791).** The verb is the whole sentence until
    /// something is picked, and carries its full stop.
    private var verbStops: Bool {
        guard stage == nil, receipt == nil, thenWord == nil, !emptyEverywhere, items.isEmpty else { return false }
        switch verb {
        case .send: return !sellShown && !toShown && !networkPicked
        case .swap: return !sellShown && buy == nil && !networkPicked
        case .buy: return buyBare
        // The three addresses say it all, and "on network." is not said
        // before one is picked (prd §1803: no half-finished sentence).
        case .receive: return receiveList || (!networkPicked && !fresh)
        default: return false
        }
    }

    /// **RECEIVE OPENS ON ALL THREE ADDRESSES (prd §1803, user: "all three at
    /// once is better b/c then its one less tap").** Until a page or another
    /// network is taken.
    private var receiveList: Bool {
        // Not "no network picked": Send's pick is the same state, and
        // Receive opens on its addresses whatever Send last asked.
        verb == .receive && receipt == nil && stage == nil && !fresh
    }

    /// The networks your one public address is good on from this device
    /// (§1442k): what it can follow, else all of them.
    private var receiveNetworks: [Op.Network] {
        if let reach, !YourAccountReach.isAll(reach) { return reach }
        return Op.networks.filter { !$0.isTest }
    }

    /// Spend with nothing picked or typed.
    private var buyBare: Bool { amount.isEmpty && buyGroup == nil && buyProduct == nil && with == nil }

    /// The rows of what the sentence does not say yet: each is still a
    /// choice, so each still reports itself (`choiceRowList`).
    private var hiddenBlanks: [MoveSentenceBlank] {
        guard receipt == nil, !(emptyEverywhere && verb != .receive && verb != .deposit) else { return [] }
        func hole(_ b: Blank) -> MoveSentenceBlank { MoveSentenceBlank(opens: b, names: b, text: "", empty: true) }
        var out: [MoveSentenceBlank] = []
        switch verb {
        case .send:
            if !toShown { out.append(hole(.to)) }
            if with == nil { out.append(hole(.with)) }
            if !sellShown { out.append(hole(.amount)) }
        case .swap:
            if with == nil { out.append(hole(.with)) }
            if !sellShown { out.append(hole(.amount)) }
            if buy == nil { out.append(hole(.buy)) }
        case .buy:
            if let g = buyGroup, buyProduct != nil {
                out.append(MoveSentenceBlank(opens: .group, names: .group, text: g.title, empty: false))
            }
            if buyGroup == nil { out.append(hole(.group)) }
            if buyProduct == nil { out.append(hole(.merchant)) }
            if !networkPicked { out.append(hole(.network)) }
            else if buyBare { out.append(MoveSentenceBlank(opens: .network, names: .network, text: network.name, empty: false)) }
            if with == nil { out.append(hole(.with)) }
            if amount.isEmpty { out.append(hole(.amount)) }
        case .deposit:
            if amount.isEmpty { out.append(hole(.amount)) }
            if depositSeller == nil { out.append(hole(.depositNetwork)) }
        case .sweep:
            if sweepsNothing {
                out.append(MoveSentenceBlank(opens: .under, names: .under, text: "$\(sweepUnder)", empty: false))
            }
        default: break
        }
        return out
    }

    /// The amount as the sentence says it: a figure, never a field. It is
    /// typed in its row (prd §1791).
    private func amountFigure(dollars: Bool) -> some View {
        // **THE FIGURE IS TYPED IN THE SENTENCE (prd §1904 item 3):** a pink
        // caret after it while the keys are up, so the typing is where it reads.
        HStack(alignment: .center, spacing: 2) {
            word((dollars ? "$" : "") + amount, ink: MoveSentence.settledInk)
                .monospacedDigit()
                .contentTransition(.numericText())
            // Send's and Swap's caret is the hero figure's (prd §1917).
            if focus == .amount, !heroShown { MoveCaret().transition(.opacity) }
        }
    }

    /// The deck draws the amount as its hero (`unitLine`, prd §1917).
    private var heroShown: Bool { focus == .amount && with != nil && (verb == .send || verb == .swap) }

    /// A kept line: tap it to edit it in place, hold it to remove it.
    @ViewBuilder private func keptSellClause(_ id: UUID, glue: String?, trail: String?, leads: Bool = false) -> some View {
        let line: (amount: String, token: Op.Token)? = {
            if let s = keptSwaps.first(where: { $0.id == id }) { return (s.amount, s.sell) }
            if let p = keptSends.first(where: { $0.id == id }) { return (p.amount, p.token) }
            return nil
        }()
        if let s = line {
            MoveClause(glue: glue, glueInk: leads ? DS.textSecondary : MoveSentence.glueInk, trail: trail) {
                word(Self.figure(s.amount, decimals: s.token.decimals) + " " + s.token.symbol, ink: MoveSentence.settledInk)
            }
            .layoutValue(key: FlowBreak.self, value: leads)
            .contentShape(Rectangle())
            .onTapGesture { edit(id) }
            .contextMenu {
                Button(role: .destructive) { remove(id) } label: { Label("Remove", systemImage: "trash") }
            }
            .accessibilityElement(children: .combine)
            .dsCardLead(Text("Edits this line")) { edit(id) }
            .accessibilityAction(named: Text("Remove")) { remove(id) }
            .transition(.opacity.combined(with: .offset(y: -8)))
        }
    }

    /// A kept line tapped: it becomes the line being filled, where it stands;
    /// a finished line that was being filled is kept in its place.
    private func edit(_ id: UUID, focusing: Bool = true) {
        guard stage == nil, let at = items.firstIndex(where: { $0.id == id }) else { return }
        let token: Op.Token, units: String
        switch items[at] {
        case .swap(let s): token = s.sell; units = s.amount
        case .send(let p): token = p.token; units = p.amount
        }
        let sent: Op.Payment? = { if case .send(let p) = items[at] { return p } else { return nil } }()
        withAnimation(DS.Motion.standard) {
            var index = at
            if let pending = pendingItem {
                let into = min(slot, items.count)
                items.insert(pending, at: into)
                if into <= index { index += 1 }
            }
            items.remove(at: index)
            slot = index
            if let h = held.first(where: { $0.token == token }) { with = h }
            inDollars = false
            amount = Op.display(units, decimals: token.decimals, places: token.decimals)
            // A sent line carries its person back into the sentence.
            if let sent {
                // Its deposit address was never paid: the line holds it again.
                zkMoneyUsed.remove(sent.to.lowercased())
                to = sent.toName ?? sent.to
                resolved = Recipient(address: sent.to, name: sent.toName, imitates: nil)
            }
            open = nil
        }
        DSHaptic.selection()
        if focusing { focus = .amount }
    }

    private func remove(_ id: UUID) {
        guard stage == nil, let at = items.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(DS.Motion.standard) {
            items.remove(at: at)
            if slot > at { slot -= 1 }
        }
        DSHaptic.selection()
    }

    /// The verbs Move offers here, A–Z in the reader's language (prd §1547).
    private var offeredVerbs: [Verb] {
        // Five (prd §1852): gift cards are Buy's and Sweep is Swap's, each
        // picked on its own page (`verbKinds`).
        Verb.allCases.filter { $0 != .buy && $0 != .sweep && ($0 != .lend || AaveLend.on) }
            .sorted { title($0).localizedStandardCompare(title($1)) == .orderedAscending }
    }

    /// **THE VERB IS THE SENTENCE'S FIRST WORD (prd §1681, retiring the
    /// verbs' own line, §1438a, and its scroll, §1679 item 2).** Pink, as
    /// every word that changes is; a tap opens the verbs under the sentence.
    /// The verb while its move is under way (prd §1754).
    private func going(_ v: Verb) -> String {
        switch v {
        case .swap: String(localized: "Swapping")
        case .send: String(localized: "Sending")
        case .sweep: String(localized: "Sweeping")
        case .buy: String(localized: "Buying")
        case .receive, .deposit, .lend: title(v)
        }
    }

    private func verbWord(_ text: String, ink: Color = MoveSentence.settledInk) -> some View {
        blank(text, ink: ink, .verb, label: Text("\(text), change what Move does"))
            .disabled(stage != nil || privateMove.acting || lendMove.acting)
    }

    /// Lend's own word, which its sentence leads with (prd §1674).
    private var lendWord: String {
        let done = if case .done = lendMove.stage { true } else { false }
        return switch (lendMove.mode, done) {
        // **EARN SAYS EARN (prd §1901, the user: "you have 'lend' on the
        // screen but it is now Earn").**
        case (.lend, false): String(localized: "Earn with")
        case (.lend, true): String(localized: "Earning with")
        case (.takeBack, false): String(localized: "Take back")
        case (.takeBack, true): String(localized: "Took back")
        }
    }

    /// The verbs as Move's list rows (prd §1681): a glyph and the verb, no
    /// line under it (a verb says what it does); the current one pink.
    /// **THE WHOLE MENU, A–Z, AT ONE SIZE (prd §1781, restoring §1547 and
    /// retiring §1779's ranking and its Make private; user, 2026-11-13:
    /// "the row of move verbs needs to stay alphabetical. it's confusing if
    /// not", "we want to see that entire menu", and of Make private, "its
    /// still confusing").** Private is a place, not a verb: Send's To leads
    /// with your private balance and your private account, and From offers
    /// them where money is.
    private var verbList: some View {
        VStack(alignment: .leading, spacing: 0) {
            // **THE MENU IS WORDS AT THE SENTENCE'S SIZE (prd §1805, retiring
            // §1681's and §1737's glyphs):** a verb says what it does, and
            // the one pressed grows toward the title it becomes.
            ForEach(offeredVerbs, id: \.self) { v in
                Button { pickVerb(v) } label: {
                    Text(verbatim: title(v)).dsText(MoveSentence.rung)
                        .foregroundStyle(DS.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MoveVerbPress())
            }
        }
    }

    private func pickVerb(_ v: Verb) {
        // **THE KEYS DO NOT FOLLOW YOU TO ANOTHER PAGE (the 2026-12-08 walk:
        // Tokens' open amount stayed up on Gift cards, asking how much
        // before what).** The new page opens on its first step still to
        // answer (`.task(id: verb)`).
        if v != verb, focus != nil { focus = nil }
        // Make private's thread is Send's alone: another verb, and Send after it, is whole.
        if v != .send { privateOnly = false; chatToken = nil }
        if v != .swap { privateAfterSwap = nil }
        PrivateCompare.shared.send = nil
        if v != .send { PrivateCompare.shared.chat = nil }
        withAnimation(DS.Motion.standard) {
            open = nil
            guard v != verb || receipt != nil || privateMode != nil || aztecMode != nil || railgunOpen || tacitOpen || tacitOutOpen || tacitFarm != nil || tacitSwapTo != nil || poolsSwapFrom != nil || peerPick != nil else { return }
            privateMode = nil
            peerPick = nil
            railgunOpen = false
            tacitOpen = false
            tacitOutOpen = false
            tacitFarm = nil
            tacitSwapTo = nil
            poolsSwapFrom = nil
            tacitFromEarn = false
            aztecMode = nil
            verb = v
            receipt = nil
            takeOnlyChoices()
        }
        openTokens()
        // Gift cards asks what before how much: Category opens on arrival.
        if v == .buy, verb == .buy, buyProduct == nil, buyGroup == nil, open == nil {
            withAnimation(DS.Motion.standard) { open = .group; search = "" }
        }
        DSHaptic.selection()
    }

    /// **THE TOKENS ARE OPEN ON ARRIVAL (prd §1913, user, 2026-11-19:
    /// "default to open each menu that shows the tokens. so for send with
    /// in swap from").** Send lands on With and Swap on From whenever the
    /// verb is picked, from the menu or its chips, not only on Move's first
    /// appearance (§1534): what you hold is shown, never chosen (§1438c).
    private func openTokens() {
        guard open == nil, focus == nil, with == nil, receipt == nil, stage == nil,
              verb == .swap || verb == .send,
              heldBy.values.contains(where: { !$0.isEmpty }) else { return }
        withAnimation(DS.Motion.standard) { open = .with; search = "" }
    }

    /// What For holds that could leave instead: the For token in your
    /// account on its network, so the swap can turn round (prd §1913).
    private var flipHeld: Tokens.Held? {
        guard verb == .swap, items.isEmpty, stage == nil, receipt == nil, crossTo == nil,
              let with, let buy, buy.token != with.token else { return nil }
        // One network only: a swap that arrives elsewhere is Across's, and
        // turned round it would be another route.
        let home = buyHome
        return heldBy[home.chainId]?.first { $0.token == buy.token && $0.units != "0" }
    }

    /// **SWAP'S FLIP (prd §1913, a pick since §1915):** From and For change places, each on its
    /// own network; dollars typed stand, a token's units go with it.
    private func flipSides() {
        guard let was = with, let held = flipHeld else { return }
        let from = network
        let home = buyHome
        let back = (listedBy[from.chainId] ?? []).first { $0.token == was.token }
            ?? Tokens.Listed(token: was.token, name: was.token.symbol, onList: true)
        withAnimation(DS.Motion.standard) {
            network = home
            networkPicked = true
            buyOn = home == from ? nil : from
            choose(held)
            buy = back
            destinationPicked = true
            quote = nil
        }
    }

    private func title(_ v: Verb) -> String {
        switch v {
        case .swap: String(localized: "Swap")
        case .send: String(localized: "Send")
        case .receive: String(localized: "Receive")
        // A gift card reads "Buy a $50 Amazon card" (prd §1897 item 8).
        case .buy: String(localized: "Buy")
        case .sweep: String(localized: "Sweep")
        case .deposit: String(localized: "Buy")
        case .lend: String(localized: "Earn")
        }
    }

    /// The page's name: a verb's two kinds share one (prd §1852).
    /// **EARN'S TITLE OVER TACIT'S SHEETS (prd §2005).** Opened from Earn,
    /// Make private is Deposit and back to public is Withdraw: Earn goes
    /// home, and the other verb opens Tacit's other sheet.
    /// Over a farm's Withdraw (prd §2006): Earn goes home, Deposit to
    /// Earn's own Deposit, where the farms are listed; Withdraw is this page.
    /// Into a farm (2026-12-08) the same title stands, Deposit on: Withdraw
    /// goes to Earn's own Withdraw, where the farms you are in are listed.
    private func farmKinds(_ on: LendMove.Mode) -> AnyView {
        func leave(home: Bool, mode: LendMove.Mode) {
            withAnimation(DS.Motion.standard) {
                tacitFarm = nil; tacitFarmJoin = nil; tacitFromEarn = false
                lendMove.mode = mode
                lendMove.home = home
            }
        }
        // **ONE TITLE, ITS KINDS UNDER IT (design pass D22):** "Earn
        // Deposit Withdraw" wrapped to three title lines here (walked
        // 2026-12-17); Earn is the title, as on Earn's own pages, and Back
        // goes home.
        return AnyView(MoveDeckKinds(title: String(localized: "Earn"), kinds: [
            MoveKindTitle.Kind(id: "lend", word: String(localized: "Deposit"), on: on == .lend) {
                if on != .lend { leave(home: false, mode: .lend) }
            },
            MoveKindTitle.Kind(id: "takeBack", word: String(localized: "Withdraw"), on: on == .takeBack) {
                if on != .takeBack { leave(home: false, mode: .takeBack) }
            },
        ], disabled: on == .lend ? TacitFarmJoin.shared.busy : TacitFarmOut.shared.inFlight))
    }

    private func earnKinds(_ on: LendMove.Mode) -> AnyView {
        AnyView(MoveDeckKinds(title: String(localized: "Earn"), kinds: [
            MoveKindTitle.Kind(id: "lend", word: String(localized: "Deposit"), on: on == .lend) {
                withAnimation(DS.Motion.standard) { tacitOutOpen = false; tacitFarm = nil; tacitPayTo = nil; tacitOpen = true }
            },
            MoveKindTitle.Kind(id: "takeBack", word: String(localized: "Withdraw"), on: on == .takeBack) {
                withAnimation(DS.Motion.standard) { tacitOpen = false; tacitPayTo = nil; tacitElse = nil; tacitOutOpen = true }
            },
        ], disabled: PrivateSendSteps.shared.run?.isRunning == true))
    }

    /// **MAKE PRIVATE'S THREAD STANDS OVER SEND (2026-12-17):** while no
    /// place's page is open over it.
    private var chatShown: Bool {
        privateOnly && verb == .send && privateMode == nil && aztecMode == nil && !railgunOpen && !tacitOpen && open != .verb
    }

    /// Your public tokens on every network, biggest first, as From lists
    /// them (no airdrop spam, no dust).
    private var chatTokens: [MakePrivateChat.Token] {
        Op.networks.flatMap { n in
            (heldBy[n.chainId] ?? [])
                .filter { !Self.looksLikeSpam($0, on: n, listed: listedBy[n.chainId]) && ($0.usd.map { $0 >= 0.01 } ?? true) }
                .map { h in (n, h) }
        }
        .sorted { ($0.1.usd ?? -1) > ($1.1.usd ?? -1) }
        .map { n, h in
            MakePrivateChat.Token(id: "\(n.chainId)|\(h.id)", symbol: h.token.symbol, network: n.name, onEthereum: n == Op.ethereum,
                                  figure: h.usd.map { Self.money($0, whole: true) } ?? Op.spoken(left(h), decimals: h.token.decimals))
        }
    }

    /// The same tokens as Send's list draws them: by network, the richest
    /// network first, each row its mark, its dollars and its amount.
    private var chatPlaces: [MoveTokenPlace] {
        let tokens = chatTokens
        let byNet = Dictionary(grouping: tokens.compactMap { t in chatHeld(t.id).map { (t, $0.0, $0.1) } }, by: { $0.2.chainId })
        return byNet.values
            .map { rows in (rows, rows.reduce(0.0) { $0 + ($1.1.usd ?? 0) }) }
            .sorted { $0.1 > $1.1 }
            .compactMap { rows, _ -> MoveTokenPlace? in
                guard let net = rows.first?.2 else { return nil }
                return MoveTokenPlace(id: "chat|\(net.chainId)", title: net.name, choices: rows.map { t, h, n in
                    MoveTokenChoice(id: t.id, symbol: h.token.symbol, network: n.name, badge: Self.networkMark(n),
                                    sub: t.figure, line: h.usd == nil ? nil : Op.spoken(left(h), decimals: h.token.decimals),
                                    picked: chatToken == t.id) {
                        DSHaptic.selection()
                        // The answered row, tapped again, asks again.
                        if chatToken == t.id {
                            withAnimation(DS.Motion.standard) { chatToken = nil }
                        } else {
                            chatToken = t.id
                            chatPick(t)
                        }
                    }
                })
            }
    }

    /// A private row's grey line in Send's To: its network, and once the
    /// rows are compared, what it earns (or the answer to the choice picked)
    /// in Make private's words. A Privacy Pools rate not read yet is left
    /// out under Earns rather than said as unread.
    private func privateLine(_ place: PrivatePlaces.Place, base: String?, picked: String?, comparing: Bool) -> String? {
        guard let picked else { return base }
        let read = chatRead(picked)
        guard comparing else {
            // One place: its network, and its rate where one is read.
            let earns = place == .pools && (read.poolsRate ?? 0) > 0 ? PrivatePlaces.earns(.pools, symbol: picked, read: read) : nil
            return [base, earns].compactMap { $0 }.joined(separator: " · ").nilIfEmpty
        }
        // Compared, the line is the answer alone: From already names the
        // network, and a second clause wrapped the row.
        return sendTopic.map { PrivatePlaces.answer($0, place, symbol: picked, read: read) ?? String(localized: "Couldn't check") }
            ?? PrivatePlaces.earns(place, symbol: picked, read: read)
    }

    /// Each private place's balance, the figure Send's To prints beside it.
    private var chatHeldFigures: [PrivatePlaces.Place: String] {
        guard !BalancePrivacy.shared.hidden else { return [:] }
        let totals = yourPlaceTotals
        let starfish = TacitStarfish.shared.held.compactMap { TacitStarfish.shared.usd($0) }.reduce(0, +)
        let usd: [PrivatePlaces.Place: Double?] = [
            .aztec: totals["aztec"], .pools: totals["pools"], .railgun: totals["railgun"],
            .tacit: totals["tacit"].map { max(0, $0 - starfish) }, .starfish: starfish,
        ]
        return usd.compactMapValues { placeFigure($0) }
    }

    /// The held token and its network behind a thread token's id.
    private func chatHeld(_ id: String) -> (Tokens.Held, Op.Network)? {
        let parts = id.split(separator: "|", maxSplits: 1)
        guard parts.count == 2, let chain = Int(parts[0]), let net = Op.networks.first(where: { $0.chainId == chain }),
              let h = heldBy[chain]?.first(where: { $0.id == String(parts[1]) }) else { return nil }
        return (h, net)
    }

    /// Your answer: the token goes in hand, as From's tap puts it, and no
    /// list opens under the thread.
    private func chatPick(_ t: MakePrivateChat.Token) {
        guard let (h, net) = chatHeld(t.id) else { return }
        takeToken(h, on: net)
        open = nil
        focus = nil
    }

    /// A place, tapped: its own page, the token in hand.
    private func chatGo(_ place: PrivatePlaces.Place, _ t: MakePrivateChat.Token) {
        chatPick(t)
        switch place {
        case .aztec: goAztec(.deposit)
        case .pools: goPrivate(.deposit)
        case .railgun: goRailgun(.deposit, contract: with?.token.contract)
        case .starfish:
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { open = nil; chrome.moveStarfish = t.symbol }
        case .tacit where t.symbol.uppercased() == "ETH":
            sendToTacitPool()
        case .tacit:
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { open = nil; tacitOpen = true }
        }
    }

    /// Tacit (V1)'s pool deposit address on Ethereum, when this account's
    /// Tacit reading has one: ETH sent there moves into the pool.
    private var tacitPoolAddress: String? {
        guard TacitAccount.shared.connected, let r = TacitAccount.shared.reading, !r.receive.isEmpty,
              r.receiveNetwork == nil || r.receiveNetwork == Op.ethereum.name else { return nil }
        return r.receive
    }

    /// **ETH INTO TACIT IS A SEND (2026-12-18).** Tacit's page moves TAC;
    /// ETH goes to its pool's deposit address, so Send opens with To filled:
    /// Tacit, that address. The token in hand stays.
    private func sendToTacitPool() {
        guard let address = tacitPoolAddress else { return }
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) {
            privateOnly = false
            chatToken = nil
            to = "Tacit"
            resolved = Recipient(address: EIP55.checksum(address), name: "Tacit", imitates: nil)
            open = nil
            focus = nil
        }
    }

    /// From the thread, a token Tacit does not take: Swap on Ethereum, TAC
    /// as what you get. Its landing offers Tacit's Make private
    /// (`TacitAfterSwap`).
    private func chatSwapForTAC(_ t: MakePrivateChat.Token) {
        chatPick(t)
        privateOnly = false
        chatToken = nil
        privateAfterSwap = nil
        pickVerb(.swap)
        guard let tac = YourAccountTokens.appTokens[1]?.first?.token else { return }
        buy = Tokens.Listed(token: tac, name: tac.symbol, onList: true)
        buyOn = nil
    }

    /// The places this phone can move into, as Send offers them.
    private var chatOpen: PrivatePlaces.Open {
        PrivatePlaces.Open(aztec: (YourAccountKey.address != nil || DemoMode.isActive) && AztecProver.isAvailable,
                           pools: PrivateMove.available, railgun: RailgunPocket.available,
                           tacit: TacitAccount.shared.connected, tacitETH: tacitPoolAddress != nil,
                           tacitNeedsCoSigner: !DemoMode.isActive && TacitAccount.shared.reading != nil && YourAccountFacts.coSigners.isEmpty)
    }

    /// The figures the thread says, read live; the demo's are Receive's.
    private func chatRead(_ symbol: String?) -> PrivatePlaces.Read {
        let pools = ReceiveWords.Pools.current
        let store = PrivateMoneyStore.shared
        let sym = (symbol ?? "").uppercased()
        let rate: Double? = DemoMode.isActive
            ? (sym == "ETH" ? pools.ethRate : PrivateMove.isDollar(sym) ? pools.usdcRate : nil)
            : store.yieldRate(symbol: sym)
        let tacit = TacitAccount.shared
        return PrivatePlaces.Read(poolsRate: rate, poolsVettingBps: store.vettingBps(symbol: sym),
                                  poolsLeast: pools.leastWords, tacitRate: tacit.reading.flatMap { tacit.earnRate($0) },
                                  starfishRate: TacitStarfish.shared.rate(PrivatePlaces.becomeDAI.contains(sym.uppercased()) ? "DAI" : sym))
    }

    /// To Swap from the thread: off Ethereum, the same token on Ethereum
    /// filled in as what you get, and the plan kept for the receipt. A token
    /// no place takes opens Swap with only From filled.
    private func chatSwap(_ t: MakePrivateChat.Token) {
        chatPick(t)
        privateOnly = false
        chatToken = nil
        pickVerb(.swap)
        guard !t.onEthereum, let h = with else { privateAfterSwap = nil; return }
        privateAfterSwap = t.symbol
        let from = network, on = Op.ethereum
        buyOn = on
        buy = equivalent(h.token, from: from, to: on)
        // Ethereum's list read first where the token is not ETH or dollars.
        if buy == nil {
            Task { @MainActor in
                if listedBy[on.chainId] == nil { listedBy[on.chainId] = await Tokens.list(on) }
                if buy == nil { buy = equivalent(h.token, from: from, to: on) }
            }
        }
    }

    /// The receipt's Make private: the thread again, its token answered
    /// with the one now on Ethereum.
    private func makePrivateAfterSwap(_ symbol: String) {
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) {
            receipt = nil
            orderShown = nil
            verb = .send
            network = Op.ethereum
            networkPicked = true
            amount = ""
            inDollars = true
            buy = nil
            buyOn = nil
            privateOnly = true
            let named = (heldBy[Op.ethereum.chainId] ?? []).filter { $0.token.symbol.caseInsensitiveCompare(symbol) == .orderedSame }
            with = named.count == 1 ? named[0] : nil
            chatToken = with.map { "\(Op.ethereum.chainId)|\($0.id)" }
        }
    }

    /// Back from the thread: Move's menu, and Send whole after it.
    private func chatLeave() {
        privateOnly = false
        chatToken = nil
        PrivateCompare.shared.chat = nil
        // It rose from its own door, not from Send's bubble: no shrink.
        backToMenu(shrinks: false)
    }

    private func pageTitle(_ v: Verb) -> String {
        switch v {
        case .buy: title(.deposit)
        case .sweep: kindWord(.sweep)
        default: title(v)
        }
    }

    /// The two kinds a verb's page offers, A–Z, or none.
    private var verbKinds: [Verb] {
        switch verb {
        case .buy, .deposit: buyAvailable ? [.buy, .deposit] : []
        // **ONE TITLE ON SWAP (user, 2026-12-09, of the canvas "Swap: dollars
        // first, and one title"; amends prd §1934 for Swap):** Sweep is the
        // last row of From, and its page's back is Swap.
        case .swap, .sweep: []
        default: []
        }
    }

    private func kindWord(_ v: Verb) -> String {
        switch v {
        case .buy: String(localized: "Gift cards")
        case .deposit: String(localized: "Tokens")
        default: title(v)
        }
    }

    /// **A VERB'S TWO KINDS ARE PICKED ON ITS PAGE (prd §1852).** Under the
    /// page's name: the one you are on white, the other grey, a tap away.
    @ViewBuilder
    private var verbKindRow: some View {
        let kinds = verbKinds
        if kinds.count == 2, stage == nil, receipt == nil {
            HStack(spacing: DS.Space.s4) {
                ForEach(kinds, id: \.self) { v in
                    Button { pickVerb(v) } label: {
                        // **QUIET WORDS UNDER THE TITLE (prd §1896):** at a
                        // section's size they said the title again ("Swap /
                        // Swap Sweep"); at the reading size, the pick in
                        // weight, they are the title's two kinds.
                        Text(verbatim: kindWord(v))
                            .dsText(.body20)
                            .fontWeight(v == verb ? .semibold : .regular)
                            .foregroundStyle(v == verb ? DS.textPrimary : DS.textSecondary)
                            .frame(minHeight: DS.Hit.min)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .accessibilityAddTraits(v == verb ? .isSelected : [])
                }
            }
        }
    }

    /// The menu's verb, as the tray's.
    static func asked(_ raw: String?) -> Verb? {
        switch raw.flatMap(MoveMenu.Verb.init(rawValue:)) {
        case .buy: .deposit
        case .earn: .lend
        case .receive: .receive
        case .send: .send
        case .swap: .swap
        case nil: nil
        }
    }

    /// The menu's page a verb stands on: a verb's two kinds share one (prd §1852).
    private static func page(_ v: Verb) -> Verb {
        switch v {
        case .buy: .deposit
        case .sweep: .swap
        default: v
        }
    }

    /// Back goes to the menu over the page, where the phone's menu is (prd
    /// §1852); elsewhere the menu is the tray's own first page.
    private func backToMenu(shrinks: Bool = true) {
        // A place opened from Make private's thread goes back to the thread,
        // its answers as they stood.
        if privateOnly, privateMode != nil || aztecMode != nil || railgunOpen || tacitOpen {
            privateMode = nil; aztecMode = nil; railgunOpen = false; tacitOpen = false
            open = nil
            return
        }
        // Earn's private Aave row opens Privacy Pools' page over Earn, and
        // Earn's Tacit rows open Tacit's pages: their back is Earn (the
        // 2026-12-17 walk landed on the menu from both).
        if verb == .lend, privateMode != nil {
            privateMode = nil
            open = nil
            return
        }
        if verb == .lend, tacitFromEarn {
            tacitOpen = false; tacitOutOpen = false; tacitFarm = nil; tacitFarmJoin = nil
            tacitPayTo = nil; tacitElse = nil; tacitFromEarn = false
            return
        }
        // Sweep opens from Swap's From, so its back is Swap (2026-12-09).
        if verb == .sweep, stage == nil, receipt == nil { pickVerb(.swap); return }
        if inTray, MoveMenu.rises {
            // Receive's own page rises from a door on Home or Holdings, so
            // its way back is the page it rose over (2026-12-08).
            guard verb != .receive else { chrome.moveTray = false; return }
            // The page shrinks back into its bubble (2026-12-17).
            if shrinks, let v = MoveGrow.menuVerb("\(Self.page(verb))"),
               MoveGrow.shared.close(v, chrome, reduceMotion: reduceMotion) { return }
            chrome.moveTray = false
            withAnimation(DS.Motion.standard) { chrome.moveMenu = true }
        } else {
            open = .verb
            focus = nil
        }
    }

    /// **THE AMOUNT IS TYPED IN ITS ROW (prd §1791).** The field stands in
    /// the Amount row at the row's size; the sentence says the figure and
    /// never holds the cursor.
    private var amountField: some View {
        TextField(text: $amount, prompt: Text(verbatim: "0").foregroundStyle(DS.textTertiary)) { Text(verbatim: "0") }
            .keyboardType(.decimalPad)
            .focused($textFocus, equals: .amount)
            // The figure is the row while it is typed (prd §1892).
            .dsText(MoveChoiceRowLabel.figureRung)
            .monospacedDigit()
            .multilineTextAlignment(.leading)
            .foregroundStyle(DS.textPrimary)
            .tint(DS.moveInk)
            .fixedSize()
            .disabled(stage != nil)
            .accessibilityLabel(Text(amountInDollars ? "Amount in dollars" : "Amount"))
            .onChange(of: amount) { _, now in
                if open != nil, focus == .amount { open = nil }
                // Dollars take cents; a token takes as many places as it has.
                let places = amountInDollars ? 2 : (with?.token.decimals ?? 18)
                if let dot = now.firstIndex(where: { $0 == "." || $0 == "," }),
                   now.distance(from: dot, to: now.endIndex) - 1 > places {
                    amount = String(now[...now.index(dot, offsetBy: places)])
                }
            }
    }

    /// Spend and Buy are always in dollars; Send and Swap as picked.
    private var amountInDollars: Bool { inDollars || verb == .buy || verb == .deposit }

    /// The Amount row: its list on a tap, and the field in the value's
    /// place while a figure is typed.
    private func amountRow(_ r: LedgerRow) -> some View {
        let typing = focus == .amount
        let rung = MoveChoiceRowLabel.figureRung
        return VStack(alignment: .leading, spacing: 0) {
            Button { if !typing { tapBlank(.amount) } } label: {
                // **THE KEYS, NOT A LIST (prd §1892):** the row raises them, so
                // it wears no list's chevron; its sums stand under the figure.
                MoveChoiceRowLabel(name: r.name, value: typing ? " " : r.value, ink: r.valueInk ?? DS.textPrimary, chevron: false,
                                   asks: !typing && r.value == Self.unpicked, typing: typing, caption: typing ? haveCaption : nil)
            }
            .buttonStyle(RowPress())
            .accessibilityHint(Text("Changes it"))
            .overlay(alignment: .leading) {
                // **THE FIGURE, WHERE THE ANSWER STANDS (prd §1892, amending
                // §1791's "at the row's size"):** at `figureRung`, from the
                // answer's own edge. A figure wider than the row draws smaller.
                MoveChoiceRowLabel.figureSlot(name: r.name) {
                    // **ONE FIGURE, ITS UNIT A STEP DOWN (prd §1896):** the
                    // token's symbol at a section's size, grey, on the
                    // figure's baseline; at the figure's own size it read as
                    // a second figure.
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            if amountInDollars { Text(verbatim: "$").dsText(rung).foregroundStyle(DS.textPrimary) }
                            amountField
                        }
                        if !amountInDollars, let with {
                            Text(verbatim: with.token.symbol).dsText(.heading24).foregroundStyle(DS.textSecondary)
                        }
                    }
                }
                .padding(.trailing, flips ? MoveChoiceRowLabel.markSize + DS.Space.s2 : 0)
                .opacity(typing ? 1 : 0)
                .allowsHitTesting(typing)
                .accessibilityHidden(!typing)
            }
            // **ONE CONTROL FLIPS THE UNIT (prd §1896, retiring §1442d's two
            // chips on the small print):** a disc at the figure line's end.
            .overlay(alignment: .trailing) {
                if typing, flips { unitFlip.offset(y: -Self.captionLift).transition(.opacity) }
            }
            if typing { amountChips.padding(.top, DS.Space.s2).transition(.opacity) }
        }
        .animation(DS.Motion.standard, value: typing)
    }

    /// The figure line's centre sits above the row's by half the caption
    /// line under it (`MoveChoiceRowLabel`'s typing layout).
    private static var captionLift: CGFloat { (DSTextStyle.label15.lineHeight + MoveChoiceRowLabel.lineGap) / 2 }

    /// There is another unit to type in: the token has a dollar price.
    private var flips: Bool { verb != .receive && verb != .deposit && with?.price != nil }

    private var unitFlip: some View {
        Button {
            if let with { setDollars(!inDollars, with) }
        } label: {
            Image(systemName: "arrow.up.arrow.down").dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.textPrimary)
                .frame(width: MoveChoiceRowLabel.markSize, height: MoveChoiceRowLabel.markSize)
                .background(Circle().fill(DS.fillStrong))
                .frame(width: DS.Hit.min, height: DS.Hit.min)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .disabled(stage != nil)
        .accessibilityLabel(inDollars ? Text("Type in \(with?.token.symbol ?? "")") : Text("Type in dollars"))
    }

    /// "Choose", a row's value while nothing is picked: what `choiceRowList`
    /// writes and what every reader of it compares against.
    static var unpicked: String { String(localized: "Choose") }

    /// What you have of the token being typed, under its figure.
    private var haveCaption: String? {
        guard let with, verb == .send || verb == .swap else { return nil }
        let have = with.usd.map { Self.money($0) } ?? Op.spoken(left(with), decimals: with.token.decimals) + " " + with.token.symbol
        // The figure in the other unit leads (prd §1896): what the flip
        // would show, said before it is asked for.
        let other = units != nil ? otherUnit(with) : nil
        return [other, String(localized: "You have \(have)")].compactMap { $0 }.joined(separator: " · ")
    }

    /// **THE AMOUNT'S SUMS, UNDER THE FIGURE (prd §1892, retiring §1781's
    /// list of them and its row for any other).** The round dollar amounts
    /// you can cover, Half and All: a tap answers the row and puts the keys
    /// away, as a list's pick closed its list. Buying tokens by card takes
    /// the same round sums; a gift card's sums are its seller's.
    @ViewBuilder private var amountChips: some View {
        HStack(spacing: DS.Space.s1) {
            if let with, verb == .send || verb == .swap {
                let share = shareBinding(with)
                if let usd = with.usd, with.price != nil {
                    ForEach(Self.amountSteps.filter { Double($0) <= usd }, id: \.self) { step in
                        amountChip(Self.money(Double(step)).replacingOccurrences(of: ".00", with: ""),
                                   on: currentDollars.map { abs($0 - Double(step)) < 0.005 } ?? false) {
                            inDollars = true
                            amount = "\(step)"
                        }
                    }
                }
                amountChip("50%", on: share.wrappedValue == 50) { share.wrappedValue = 50 }
                // In the token's units: dollars round, and could land a cent
                // over what is there (prd §1586).
                amountChip(String(localized: "Max"), on: share.wrappedValue == 100) {
                    inDollars = false
                    share.wrappedValue = 100
                }
            } else if verb == .deposit {
                ForEach(Self.amountSteps, id: \.self) { step in
                    amountChip(Self.money(Double(step)).replacingOccurrences(of: ".00", with: ""), on: amount == "\(step)") {
                        amount = "\(step)"
                    }
                }
            }
        }
        // The row's whole width (prd §1896): in the answers' column five even
        // chips cut "$100" to "$1…" on a 402pt phone.
        .disabled(stage != nil)
    }

    private func amountChip(_ text: String, on: Bool, act: @escaping () -> Void) -> some View {
        Button {
            withAnimation(DS.Motion.standard) { act() }
            focus = nil
            DSHaptic.selection()
            // A pick opens the next row still to be answered (prd §1782),
            // once the keys are away.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(280))
                advance()
            }
        // **ONE EVEN ROW (prd §1896, as §920's range row):** every sum takes
        // the same share of the column, where five widths read as scraps.
        } label: { Chip(text: text, selected: on, fills: true) }
        .buttonStyle(PressSpring())
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private var withWord: some View {
        blank(with?.token.symbol ?? String(localized: "token"), ink: with == nil ? DS.textTertiary : MoveSentence.settledInk,
              .with, empty: with == nil, label: Text("Spend \(with?.token.symbol ?? ""), change"))
    }

    @ViewBuilder private var buyWord: some View {
        if let buy {
            // The token alone (prd §1793): what comes back is the ledger's
            // "You get", with its ≈, and never a figure in the sentence.
            let symbol = crossBuy?.symbol ?? buy.token.symbol
            blank(symbol + (networkPicked ? "" : "."), ink: MoveSentence.settledInk,
                  .buy, label: Text("For \(symbol), change"))
        }
    }

    /// A swap is being priced: everything is there but the pools' answer.
    private var pricing: Bool {
        verb == .swap && buy != nil && units != nil && !over && quote == nil && quoteNote == nil
    }

    private var toWord: some View {
        // A request link being read is named, never spelled (prd §1751;
        // user, of a short link's minute on Aztec: "doesn't say accountless
        // says the https address").
        let shown = resolved?.name ?? (resolved.map { YourAccount.short($0.address) })
            ?? (to.isEmpty ? String(localized: "address")
                : ZkMoneyLink.spellsLink(to) ? String(localized: "zk.money request")
                : to.contains(where: { ".@ ".contains($0) }) ? to : AddressTail.short(to))   // a pasted address waits as its tail (§1553)
        let missing: Bool = { if case .missing = lookup { true } else { false } }()
        return blank(shown + (verb == .send && !networkPicked && sendGap != .network ? "." : ""), ink: toWarningInk ?? (resolved?.imitates != nil || missing ? DS.attentionInk : resolved == nil ? DS.textTertiary : MoveSentence.settledInk),
                  .to, empty: resolved == nil && to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  label: Text("To \(shown), change"))
                // A look-alike shakes once: a refusal you feel.
                .keyframeAnimator(initialValue: 0.0, trigger: shake) { content, x in
                    content.offset(x: x)
                } keyframes: { _ in
                    KeyframeTrack {
                        LinearKeyframe(-10, duration: 0.06)
                        LinearKeyframe(10, duration: 0.08)
                        LinearKeyframe(-6, duration: 0.08)
                        LinearKeyframe(6, duration: 0.08)
                        LinearKeyframe(0, duration: 0.06)
                    }
                }
    }

    private var networkWord: some View {
        Group {
            if networkPicked {
                blank(network.name + ".", ink: MoveSentence.settledInk, .network, label: Text("On \(network.name), change"))
            } else {
                blank(String(localized: "a network."), ink: DS.textTertiary, .network, empty: true, label: Text("Pick a network"))
            }
        }
    }

    /// The network a swap leaves (prd §1555, §1600).
    private var originWord: some View {
        Group {
            if networkPicked {
                blank(network.name + (buy == nil && swapGap != .buy ? "." : ""), ink: MoveSentence.settledInk, .network, label: Text("From \(network.name), change"))
            } else {
                // "a network", never a bare "network" that read as broken (prd §1916).
                blank(String(localized: "a network"), ink: DS.textTertiary, .network, empty: true, label: Text("Pick a network"))
            }
        }
    }

    /// The network it arrives on, the sending one until another is picked:
    /// opens "Get <token> on" (prd §1600). Before a network is picked it is
    /// the same blank as the first.
    private var destinationWord: some View {
        Group {
            if networkPicked {
                blank(buyHome.name + (whenSpoken ? "" : "."), ink: MoveSentence.settledInk, .destination, label: Text("Get it on \(buyHome.name), change"))
            } else {
                // A price's clause carries the full stop while it stands (prd §1683, §1754).
                blank(whenSpoken ? String(localized: "a network") : String(localized: "a network."),
                      ink: DS.textTertiary, .network, empty: true, label: Text("Pick a network"))
            }
        }
    }

    /// A token list's search, its first row: the sentence's word never turns
    /// into a field, so the line never reflows (§1442b).
    private func searchRow(for which: Blank) -> some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: "magnifyingglass")
                .dsGlyph(.body, weight: .semibold)
                .foregroundStyle(DS.textSecondary)
                .accessibilityHidden(true)
            if which == .to {
                // To opens like a token list (§1442b, §1442h): keyboard down,
                // the book in reach, and this row for a name, an ENS name or
                // an address; Done takes what resolved.
                wordField(String(localized: "Name, ENS or address"), text: to) {
                    TextField(String(localized: "Name, ENS or address"), text: $to, prompt: Text(verbatim: ""))
                        .focused($textFocus, equals: .to)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { if resolved != nil { pick {} } }
                        .onChange(of: to) { _, typed in takeTacitRequest(typed) }
                }
            } else {
                // A contract pasted here is read off each network
                // (`lookUpPasted`), so the field says so and the list keeps no
                // paste row at its foot (prd §1533, user: "inside search bar
                // say search or paste").
                let prompt = open == .buy
                    ? String(localized: "Search or paste an address")
                    : String(localized: "Search")
                wordField(prompt, text: search) {
                    TextField(prompt, text: $search, prompt: Text(verbatim: ""))
                        .focused($textFocus, equals: .search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .task(id: search) { await lookUpPasted() }
                }
            }
        }
        // **THE FIELD IS A BAR (user, 2026-11-19: "the name search bar should
        // also be in its own bar, not just letters to tap"):** the entry well
        // Apps' field stands on, the one box a page draws (prd §708).
        .moveFieldBar()
        .padding(.vertical, DS.Space.s1)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { searchHeight = $0 }
    }

    /// The search row's own height, which the box under the sentence keeps
    /// for it (§1679: its prompt may take two lines).
    @State private var searchHeight: CGFloat = 0

    /// A search field at a choice's size (prd §1681): what you type wears
    /// the choice's rung, and so does the prompt, drawn here because a field's own
    /// placeholder can neither wrap nor shrink — two lines, then smaller,
    /// never cut ("Search or paste an address" keeps §1533's words).
    private func wordField<Field: View>(_ prompt: String, text: String,
                                        @ViewBuilder _ field: () -> Field) -> some View {
        ZStack(alignment: .leading) {
            if text.isEmpty {
                Text(verbatim: prompt)
                    .dsText(Self.choiceRung)
                    .foregroundStyle(DS.textTertiary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            field()
                .dsText(Self.choiceRung)
                .foregroundStyle(DS.textPrimary)
        }
    }

    // MARK: - The space under it

    /// The sentence's own height, so the list under it takes what is left.
    @State private var sentenceHeight: CGFloat = 0

    /// The words of the sentence on screen that can change, in its order.
    @State private var sentenceBlanks: [MoveSentenceBlank] = []

    /// Under the sentence: the line, or a blank's choices. One box for every
    /// blank, the same size whichever is open, its lists crossfading inside
    /// it — so moving between blanks moves nothing (§1442a, user: "it is very
    /// jittery. needs to be stable"). Line and box overlap while they swap,
    /// rather than stacking for the length of the animation.
    private func space(room: CGFloat, inset: CGFloat = 0) -> some View {
        ZStack(alignment: .topLeading) {
            if let open = inlineOpen {
                choices(room: choicesRoom(room), inset: inset, searches: Self.searches(open), which: open) {
                    ZStack(alignment: .topLeading) {
                        list(for: open)
                            .id(open)
                            .transition(.opacity)
                    }
                }
                // The box rises into the space and fades as its pick lands.
                .transition(.asymmetric(insertion: .offset(y: 24).combined(with: .opacity), removal: .opacity))
            } else if costShown {
                costList
                    .transition(.opacity)
            } else {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    choiceRows
                    line
                    if offersPasteLink { pasteLinkRow }
                }
                .transition(.opacity)
            }
        }
    }

    /// The lists that lead with a search field. **FROM IS A PICK, NEVER A
    /// SEARCH (user, 2026-12-07: "from shouldn't be search!", "To would be
    /// the search"):** what you hold is listed whole, Private then Public,
    /// so From (Send's, Swap's, Spend's Pay with) asks nothing typed.
    static func searches(_ which: Blank) -> Bool {
        which == .buy || which == .to || which == .merchant || which == .elsewhere
    }

    /// One blank's list, wherever it is drawn.
    @ViewBuilder private func list(for which: Blank) -> some View {
        switch which {
        case .verb: verbList
        // From is the token's list since §2076: nothing opens `.from` alone.
        case .with, .from: withList
        case .buy: buyList
        case .to: toList
        case .network: networkList
        case .destination: destinationList
        case .elsewhere: elsewhereList
        case .group: groupList
        case .merchant: merchantList
        case .depositCoin: depositCoinList
        // One list for both (prd §1910).
        case .depositNetwork: depositCoinList
        // When raises the keys (prd §1989), never a list.
        case .when: EmptyView()
        case .until: untilList
        case .under: underList
        // The amount has no list (prd §1892): its row raises the keys.
        case .amount: EmptyView()
        }
    }

    /// **A LIST IS A MENU ON ITS ROW (prd §1784, user, of a mock that opened
    /// one under each row: "ya that is so much better").** A row's choices
    /// open as a menu attached to it: the rows stay where they are, the
    /// sentence over them, the foot under them. The lists themselves are the
    /// ones the page drew (their search, their marks). The
    /// verbs' menu is the page and stays whole; a list with no row on screen
    /// to hang from still opens in the page.
    private var menuOpen: Blank? {
        guard let open, open != .verb, choiceRowList.contains(where: { $0.opens == open }) else { return nil }
        return open
    }

    /// The list drawn in the page: the verbs', or one with no row to hang from.
    private var inlineOpen: Blank? { menuOpen == nil ? open : nil }

    /// Another sentence is mounted over this page (Lend, a private send,
    /// Receive privately): this one is hidden and takes no touch.
    private var coveredByAnother: Bool {
        (privateMode != nil || aztecMode != nil || railgunOpen || tacitOpen || tacitOutOpen || tacitFarm != nil || tacitSwapTo != nil || poolsSwapFrom != nil || peerPick != nil || verb == .lend || chatShown) && open != .verb
    }

    /// Whether this row's menu is up; closed by a tap outside it, the list
    /// closes with no pick.
    private func menuShown(_ which: Blank?) -> Binding<Bool> {
        // Never from under a sentence Move has mounted over this one (a
        // private send, Lend, Receive privately): this page is still
        // mounted beneath it, and its menu rose over theirs (prd §1801).
        Binding(get: { which != nil && menuOpen == which && !coveredByAnother },
                set: { shown in if !shown, open == which { open = nil } })
    }

    /// A row's list as its menu: as wide as a menu, as tall as its rows up
    /// to `menuRoom`, on the system's own popover ground.
    private func menu(_ which: Blank) -> some View {
        choices(room: Self.menuRoom, searches: Self.searches(which), which: which, named: false) {
            list(for: which)
        }
        // In place under its row (prd §1889): the page's edge, its marks
        // under the rows' marks, no box.
        .padding(.vertical, DS.Space.s2)
        .fixedSize(horizontal: false, vertical: true)
        .environment(chrome)
        .onAppear { menuUp = true }
        .onDisappear { menuGone() }
    }

    /// A menu has left the screen: after a pick, the next row still to be
    /// filled opens its own (prd §1782, §1784).
    private func menuGone() {
        menuUp = false
        guard advances else { return }
        advances = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            advance()
        }
    }

    static let menuWidth: CGFloat = 280
    /// How far the rows not being chosen step back while a list is open (prd §1889).
    static let steppedBack: Double = 0.25
    /// As tall as a list needs, in place (prd §1889): the page scrolls, not the list.
    static let menuRoom: CGFloat = 2000

    /// **ROWS CHANGE IT, THE SENTENCE SAYS IT (prd §1781, completing §1779;
    /// a tester, 2026-11-13: "I had no idea words are tappable"; the user:
    /// "the sentence itself is not tappable and the user has to choose from
    /// the stuff below it").** One row for every word of the sentence that
    /// can change, in every verb: its name grey, what is picked in white, a
    /// chevron because a list opens. A row not filled in says "Choose", and
    /// the first of those is in the pick's pink: where to go next. The rows
    /// are read off the sentence on screen, so none is listed by hand.
    private var choiceRowList: [LedgerRow] { choiceRowListAt(stageOK: false) }

    /// The rows, also while the move is under way: the receipt keeps its
    /// lines on screen as its Status line fills (prd §1931).
    private func choiceRowListAt(stageOK: Bool) -> [LedgerRow] {
        guard receipt == nil, stageOK || stage == nil, !receiveList else { return [] }
        let pick = Self.unpicked
        var rows: [(rank: Int, row: LedgerRow)] = []
        // **FROM IS THE TOKEN (prd §2076; user, 2026-12-05: "when you pick
        // 'from' you generally pick the token", "they are kind of the same
        // field").** Send's own From line (§1779) is deleted: the From
        // list holds every private place and its tokens, and a pick there
        // starts that place's send.
        var seen: Set<String> = []
        for b in sentenceBlanks {
            // The verb is the foot's back button's; the network rides its
            // token's row in Swap, where each side names its own. Send
            // asks the network on a row of its own, before the token
            // (prd §1790).
            guard b.names != .verb else { continue }
            // Send's token row says its network: no row of its own does (§1909).
            let folds = verb == .send || verb == .buy
            // **A SWAP IS TWO PAIRS (prd §1793, §1794):** each side a
            // network and its token, on one line. Its four rows are read
            // off the swap itself (`swapPairRows`), so each is there from
            // the first frame, picked or not.
            if verb == .swap, [.network, .with, .destination, .buy].contains(b.names) { continue }
            if b.names == .destination { continue }
            // Buy's network is read off the pick, never the sentence's
            // report (prd §1869): `enterDeposit` picks the one network a card
            // can buy on after the sentence has reported its hole, and the
            // report never came again, so the row said "Choose" under "on
            // Ethereum".
            if verb == .deposit, b.names == .depositNetwork { continue }
            // **A ROW ONLY WHERE THERE IS A CHOICE (prd §1805):** the one
            // network you hold anything on, and the one token there, are
            // said by the sentence and ask nothing.
            // **NO NETWORK ROW (prd §1909, §1910):** Send's and Spend's token
            // lists are every network's, each under its title, and a pick
            // there is both.
            if verb == .send || verb == .buy, b.names == .network { continue }
            if verb == .send, items.isEmpty, b.names == .with, onlyToken { continue }
            let id = "choice\(b.names)"
            guard seen.insert(id).inserted else { continue }
            var value = b.empty ? pick : Self.rowValue(b.text)
            if !b.empty, b.names == .with, folds, networkPicked { value += " · " + network.name }
            if !b.empty, b.names == .buy, folds, networkPicked { value += " · " + buyHome.name }
            if !b.empty, b.names == .amount, inDollars, let with, units != nil, let other = otherUnit(with) { value += " · " + other }
            var row = LedgerRow(id: id, name: Self.rowName(b.names, verb: verb), value: value, opens: b.opens)
            if !b.empty { row.mark = rowMark(b.names) }
            // A first send to an address says so in its row (prd §1805).
            if b.names == .to, !b.empty, firstSendShown { row.note = String(localized: "New") }
            rows.append((Self.rowRank(b.names), row))
        }
        if verb == .swap { rows.append(contentsOf: swapPairRows) }
        // **BUY'S TOKEN AND NETWORK ARE ONE ROW (prd §1910):** its list is
        // each network a card buys on, its tokens under it.
        if verb == .deposit, let at = rows.firstIndex(where: { $0.row.opens == .depositCoin }) {
            var row = rows[at].row
            row.value = depositSeller == nil ? pick : "\(depositCoin.symbol) · \(network.name)"
            row.mark = depositSeller == nil ? nil : MoveRowMark(token: depositCoin.symbol, network: Self.networkMark(network))
            rows[at].row = row
        }
        // **WHEN IS A CHOICE (prd §1793).** "Now" until a price is picked,
        // there once the pair is known and not before: nothing is picked
        // for a swap that is not yet a swap.
        if verb == .swap, whenDrawn, !limiting, when != nil, !seen.contains("choicewhen") {
            rows.append((Self.rowRank(.when), LedgerRow(id: "choicewhen", name: Self.rowName(.when, verb: verb),
                                                        value: String(localized: "Now"), opens: .when)))
        }
        var sorted = rows.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element.row)
        // One thing asks at a time (prd §1794): the next row is pink, the
        // rest wait in grey.
        for i in sorted.indices where sorted[i].value == pick { sorted[i].valueInk = DS.textSecondary }
        // **NEVER PINK OVER AN ACT THAT IS READY (prd §1892):** buying
        // tokens by card needs no amount here (the seller's page asks), so
        // its Amount row waits in grey under "Continue with Stripe".
        let optional: (LedgerRow) -> Bool = { verb == .deposit && $0.opens == .amount }
        if let next = sorted.firstIndex(where: { $0.value == pick && !optional($0) }) { sorted[next].valueInk = DS.moveInk }
        return sorted
    }

    /// A first send whose To row is on screen wearing "New": the row says it.
    private func saidInItsRow(_ f: MoveWarnings.Finding) -> Bool {
        // One line only: with a send kept, the new address may be that one's,
        // and no row of this line says so.
        guard case .firstSend = f, keptSends.isEmpty else { return false }
        return choiceRowList.contains { $0.note != nil }
    }

    /// The lead warning's kin: this address has never been sent to.
    private var firstSendShown: Bool {
        shownFindings.contains { if case .firstSend = $0 { true } else { false } }
    }

    /// The networks you hold anything on, once every network has answered.
    private var fundedNetworks: [Op.Network] {
        networksByWorth.filter { !(heldBy[$0.chainId] ?? []).isEmpty }
    }

    /// One network holds everything you have, and it is the one picked.
    private var onlyNetwork: Bool {
        #if DEBUG
        // `-moveOnlyChoice YES`: draw Send as an account with one token on
        // one network would see it (the demo holds several).
        if UserDefaults.standard.bool(forKey: "moveOnlyChoice") { return networkPicked }
        #endif
        return readWhole && unread.isEmpty && networkPicked && fundedNetworks.count == 1 && fundedNetworks.first == network
    }

    /// One token on the network picked, and it is the one picked.
    private var onlyToken: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "moveOnlyChoice") { return with != nil }
        #endif
        return readWhole && onlyNetwork && held.count == 1 && with?.id == held.first?.id
    }

    /// **WHAT HAS ONE ANSWER IS ANSWERED (prd §1805, amending §1438c's
    /// "nothing is picked for you" for a choice of one).** Send only, a
    /// single line, and only after every network has been read.
    private func takeOnlyChoices() {
        guard verb == .send, readWhole, unread.isEmpty, receipt == nil, stage == nil, items.isEmpty else { return }
        let funded = fundedNetworks
        if !networkPicked, funded.count == 1, let only = funded.first { switchNetwork(only) }
        if networkPicked, fundedNetworks.count == 1, fundedNetworks.first == network,
           with == nil, held.count == 1, let only = held.first { choose(only) }
    }

    /// **THE SENTENCE SHOWS ITS GAP (prd §1805, amending §1791's "what is
    /// not picked is not said").** Once something is picked, the next thing
    /// still to choose stands in the sentence in the pick's pink, where its
    /// word will go: "Send an amount of USDC to Ana on Base." One gap at a
    /// time, the same one the first pink row asks for.
    private var sendGap: Blank? {
        guard verb == .send, receipt == nil, stage == nil, items.isEmpty, thenWord == nil,
              !verbStops, !emptyEverywhere else { return nil }
        if !toShown { return .to }
        // The token is asked, never the network alone (prd §1909).
        if with == nil || !networkPicked { return amount.isEmpty ? .with : nil }
        return amount.isEmpty ? .amount : nil
    }

    private var swapGap: Blank? {
        guard verb == .swap, receipt == nil, stage == nil, items.isEmpty, thenWord == nil,
              !limiting, !emptyEverywhere, networkPicked, with != nil else { return nil }
        if buy == nil { return .buy }
        return amount.isEmpty ? .amount : nil
    }

    /// **THE BUTTON NAMES WHAT IS MISSING (prd §1805):** the first row
    /// still to be filled, which the grey card opens.
    private var missingRow: Blank? {
        guard verb == .send || verb == .swap || verb == .buy || verb == .deposit, stage == nil, receipt == nil, !limiting, !footOn else { return nil }
        let pick = Self.unpicked
        return choiceRowList.first { $0.value == pick }?.opens
    }

    /// **THE FOOT ASKS WHAT THE OPEN STEP ASKS (prd §1916; the walk-through:
    /// Send on Token said "Choose an address").** The open step while it
    /// still has no answer, else the first step still to answer.
    private var footAsk: Blank? {
        if let o = deckOpen, missingRow != nil,
           choiceRowList.contains(where: { $0.opens == o && $0.value == Self.unpicked }) { return o }
        return missingRow
    }

    /// "$76 more than you have": the amount over what is left of the token,
    /// in the unit it is typed in (prd §1917). Nil when it is not over.
    private var overWords: String? {
        guard verb == .send || verb == .swap, stage == nil, receipt == nil, over, let with, let units else { return nil }
        let extra = Op.difference(units, left(with))
        if amountInDollars, let price = with.price {
            let usd = Op.dollars(extra, decimals: with.token.decimals, price: price)
            return String(localized: "\(Self.money(usd)) more than you have")
        }
        return String(localized: "\(Self.figure(extra, decimals: with.token.decimals)) \(with.token.symbol) more than you have")
    }

    private func missingWords(_ which: Blank) -> String {
        switch which {
        case .to: String(localized: "Choose an address")
        case .network, .destination, .elsewhere, .depositNetwork: String(localized: "Choose a network")
        case .with, .buy, .depositCoin: String(localized: "Choose a token")
        case .amount: String(localized: "Choose an amount")
        case .merchant: String(localized: "Choose a merchant")
        case .group: String(localized: "Choose a category")
        default: String(localized: "Choose")
        }
    }

    /// The network a swap arrives on is known: picked, or the only one.
    /// **IT STARTS ON THE NETWORK PICKED (prd §1797):** most swaps stay
    /// where they are, so the To network is the first one's until changed.
    private var destinationShown: Bool { networkPicked }

    /// Swap's two pairs as four rows, in the order they are answered: the
    /// network it leaves, its token, the network it arrives on, its token.
    private var swapPairRows: [(rank: Int, row: LedgerRow)] {
        let pick = Self.unpicked
        func row(_ which: Blank, _ rank: Int, _ value: String?) -> (rank: Int, row: LedgerRow) {
            var r = LedgerRow(id: "choice\(which)", name: Self.rowName(which, verb: verb), value: value ?? pick, opens: which)
            if value != nil { r.mark = rowMark(which) }
            return (rank, r)
        }
        // **THE AMOUNT IS THE FROM SIDE'S (prd §1896):** it is an amount of
        // what leaves, so it stands under that token; the To side follows.
        let at = Self.rowRank(.network)
        // **FROM, TO, AMOUNT, WHEN (prd §1900 item 2):** what comes back is
        // picked before how much, so the amount's facts can say it.
        var gets = row(.buy, at + 3, buy.map { "\(crossBuy?.symbol ?? $0.token.symbol) · \(buyHome.name)" })
        // **WHAT COMES BACK, ON ITS ROW (prd §1896, retiring the ledger's
        // "You get" for a swap):** the quote is the To token's grey line.
        if let back = quoteFigure, !limiting, keptSwaps.isEmpty { gets.row = LedgerRow(id: gets.row.id, name: String(localized: "You get \(back)"),
                                                                       value: gets.row.value, opens: gets.row.opens,
                                                                       mark: gets.row.mark) }
        // **A TOKEN AND ITS NETWORK ARE ONE ROW (prd §1910):** From's list
        // and For's are every network's, so each side asks once.
        return [row(.with, at + 1, with.map { "\($0.token.symbol) · \(network.name)" }),
                gets]
    }

    /// A row's mark (prd §1792): the token with its network's badge, or the
    /// network's own.
    private func rowMark(_ which: Blank) -> MoveRowMark? {
        // **A TOKEN'S MARK CARRIES NO NETWORK BADGE (prd §1797, user: "we
        // don't need to show the network icon bc you already show it in
        // network").** The Network row above it says where.
        switch which {
        // Send has no Network row (prd §1909): its token wears the badge.
        // No Network row in Send, Swap or Spend (prd §1909, §1910): a
        // token wears its network's badge.
        case .with: return with.map { MoveRowMark(token: $0.token.symbol, network: networkPicked ? Self.networkMark(network) : nil) }
        case .buy:
            guard verb == .swap, let buy else { return nil }
            return MoveRowMark(token: crossBuy?.symbol ?? buy.token.symbol, network: Self.networkMark(buyHome))
        case .network, .depositNetwork: return networkPicked ? Self.networkMark(network).map { MoveRowMark(network: $0) } : nil
        case .destination: return destinationShown ? Self.networkMark(buyHome).map { MoveRowMark(network: $0) } : nil
        case .depositCoin: return MoveRowMark(token: depositCoin.symbol)
        // The merchant wears the mark its list drew (prd §1802).
        case .merchant: return buyProduct.flatMap { Self.merchantMark(Self.merchantName(BitrefillBuy.shortName($0.name))) }.map { MoveRowMark(brand: $0, circular: true) }
        default: return nil
        }
    }

    /// Opens the list of the first row still to be filled (prd §1782). The
    /// amount's list is sums of a token, so with no token picked the token
    /// is asked first; nothing opens while a figure is being typed.
    private func advance() {
        // Buy's tokens too (prd §1916): it stood on an empty deck.
        guard verb == .send || verb == .swap || verb == .buy || verb == .deposit, open == nil, focus == nil, receipt == nil, stage == nil else { return }
        // Never from under a sentence Move has mounted over this one (a
        // private send, Receive privately, Lend): its menu rose over theirs.
        guard privateMode == nil, aztecMode == nil, !railgunOpen, !tacitOpen, !tacitOutOpen, tacitFarm == nil, tacitSwapTo == nil, poolsSwapFrom == nil, peerPick == nil, chrome.moveLend == nil else { return }
        let pick = Self.unpicked
        guard let next = choiceRowList.first(where: { $0.value == pick })?.opens else { return }
        // **NEVER THE PAGE YOU JUST LEFT (2026-12-08):** the rows are the
        // sentence's reported blanks, a frame behind a kind switch, and
        // Gift cards opened Tokens' list under its own fields.
        if verb == .buy, [.depositCoin, .depositNetwork].contains(next) { return }
        if verb == .deposit, [.group, .merchant].contains(next) { return }
        tapBlank(next == .amount && with == nil && verb != .deposit ? .with : next)
    }

    /// A word of the sentence as its row's value: without the full stop the
    /// sentence ends on.
    static func rowValue(_ text: String) -> String {
        text.hasSuffix(".") ? String(text.dropLast()) : text
    }

    /// What a row is called, by the word it changes.
    static func rowName(_ which: Blank, verb: Verb) -> String {
        switch which {
        case .verb: String(localized: "Move")
        case .from: String(localized: "From")
        case .to: String(localized: "To")
        case .amount: String(localized: "Amount")
        case .with: String(localized: "Token")
        case .buy: String(localized: "Token")
        // **NETWORK, TOKEN, "TO", NETWORK, TOKEN (prd §1797, user: "i want
        // the rows to be network token to network token").** A row is
        // named for what it is on both sides of a swap; the one word "To"
        // stands on a line of its own between them (`toHead`).
        case .network, .elsewhere, .depositNetwork: String(localized: "Network")
        case .destination: String(localized: "Network")
        case .depositCoin: String(localized: "Token")
        case .group: String(localized: "Category")
        case .merchant: String(localized: "Merchant")
        case .when: String(localized: "When")
        case .until: String(localized: "Until")
        case .under: String(localized: "Tokens under")
        }
    }

    /// The rows' order, the same in every verb: who, of what, how much.
    static func rowRank(_ which: Blank) -> Int {
        // **TO, FROM, TOKEN, AMOUNT (prd §1789, user: "before you pick from
        // you would pick to", "i think the order is to, from, token,
        // amount").** Who it goes to leads; the token stands before its
        // amount, since an amount is a sum of a token and is asked second.
        // **THE NETWORK STANDS BEFORE ITS TOKEN (prd §1790, user: "on send i
        // think the order is to from network token amount").**
        // Swap's two pairs take the four ranks from the network's on
        // (`swapPairRows`); none of the others there is a swap's.
        let order: [Blank] = [.to, .from, .group, .merchant, .network, .elsewhere, .depositNetwork, .under,
                              .with, .depositCoin, .buy, .amount,
                              .destination, .when, .until, .verb]
        return order.firstIndex(of: which) ?? order.count
    }

    /// Send can leave from your private balance, or your private account.
    private var sendsPrivately: Bool { PrivateMove.available }
    /// Whether your Aztec account can pay what To holds (prd §1907): never a
    /// zk.money tag or a Railgun 0zk address, and never beside lines already
    /// kept, since an Aztec send goes alone. An Aztec or Ethereum address
    /// (paid out through Shield) it can.
    private var aztecCanPay: Bool {
        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        return !toIsTag && !RailgunSwap.isPrivateAddress(typed) && !TacitOut.isTacitAddress(typed) && items.isEmpty
            // A name not yet read would leave as an exit to nobody (prd §1988).
            && (typed.isEmpty || AztecAddressText.isAztec(typed) || resolved != nil)
    }

    /// To holds a zk.money tag: proven, or typed and still being looked up.
    private var toIsTag: Bool {
        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        return paysZkMoney || ZkMoneyWire.tag(typed) != nil || ZkMoneyWire.atTag(typed) != nil
    }
    /// **NEVER TO A ZK.MONEY TAG (prd §1988):** a tag's address is a
    /// one-time deposit that takes DAI, USDC or USDT only; Railgun would
    /// unshield any token to it, as Aztec is kept off tags (§1907).
    private var sendsFromRailgun: Bool {
        guard RailgunPocket.available, YourAccountKey.address != nil || DemoMode.isActive, !toIsTag else { return false }
        // Only a To Railgun can pay (prd §1988): none (back to you), a 0zk
        // address, or an Ethereum address read; never an Aztec or Tacit
        // address, nor a name not yet read, which would go back to you.
        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        // Nor your own one-time Receive address, which feeds Privacy Pools.
        if RailgunPocket.feedsPrivacyPools(resolved?.address ?? typed) { return false }
        return typed.isEmpty || RailgunSwap.isPrivateAddress(typed) || resolved != nil
    }
    /// Who a From row pays: the Ethereum address read, or a typed 0zk one.
    private var railgunPayee: String? {
        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        return resolved?.address ?? (RailgunSwap.isPrivateAddress(typed) ? typed : nil)
    }
    /// **TACIT PAYS ANY ETHEREUM ADDRESS, OR ANOTHER TACIT ACCOUNT
    /// (2026-12-14, over prd §1988's "only back to you"):** To's address
    /// rides to Tacit's page (`tacitElse`), so it never quietly comes back.
    private var sendsFromTacit: Bool {
        guard verb == .send, YourAccountKey.address != nil || DemoMode.isActive, TacitAccount.shared.connected, !toIsTag else { return false }
        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        if typedTacit != nil || typed.isEmpty { return true }
        // Only an address already read: a name not yet read, a 0zk or an
        // Aztec address would quietly go back to your own account (prd §1988).
        return resolved.map { PrivateMoney.isAddress($0.address) } ?? false
    }
    /// Who Tacit's page pays in the open: To's address when it is not yours
    /// and names no Tacit account.
    private var tacitOutsider: Recipient? {
        guard typedTacit == nil, let someone = resolved, PrivateMoney.isAddress(someone.address),
              !PrivateMove.isYours(someone.address) else { return nil }
        return someone
    }
    /// The Tacit address To names: one typed, or a .wei name's published one
    /// (prd §2031).
    private var typedTacit: String? {
        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        return TacitOut.isTacitAddress(typed) ? typed : tacitByName[typed.lowercased()]
    }
    /// **A TACIT REQUEST PASTED (2026-12-08).** Tacit's pay link in To is
    /// its address, and its amount waits on Tacit's sheet (`TacitPayLink`).
    private func takeTacitRequest(_ typed: String) {
        guard let request = TacitPayLink.request(from: typed) else { return }
        to = request.to
        tacitAgainAmount = request.tac
    }
    /// The .wei name `address` was found by, to say it by on Tacit's sheet.
    private func tacitName(_ address: String?) -> String? {
        guard let address else { return nil }
        return tacitByName.first { $0.value == address }?.key
    }
    private var sendsFromAztec: Bool { AztecProver.isAvailable && AztecAccountStore.shared.shown.address != nil }
    /// Privacy Pools pays an Ethereum address, or a zk.money tag (prd §1874):
    /// never a 0zk, Aztec or Tacit address, nor a name not yet read, which
    /// would open its sentence with nobody to pay.
    private var poolsCanPay: Bool {
        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !RailgunSwap.isPrivateAddress(typed), !AztecAddressText.isAztec(typed),
              !TacitOut.isTacitAddress(typed) else { return false }
        return typed.isEmpty || resolved != nil || toIsTag
    }


    /// This verb's lines in order, the one being filled at its slot.
    private var lineOrder: [SellLine] {
        guard receipt == nil, stage == nil else { return [] }
        switch verb {
        case .swap: return sellOrder
        case .send:
            var lines = keptSends.map { SellLine.kept($0.id) }
            lines.insert(.current, at: min(slot, lines.count))
            return lines
        default: return [.current]
        }
    }

    /// **ADD ANOTHER ADDS ITS ROWS UNDER THE FIRST (prd §1797, the user of
    /// the Add another canvas: "lets do D", "the AND needs to be pink").**
    /// Each line of the transaction keeps its own rows: the first as it
    /// was, each next one under a pink "And" with its ×. What every line
    /// shares (the network, and a swap's To side) is filled in grey and
    /// fixed on the lines after the first. The page scrolls.
    @ViewBuilder private var choiceRows: some View {
        let rows = choiceRowList
        let order = lineOrder
        if !rows.isEmpty || order.count > 1 {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(order.enumerated()), id: \.element) { n, line in
                    if n > 0 { andHead(line) }
                    switch line {
                    case .current: currentBlock(rows, follows: n > 0)
                    case .kept(let id): keptBlock(id, follows: n > 0)
                    }
                }
                // **ADD IS A ROW, THERE FROM THE START (prd §1781, §1872;
                // user: "it's not clear you can do batch").** Before the line
                // can be kept, a tap says what it still needs ("Pick who it
                // goes to"), so it is never a dead control (§83). Not where
                // Add would refuse: an order, a tag paid from elsewhere and a
                // swap to another network go alone.
                if verb == .send || verb == .swap, !nothingToMove,
                   !limiting, !tagConverts, !tagCrosses, crossTo == nil {
                    Button { add() } label: {
                        // **IN THE ROWS' COLUMN (prd §1892):** its plus where
                        // a row's mark stands, its words where an answer
                        // starts, quieter than a choice.
                        HStack(spacing: MoveChoiceRowLabel.leadGap) {
                            Image(systemName: "plus").dsGlyph(.body, weight: .medium)
                                .foregroundStyle(DS.textSecondary)
                                .frame(width: MoveChoiceRowLabel.markSize)
                                .accessibilityHidden(true)
                            Text("Add another").dsText(.body20).foregroundStyle(DS.textSecondary)
                            Spacer(minLength: DS.Space.s2)
                        }
                        .frame(minHeight: Self.listRowHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .opacity(menuOpen == nil && focus != .amount ? 1 : MoveSentence.steppedBack)
                    .accessibilityHint(Text("Keeps this in the transaction and starts the next one"))
                }
            }
        }
    }

    /// "To", on a line of its own between a swap's two sides (prd §1797).
    private var toHead: some View { sideHead(String(localized: "To")) }

    private var payHead: some View { sideHead(String(localized: "Pay with")) }

    /// **A SIDE'S NAME (prd §1892, amending §1797's lone white "To").** The
    /// rows it heads are named Network and Token on both sides of a swap,
    /// so each side says which it is: grey, at a row's small line, standing
    /// on the rows it heads. One shape for "From", "To" and "Pay with".
    private func sideHead(_ name: String) -> some View {
        Text(verbatim: name)
            .dsText(.label15)
            .foregroundStyle(DS.textSecondary)
            .frame(minHeight: Self.sideHeadHeight, alignment: .bottomLeading)
            .accessibilityAddTraits(.isHeader)
    }

    /// A side's name over its rows: under a row's pitch, since it names
    /// what follows and is no row itself.
    static let sideHeadHeight: CGFloat = 36

    /// The pink "And" that heads every line after the first, with its ×.
    private func andHead(_ line: SellLine) -> some View {
        HStack(alignment: .center, spacing: 0) {
            Text("And")
                .dsText(.heading24)
                .foregroundStyle(DS.moveInk)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: DS.Space.s2)
            Button {
                switch line {
                case .kept(let id): remove(id)
                case .current: dropCurrentLine()
                }
                DSHaptic.selection()
            } label: {
                Image(systemName: "xmark").dsGlyph(.caption, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
                    .frame(width: DS.Hit.min, height: DS.Hit.min, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressSpring())
            .disabled(stage != nil)
            .accessibilityLabel(Text("Remove"))
        }
        .frame(minHeight: MoveDeck.rowHeight)  // every Move row, 40pt (prd §1984)
        .padding(.top, DS.Space.s4)
        .id(line == .current ? "moveCurrentLine" : "moveKeptLine")
    }

    /// A row that states what the lines share and cannot change here:
    /// grey, with no menu chevron.
    private func fixedRow(_ name: String, _ value: String, _ mark: MoveRowMark?) -> some View {
        MoveChoiceRowLabel(name: name, value: value, ink: DS.textSecondary, chevron: false, mark: mark,
                           asks: value == Self.unpicked)
    }

    /// The line being filled, as its rows. After another line (`follows`)
    /// the network, a swap's To side and Send's From are the first line's.
    @ViewBuilder private func currentBlock(_ rows: [LedgerRow], follows: Bool) -> some View {
        ForEach(rows) { r in
            // Both sides of a swap are named, alike (prd §1892).
            if verb == .swap, r.opens == .with { sideHead(String(localized: "From")) }
            if verb == .swap, r.opens == .buy { toHead }
            // "Pay with" heads Spend's network and token, as "To" heads a
            // swap's second side (prd §1799).
            if verb == .buy, r.opens == .with { payHead }
            if follows, r.opens == .from {
                EmptyView()
            } else if follows, r.opens == .network || r.opens == .destination || (r.opens == .buy && verb == .swap) {
                fixedRow(r.name, r.value, r.mark)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                Group {
                    if r.opens == .amount {
                        amountRow(r).id("moveAmountRow")
                    } else {
                        Button {
                            guard let which = r.opens else { return }
                            // Where it arrives is asked of a network it leaves from.
                            tapBlank(which == .destination && !networkPicked ? .network : which)
                        } label: {
                            MoveChoiceRowLabel(name: r.name, value: r.value, ink: r.valueInk ?? DS.textPrimary, mark: r.mark, note: r.note,
                                               asks: r.value == Self.unpicked, isOpen: menuOpen != nil && menuOpen == r.opens)
                        }
                        .buttonStyle(RowPress())
                        .accessibilityHint(Text("Changes it"))
                    }
                }
                // **THE LIST OPENS IN PLACE (prd §1889, the user's Version 2
                // over the glass box: "small and difficult").** Under its
                // own row, at the page's size; every other row steps back.
                if menuShown(r.opens).wrappedValue, let which = r.opens {
                    menu(which).transition(.opacity)
                }
                }
                // While a figure is typed its row is the one lit (prd §1892).
                .opacity(focus == .amount ? (r.opens == .amount ? 1 : MoveSentence.steppedBack)
                         : menuOpen == nil || menuOpen == r.opens ? 1 : MoveSentence.steppedBack)
                .animation(DS.Motion.standard, value: menuOpen)
                .animation(DS.Motion.standard, value: focus)
            }
        }
    }

    /// A line Add kept, as its rows. A tap on its token or its amount makes
    /// it the line being filled, where it stands, and opens that row's menu.
    @ViewBuilder private func keptBlock(_ id: UUID, follows: Bool) -> some View {
        if let s = keptSwaps.first(where: { $0.id == id }) {
            let arrives = s.to ?? s.network
            sideHead(String(localized: "From"))
            keptRow(String(localized: "Network"), s.network.name, Self.networkMark(s.network).map { MoveRowMark(network: $0) },
                    fixed: follows) { tapBlank(.network) }
            keptRow(String(localized: "Token"), s.sell.symbol, MoveRowMark(token: s.sell.symbol), fixed: false) { reopen(id, .with) }
            // The amount is the From side's (prd §1896).
            keptRow(String(localized: "Amount"), Self.figure(s.amount, decimals: s.sell.decimals) + " " + s.sell.symbol, nil,
                    fixed: false) { reopen(id, .amount) }
            toHead
            keptRow(String(localized: "Network"), arrives.name, Self.networkMark(arrives).map { MoveRowMark(network: $0) },
                    fixed: follows) { tapBlank(.destination) }
            keptRow(String(localized: "Token"), s.buy.symbol, MoveRowMark(token: s.buy.symbol), fixed: follows) { tapBlank(.buy) }
        } else if let p = keptSends.first(where: { $0.id == id }) {
            keptRow(String(localized: "To"), p.toName ?? AddressTail.short(p.to), nil, fixed: false) { reopen(id, .to) }
            keptRow(String(localized: "Network"), p.network.name, Self.networkMark(p.network).map { MoveRowMark(network: $0) },
                    fixed: follows) { tapBlank(.network) }
            keptRow(String(localized: "Token"), p.token.symbol, MoveRowMark(token: p.token.symbol), fixed: false) { reopen(id, .with) }
            keptRow(String(localized: "Amount"), Self.figure(p.amount, decimals: p.token.decimals) + " " + p.token.symbol, nil,
                    fixed: false) { reopen(id, .amount) }
        }
    }

    @ViewBuilder private func keptRow(_ name: String, _ value: String, _ mark: MoveRowMark?, fixed: Bool,
                                      act: @escaping () -> Void) -> some View {
        if fixed {
            fixedRow(name, value, mark)
        } else {
            Button(action: act) { MoveChoiceRowLabel(name: name, value: value, mark: mark) }
                .buttonStyle(RowPress())
                .accessibilityHint(Text("Changes it"))
        }
    }

    /// A kept line becomes the line being filled, then its row's menu opens.
    private func reopen(_ id: UUID, _ which: Blank) {
        edit(id, focusing: false)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            tapBlank(which)
        }
    }

    /// The × on the line being filled: it is emptied, and the line before
    /// it is the one being filled again. Add another, undone.
    private func dropCurrentLine() {
        let kept: [UUID] = verb == .swap ? keptSwaps.map(\.id) : keptSends.map(\.id)
        let at = min(slot, kept.count)
        withAnimation(DS.Motion.standard) {
            amount = ""
            quote = nil
            with = nil
            open = nil
            if verb == .send {
                to = ""
                resolved = nil
            }
        }
        focus = nil
        DSHaptic.selection()
        if let before = at > 0 ? kept[at - 1] : kept.first { edit(before, focusing: false) }
    }

    // MARK: - Paste from the sentence (prd §1752)

    /// **A LINK ON THE CLIPBOARD IS OFFERED UNDER THE SENTENCE (prd §1752).**
    /// Send with To still blank and something to send: one word pastes a
    /// zk.money request without opening To's list. The system says only
    /// whether the clipboard looks like a link, so the word is "Paste link",
    /// never what the link is; the clipboard is read at the tap.
    private var offersPasteLink: Bool {
        clipboardLink && verb == .send && hint == nil && receipt == nil && stage == nil
            && privateMode == nil && !fresh && !emptyEverywhere && !readFailed
            && to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var pasteLinkRow: some View {
        Button { pasteLink() } label: {
            Text("Paste link")
                .dsText(.body20)
                .foregroundStyle(DS.moveInk)
                .frame(minHeight: MoveDeck.rowHeight, alignment: .leading)
        }
        .buttonStyle(RowPress())
    }

    private func pasteLink() {
        let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Only a request link is taken from here: any other link has no
        // address to send to, and To's own list pastes an address.
        guard ZkMoneyLink.spellsLink(text) else {
            withAnimation(DS.Motion.standard) { clipboardLink = false }
            say(text.isEmpty ? String(localized: "Nothing to paste") : String(localized: "That link is not a payment request"))
            return
        }
        DSHaptic.snap()
        withAnimation(DS.Motion.standard) { to = text }
    }

    /// Whether the clipboard looks like a link: a pattern the system
    /// answers without showing it to the app, so no paste notice rises.
    private func readClipboard() async {
        let link = \UIPasteboard.DetectedValues.probableWebURL
        let found = (try? await UIPasteboard.general.detectedPatterns(for: [link])) ?? []
        let has = found.contains(link)
        if has != clipboardLink { withAnimation(DS.Motion.standard) { clipboardLink = has } }
    }

    // MARK: - Recent recipients (prd §1752)

    /// **RECENT LEADS To (prd §1752).** The last three people Send sent to
    /// from this account, kept on this phone as each send is taken. Send's
    /// own record and never the Wallet's rows: a round-up's buy, a deposit
    /// and a card's payment are sent rows too, and their one-time addresses
    /// are nobody to pay again. A zk.money tag is kept as the tag, so it is
    /// looked up afresh each time (prd §1692); anyone else as an address.
    enum RecentTo {
        static func key(_ account: String) -> String { "move.recentTo.\(account.lowercased())" }
        static func read(_ account: String) -> [String] {
            UserDefaults.standard.stringArray(forKey: key(account)) ?? []
        }
        /// What a taken batch adds, newest first: each plain send's tag or address.
        static func entries(_ batch: [Chain.Item]) -> [String] {
            batch.reversed().compactMap { item in
                // A tag paid from another network is a tag paid (prd §1770).
                if case .swap(let s) = item, let name = s.payeeName, ZkMoneyWire.tag(name) != nil { return name.lowercased() }
                guard case .send(let p) = item else { return nil }
                if let name = p.toName, ZkMoneyWire.tag(name) != nil { return name.lowercased() }
                return ZkMoney.knownName(for: p.to) == nil ? p.to : nil
            }
        }
        static func remember(_ batch: [Chain.Item], account: String) {
            let sent = entries(batch)
            guard !sent.isEmpty else { return }
            UserDefaults.standard.set(MoveSentence.recent(sent + read(account)), forKey: key(account))
        }
    }

    /// **AGAIN LEADS THE FIRST STEP (prd §1904 item 5).** The last send
    /// taken from this account, kept on this phone: one row at To's head that
    /// fills the whole sentence again. A batch of several is not one send to
    /// repeat, so only a lone send is kept.
    struct Again: Codable, Equatable {
        let to: String
        let address: String
        let chainId: Int
        let symbol: String
        let tokenID: String
        let amount: String
        let at: Date

        static func key(_ account: String) -> String { "move.again.\(account.lowercased())" }
        static func read(_ account: String) -> Again? {
            UserDefaults.standard.data(forKey: key(account)).flatMap { try? JSONDecoder().decode(Again.self, from: $0) }
        }
        static func remember(_ batch: [Chain.Item], account: String) {
            guard batch.count == 1, case .send(let p) = batch[0],
                  let units = Decimal(string: p.amount) else { return }
            let whole = units / pow(10, p.token.decimals)
            // A tag keeps no address: its deposit address was for that one
            // payment, and is spent (prd §1988).
            let tagged = p.toName.map { ZkMoneyWire.tag($0) != nil || ZkMoneyWire.atTag($0) != nil } ?? false
            let again = Again(to: p.toName ?? p.to, address: tagged ? "" : p.to, chainId: p.network.chainId, symbol: p.token.symbol,
                              tokenID: p.token.contract?.lowercased() ?? p.token.symbol,
                              amount: NSDecimalNumber(decimal: whole).stringValue, at: Date())
            if let data = try? JSONEncoder().encode(again) { DefaultsWrite.set(data, forKey: key(account)) }
        }
        /// "Today", "Yesterday", "Tuesday", or the date.
        var day: String {
            let cal = Calendar.current
            if cal.isDateInToday(at) { return String(localized: "Today") }
            if cal.isDateInYesterday(at) { return String(localized: "Yesterday") }
            if let days = cal.dateComponents([.day], from: at, to: .now).day, days < 7 { return at.formatted(.dateTime.weekday(.wide)) }
            return at.formatted(.dateTime.month().day())
        }
    }
    @State private var again: Again?
    /// Bumped once when a move lands: the page's shower (prd §1904 item 10).
    @State private var landedPulse = 0
    /// The tile that rains: the Wallet's own seat.
    static let rainSeat = "Wallet"

    private func readRecentTo() {
        recentTo = RecentTo.read(account)
        again = Again.read(account)
        #if DEBUG
        // `-moveAgainSample YES`: Again over the demo, which keeps no sends.
        if UserDefaults.standard.bool(forKey: "moveAgainSample") {
            again = Again(to: "ana.eth", address: "0x8ba1f109551bD432803012645Ac136ddd64DBA72", chainId: 8453,
                          symbol: "USDC", tokenID: "usdc", amount: "20", at: Date().addingTimeInterval(-2 * 86_400))
        }
        // `-moveStageSample signing|sending|landing`: the page mid-send,
        // the receipt with its steps under it (prd §2068).
        switch UserDefaults.standard.string(forKey: "moveStageSample") {
        case "signing": stage = .signing
        case "sending": stage = .sending
        case "landing": stage = .landing
        default: break
        }
        // `-moveDoneSample YES`: a landed send's receipt, so the done page
        // can be seen without sending (prd §2066).
        if UserDefaults.standard.bool(forKey: "moveDoneSample") {
            receipt = Receipt(past: String(localized: "Sent"),
                              lines: [.init(glue: nil, text: "20 USDC"), .init(glue: String(localized: "to"), text: "ana.eth"),
                                      .init(glue: String(localized: "on"), text: "Base.")],
                              detail: "Fee under $0.01 · Arrived in 4 seconds",
                              link: URL(string: "https://basescan.org"), linkName: "Basescan",
                              names: ["0x8ba1f109551bD432803012645Ac136ddd64DBA72"])
        }
        #endif
        readPeople()
    }

    /// Again taken: the whole sentence as it was, the token matched to the
    /// one held there now, the deck on to what is left (prd §1904 item 5).
    private func takeAgain(_ a: Again) {
        guard let net = Op.networks.first(where: { $0.chainId == a.chainId }) else { return }
        withAnimation(DS.Motion.standard) {
            if !networkPicked || network != net { switchNetwork(net) }
            let there = heldBy[net.chainId] ?? []
            if let held = there.first(where: { $0.id == a.tokenID })
                ?? there.first(where: { $0.token.symbol.caseInsensitiveCompare(a.symbol) == .orderedSame }) {
                choose(held)
                inDollars = false
                amount = a.amount
            }
            to = a.to
            // **A TAG IS LOOKED UP AGAIN (prd §1988; Send again paid a spent
            // zk.money deposit address):** never its old address.
            let tag = ZkMoneyWire.tag(a.to) != nil || ZkMoneyWire.atTag(a.to) != nil
            resolved = tag || a.address.isEmpty ? nil : Recipient(address: a.address, name: a.to == a.address ? nil : a.to, imitates: nil)
            open = nil
        }
        focus = nil
        DSHaptic.selection()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            advance()
        }
    }

    /// **TO READS YOUR CONTACTS (prd §1773).** Someone in Contacts with a
    /// wallet Send can reach, found by any name they go by: the card's, a
    /// handle, an ENS name, a note. The index's last build, or one build
    /// here on the sentence's first open; never in a body.
    struct ToPerson: Identifiable, Equatable {
        let id: String
        let name: String
        let address: String
        /// Everything a search may hit, lowercased.
        let terms: String
    }

    private func readPeople() {
        let built = ContactIndexSources.contacts.isEmpty
            ? ContactIndexSources.rebuild(context: context) : ContactIndexSources.contacts
        people = MoveSentence.people(from: built.filter(ContactIndexSources.isListed)) { address in
            let kind = AddressBook.shared.entry(for: address)?.kind
            return kind != .contract && kind != .key
        }
    }

    /// One row per contact with a 0x wallet `allowed` passes: their first.
    static func people(from contacts: [Contact], allowed: (String) -> Bool) -> [ToPerson] {
        contacts.compactMap { c in
            guard !c.isUnnamed,
                  let wallet = c.identities.first(where: { $0.kind == .wallet && ENS.isHexAddress($0.body) && allowed($0.body) })
            else { return nil }
            let terms = ([c.name] + c.identities.map(\.body) + c.keywords).joined(separator: " ").lowercased()
            return ToPerson(id: c.id, name: c.name, address: wallet.body, terms: terms)
        }
    }

    /// Each one once, in the order given, three at most.
    static func recent(_ addresses: [String], cap: Int = 3) -> [String] {
        var out: [String] = []
        for address in addresses where !out.contains(where: { $0.caseInsensitiveCompare(address) == .orderedSame }) {
            out.append(address)
            if out.count == cap { break }
        }
        return out
    }

    /// Everything under the sentence, down to the edge (or the keys).
    private func choicesRoom(_ room: CGFloat) -> CGFloat {
        max(140, room - sentenceHeight - DS.Space.s4 - (inTray ? DS.Space.s2 : DS.Space.s6))
    }

    /// An open list in the tray, keys down (with them up they are the edge).
    /// Only the verbs' menu runs to the edge: every other list stands in the
    /// deck, over the foot (prd §1897).
    private var reachesEdge: Bool { inTray && open == .verb && !chrome.keyboardUp }

    /// The home bar's inset an open list's last row clears at the end.
    private func listReach(_ geo: GeometryProxy) -> CGFloat {
        reachesEdge ? geo.safeAreaInsets.bottom : 0
    }

    /// The rows' own height, so a short list draws a short box (§1442b).
    @State private var rowsHeight: CGFloat = 0

    /// Contacts the blank To list leaves out so it fits over the foot
    /// (prd §2016): a long Again line or four private places push the last
    /// row, Paste, under the fade (user, 2026-12-06: "the 'paste address'
    /// is clipped at the bottom"). Measured, not guessed: `choices` adds one
    /// while the rows overflow, and the list's going sets it back to 0.
    @State private var toRestTrim = 0
    /// The latest height change's turn: only its check runs, so two changes
    /// in one beat drop one contact, not two.
    @State private var toFitTick = 0

    /// A blank's choices, standing on the tray in the sentence's column
    /// with no surface of their own (prd §1616, retiring the glass card it
    /// borrowed from the rooms tray, §1203: over the tray's solid ground the
    /// glass had nothing to show through, so it drew as a plate). As tall as its rows, up to the room under the
    /// sentence, then they scroll. It grows downward only: the sentence
    /// above never moves (§1442b). A token list leads with its search.
    private func choices<Rows: View>(room: CGFloat, inset: CGFloat = 0, searches: Bool, which: Blank,
                                     named: Bool = true, @ViewBuilder _ rows: () -> Rows) -> some View {
        // Every list but the verbs' leads with its own name, which closes it
        // (prd §1781): the sentence's word no longer does.
        // A menu closes by a tap outside it and needs no name (prd §1784).
        let named = named && which != .verb
        let head: CGFloat = (searches ? max(searchHeight, Self.listRowHeight) : 0) + (named ? Self.listRowHeight : 0)
        return VStack(alignment: .leading, spacing: 0) {
            if named { MoveListBack(name: Self.rowName(which, verb: verb)) { tapBlank(which) } }
            if let hint {
                hintText(hint)
                    .padding(.top, DS.Space.s3)
            }
            if searches { searchRow(for: which) }
            ScrollView {
                rows()
                    .padding(.vertical, DS.Space.s2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                        rowsHeight = h
                        // The blank To list fits the screen (prd §2016): one
                        // contact fewer while its rows run under the foot,
                        // judged a beat later, off the height that settled
                        // (the first pass is a placeholder's, and dropped both).
                        if which == .to {
                            toFitTick &+= 1
                            let tick = toFitTick
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                if tick == toFitTick { fitToList(room - head, inset: inset) }
                            }
                        }
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            // A new room (the keyboard up or down) starts the fit again.
            .onChange(of: room) { if which == .to { toRestTrim = 0 } }
            .scrollIndicators(.hidden)
            // Scrolled to the end, the last row clears the home bar.
            .contentMargins(.bottom, inset, for: .scrollContent)
            .frame(height: max(56, min(rowsHeight + inset, room - head)))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The other unit (tap to type in it), what you have, the fee.
    @ViewBuilder private var line: some View {
        if let hint {
            hintText(hint)
        } else if let receipt {
            // Its facts, Name and Save are the deck's rows, as ready's were,
            // beside the explorer and Activity (prd §1904 item 7, §2066):
            // `receiptRows`.
            EmptyView()
        } else if verb == .deposit {
            depositLine
        } else if emptyEverywhere, verb != .receive {
            // The foot's act is Receive (prd §1791).
            EmptyView()
        } else if readFailed, verb != .receive {
            readFailedLine(unread)
        } else if verb == .sweep {
            sweepLine
        } else if receiveList {
            // Receive's places are the deck's (prd §1901 item 4).
            EmptyView()
        } else if verb == .receive {
            // **RECEIVE (§1442i, user: "when we show 'at' show …xxxx or complete
            // address. and somewhere on the page complete address should be
            // displayed. also with a copy button").** The sentence says
            // "…9f12"; the whole address stands here, readable, and the
            // foot's Copy address copies it (prd §1518). No exchange door: it
            // only copied and opened Coinbase (prd §1484). One column: `line`
            // stands in `space`'s ZStack, so two siblings here would draw
            // over each other.
            VStack(alignment: .leading, spacing: DS.Space.s6) {
                if !fresh, !networkPicked {
                    // No address under the sentence until its network is picked
                    // (prd §1486).
                    EmptyView()
                } else {
                    VStack(alignment: .leading, spacing: DS.Space.s3) {
                        // The arrival names no one network, so it shows no address to
                        // copy (prd §1488).
                        if !fresh {
                            addressBlock(account)
                            // The network the sentence names (prd §1486).
                            // In the door rows' column, with "Private" and
                            // "From another wallet" (prd §1616 item 7).
                            Text("Any token on \(network.name).")
                                .dsText(.body20).foregroundStyle(DS.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.leading, DSDoorRowLabel.textColumn)
                        }
                        // Never an address the account cannot follow (§1442k); once a
                        // network is picked, the list offered only the ones it can.
                        if let reach, !YourAccountReach.isAll(reach), fresh || reach.isEmpty {
                            Text(reach.isEmpty
                                 ? "Not on any network from this \(ThisDevice.name) yet."
                                 : "Send to it only on \(reach.map(\.name).formatted(.list(type: .or))).")
                                .dsText(.body20).foregroundStyle(DS.attentionInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if fresh, arrived, emptyEverywhere {
                            Text("Nothing in it yet.")
                                .dsText(.body20).foregroundStyle(DS.textSecondary)
                                .transition(.opacity)
                        }
                    }
                }
                // The private doors and "From another wallet" stand on
                // Receive's first screen now (prd §1803).
            }
        } else if limiting, let with {
            // Its ledger stands at the deck's full width (`limitLedger`):
            // inside this indented line its words wrapped, "Throu / gh".
            // Answered, the paper says it (`limitSides`).
            if !limitReady { limitLine(with) }
        } else if let warning = leadWarning {
            // A warning takes the grey line's place (prd §1509 item 2): red
            // when reported or refused, amber to check; one line, and Details
            // lists every finding. A refusal dims the verb (canvas figure 9).
            // The line is no control (prd §1876): every finding is in the
            // cost's list, behind the Cost row under it.
            VStack(alignment: .leading, spacing: 0) {
                // **SAID ONCE (prd §1892):** a first send is the amber "New"
                // in its To row (§1805); the line under the rows said it
                // again. Every other warning keeps its line.
                if !readyListed, let pair = lookalikePair {
                    pair.padding(.bottom, DS.Space.s3)
                } else if !saidInItsRow(warning), !readyListed {
                    Text(verbatim: warningLine(warning))
                        .dsText(.body20)
                        .foregroundStyle(warning.red ? DS.destructiveInk : DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: MoveChoiceRowLabel.height, alignment: .leading)
                }
                // **WHY IT CANNOT GO IS SAID BESIDE THE WARNING (prd §2058):**
                // an unlisted token always warns, and the warning hid the fee
                // the account could not pay.
                if failNote == nil, let note = lineNote {
                    Text(verbatim: note)
                        .dsText(.body20)
                        .foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minHeight: MoveChoiceRowLabel.height, alignment: .leading)
                    getETHDoor
                }
                ledger(door: true)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if let note = lineNote {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                    if note == quoteNote, let quoteFrom { Self.mark(of: quoteFrom) }
                    Text(verbatim: note).dsText(.body20).foregroundStyle(DS.attentionInk)
                }
                getETHDoor
                ledger(door: false)
            }
        } else if let with {
            // One line of small print (§1442f): the other unit and the fee.
            // The exchange's credit is the foot's, and the amount's own rows
            // stand under it here rather than stranded at the foot.
            VStack(alignment: .leading, spacing: DS.Space.s6) {
                if verb == .send, let lookup { lookupLine(lookup) }
                if let words = requestFeeWarning {
                    Text(verbatim: words).dsText(.body20).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // **MORE THAN YOU HAVE, WITH THE FIX (prd §1586):** the amount's
                // rows stay, and the note is a door to all of it.
                // While the keys are up the hero's row carries Use all and the
                // foot says by how much (prd §1917), so the note steps away.
                if verb == .send || verb == .swap, over, !heroShown {
                    // The foot says it (prd §2068); here, the fix.
                    VStack(alignment: .leading, spacing: DS.Space.s1) {
                        Button {
                            // In the token's units: dollars round, and could
                            // land a cent over what is there.
                            inDollars = false
                            shareBinding(with).wrappedValue = 100
                            DSHaptic.snap()
                        } label: {
                            Text("Max \(Op.spoken(left(with), decimals: with.token.decimals)) \(with.token.symbol)")
                                .dsText(.body20).foregroundStyle(DS.moveInk).frame(minHeight: 44)
                        }
                        .buttonStyle(RowPress())
                        .disabled(stage != nil)
                    }
                }
                // The amount's rows are a list its row opens (prd §1781,
                // amending §1442g): `amountList`.
                // **ONE LEDGER (prd §1754, retiring §1509's "$25.00 · Fee up
                // to $0.01 · Details"):** a grey name and its figure, a row
                // each; the last row opens this exact operation under it.
                ledger(door: offersDetails)
                // A test network says so wherever it is picked (prd §1439).
                if network.isTest {
                    Text("test tokens").dsText(.body20).foregroundStyle(DS.attentionInk)
                }
                olderReadingStamp
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if !networkPicked {
            EmptyView()
        } else if heldBy[network.chainId] == nil {
            readingLine
        } else if held.isEmpty, unread.contains(network.chainId) {
            readFailedLine([network.chainId])
        } else if held.isEmpty {
            Text("Nothing on \(network.name) yet").dsText(.body20).foregroundStyle(DS.textSecondary)
        }
    }

    /// "Looking up uma.eth", or "No address answers to uma.eth" with a way
    /// on: paste one (prd §1586).
    @ViewBuilder private func lookupLine(_ l: Lookup) -> some View {
        switch l {
        case .looking(let name):
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                DSSpinner()
                Text("Looking up \(name)").dsText(.body20).foregroundStyle(DS.textSecondary)
            }
        case .missing(let name):
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text("No address for \(name)").dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
                pasteRow { to = $0 }
            }
        case .refused(let words):
            Text(verbatim: words).dsText(.body20).foregroundStyle(DS.attentionInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var lineNote: String? {
        // With a token picked, "More than you have" stands over its own fix
        // in the token's block (prd §1586).
        if verb != .receive, over, with == nil || !(verb == .send || verb == .swap) { return String(localized: "More than you have") }
        if verb == .swap, let quoteNote { return quoteNote }
        if verb == .send {
            if malformed { return String(localized: "Check the address") }
            // A Tacit address with nothing to pay it from drew no row and no
            // word (2026-12-11).
            if typedTacit != nil, (TacitAccount.shared.reading?.privateTAC ?? 0) <= 0, !DemoMode.isActive {
                return String(localized: "No TAC to pay this Tacit address")
            }
            if let zkMoneyRefusal { return zkMoneyRefusal }
            if tagConverts || tagCrosses, let tagSwapNote { return tagSwapNote }
        }
        // What signing would refuse, said before the tap: a fee the account
        // cannot pay, a node that would not price it (prd §1509).
        if verb == .send || verb == .swap, let refusal = shownPreview?.refusal { return refusal }
        return nil
    }

    // MARK: - The ledger (prd §1754)

    /// One row of the ledger: a grey name, its figure trailing. With no
    /// figure the name is the whole line (a credit in its service's words).
    struct LedgerRow: Identifiable {
        let id: String
        let name: String
        var value: String = ""
        var marks: [String] = []
        var ink: Color?
        var strong = false
        var opens: Blank?
        /// The figure's own ink, when it differs from the name's.
        var valueInk: Color?
        /// The token's or network's mark, on a choice's row (prd §1792).
        var mark: MoveRowMark?
        /// One amber word before the value: "New" on a first send (prd §1805).
        var note: String?
    }

    /// **ONE LEDGER UNDER THE SENTENCE (prd §1754, user: "the part that
    /// worries me is where we have smaller font and what the text says that
    /// it is too wordy").** Every small fact about the move is a row in one
    /// shape at one size, `body20`: When, what you get, Round-ups, the fee,
    /// the exchange, the total. The pool's fee is in the price and is
    /// Details' to say; the foot keeps the acts alone.
    private var ledgerRows: [LedgerRow] {
        guard receipt == nil else { return [] }
        var rows: [LedgerRow] = []
        // When is a choice, so it is a row among the choices (prd §1793).
        // **WHAT COMES BACK IS A FACT (prd §1900 item 4, amending §1896
        // item 7's line on the To row):** for one line or the sum of all.
        if verb == .swap, !limiting, let back = quotePrint {
            rows.append(LedgerRow(id: "get", name: String(localized: "You get"), value: back, valueInk: DS.textPrimary))
        }
        if verb == .sweep, !sweepPricing, !sweepItems.isEmpty, DustSweep.isPositive(sweepBack) {
            // Dollars first, then the ETH (prd §1799).
            let eth = "≈ " + Self.short(sweepBack, decimals: Op.eth.decimals) + " " + Op.eth.symbol
            let usd = ethPrice.flatMap { DustSweep.dollars(sweepBack, decimals: Op.eth.decimals, price: $0) }
            rows.append(LedgerRow(id: "get", name: String(localized: "You get"),
                                  value: usd.map { Self.money($0) + " · " + eth } ?? eth, valueInk: DS.textPrimary))
        }
        if verb == .deposit, let seller = depositSeller {
            // **WHERE IT ARRIVES, AND WHO TAKES THE CARD (prd §1799).**
            rows.append(LedgerRow(id: "arrives", name: String(localized: "Arrives in"),
                                  value: String(localized: "Your public account \(AddressTail.short(account))")))
            rows.append(LedgerRow(id: "card", name: String(localized: "Card taken by"), value: seller.name, marks: [seller.name]))
        }
        if verb == .send {
            if let words = requestPrint { rows.append(LedgerRow(id: "request", name: words)) }
            // Swapped into USDC first (prd §1768): what reaches the tag,
            // exactly, before zk.money's own fee.
            if tagConverts || tagCrosses, let q = tagSwap, pendingItem != nil {
                rows.append(LedgerRow(id: "tagGets", name: String(localized: "They get"),
                                      value: Self.figure(q.minimumBuy, decimals: 6) + " USDC"))
            }
            if peopleCount > 1 { rows.append(LedgerRow(id: "people", name: String(localized: "To"), value: String(localized: "\(peopleCount) people"))) }
        }
        if verb == .buy {
            for (n, words) in buyPrint.enumerated() { rows.append(LedgerRow(id: "buy\(n)", name: Self.lineCase(words))) }
            // In the receipt with the rest (prd §1916), never under the sentence.
            // Bitrefill refuses every Tor exit (a Cloudflare challenge,
            // measured three times 2026-12-08), and the sign-in names your
            // account's address, so the row says it goes direct, as Relay's.
            rows.append(LedgerRow(id: "soldBy", name: String(localized: "Sold by"),
                                  value: TorRoute.available ? String(localized: "Bitrefill, not through Tor") : "Bitrefill"))
        }
        // Round-ups: this move's change, and the one time it moves the pot
        // to your private balance (prd §1690).
        let rounds = verb == .send || verb == .swap || (verb == .buy && buySells == nil)
        let change: Double? = rounds ? roundUpStep.flatMap { $0.change != "0" ? RoundUpsPot.dollars($0.change) : nil } : nil
        if rounds, roundUpStep?.moves == true, let words = roundUpPrint.first {
            rows.append(LedgerRow(id: "roundsMove", name: words))
        }
        if let change { rows.append(LedgerRow(id: "rounds", name: String(localized: "Round-ups"), value: Self.money(change))) }
        if verb == .send || verb == .swap || verb == .sweep, !limiting, let fee = feeFigure {
            // The preview is read without Round-ups' move, which costs more
            // gas when it rides along (prd §1988): said, not hidden.
            let rideMoves = rounds && roundUpStep?.moves == true
            rows.append(LedgerRow(id: "fee", name: rideMoves ? String(localized: "Fee, before Round-ups") : String(localized: "Fee"), value: fee))
        }
        for (n, line) in exchangeCredit.enumerated() {
            rows.append(line.pools
                ? LedgerRow(id: "through\(n)", name: String(localized: "Through"), value: line.marks.formatted(.list(type: .and)), marks: line.marks)
                : LedgerRow(id: "through\(n)", name: line.text, marks: line.marks))
        }
        if let impact = impactWarning { rows.append(LedgerRow(id: "impact", name: impact, ink: DS.attentionInk)) }
        if let off = offMarketWarning { rows.append(LedgerRow(id: "offMarket", name: off, ink: DS.attentionInk)) }
        let sold: Double? = verb == .sweep ? sweepSoldUSD : (verb == .send || verb == .swap ? soldDollarsTotal : nil)
        if let sold {
            rows.append(LedgerRow(id: "total", name: String(localized: "Total"), value: Self.money(sold + (change ?? 0)), strong: true))
        }
        return rows
    }

    /// **NO SLIDER (prd §1754, user, shown four ways to set the amount:
    /// "probably D no slider"; every verb and the limit order since prd §1776,
    /// user: "no sliders", "Yes, everywhere").** The amount's choices are rows under the
    /// sentence, as every other word's are: the round dollar amounts you can
    /// cover, then Half and All with what each comes to; the one that is the
    /// amount wears the pick's pink. A tap on the figure still types any
    /// other, and the $ · token switch ends the first row's line.
    static let amountSteps: [Int] = [20, 50, 100]

    /// The fee's figure for its row: "up to $0.01", "under a cent".
    private var feeFigure: String? {
        guard let wei = shownPreview?.feeWei else { return nil }
        // Taken from your USDC (prd §1780): its own dollars, and it says so.
        if let units = shownPreview?.gasUSDC {
            return String(localized: "up to $\(YourAccountGas.spoken(units)) from your USDC")
        }
        if let usd = networkFeeUSD {
            return usd < 0.01 ? String(localized: "under a cent") : String(localized: "up to \(Self.money(usd))")
        }
        return String(localized: "up to \(YourAccountPreview.coin(wei)) ETH")
    }

    /// The ledger drawn. With `door`, the fee's row is the Cost row (prd
    /// §1876): it opens the cost's list in the rows' place, and nothing
    /// unfolds under it.
    @ViewBuilder private func ledger(door: Bool, inDeck: Bool = false) -> some View {
        // **THE RECEIPT IS THE DECK AT READY (prd §1914, user, 2026-11-19:
        // "i don't like how 'costs' has the chevron to see more", "i like A
        // a lot"):** with every step answered the facts leave the sentence
        // for the deck's empty body, the cost's parts under them, no door.
        // **NEVER UNDER THE SENTENCE ON THESE VERBS (user, 2026-11-19, of the
        // amount's facts under the taller deck: "you should never have to
        // scroll up here"):** while a step is open the deck holds the step,
        // and the receipt waits for Done.
        if inDeck || !deckHoldsReceipt {
            ledgerBody(door: false, inDeck: inDeck)
        }
    }

    @ViewBuilder private func ledgerBody(door: Bool, inDeck: Bool) -> some View {
        // **THE TOTAL IS SAID ONCE, ON THE BUTTON (prd §1796).** Its line
        // is not drawn; Details opens from the last line that is. In the
        // deck the network fee is Details' own row, said once.
        // So is where it swaps: Details' "Swaps" names the exchange and its
        // fee, and "Through" said the exchange again.
        let lines = ledgerRows.filter { $0.id != "total" && !(inDeck && offersDetails && ($0.id == "fee" || $0.id.hasPrefix("through"))) }
        // With no fee read yet the door is its own row, "Details": a fact's
        // row ("You get", "Through") is never borrowed for it (prd §1876).
        let rows = door && !lines.contains { $0.id == "fee" }
            ? lines + [LedgerRow(id: "details", name: String(localized: "Details"))] : lines
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                // Details opens from the fee's line, where one stands:
                // "Through" with a chevron read as a choice of exchange.
                let doorAt = rows.firstIndex { $0.id == "fee" } ?? rows.count - 1
                ForEach(Array(rows.enumerated()), id: \.element.id) { n, r in
                    if door, n == doorAt {
                        MoveCostRow(name: r.id == "fee" ? String(localized: "Cost") : r.name, value: r.value) {
                            withAnimation(DS.Motion.standard) { details = true }
                        }
                    } else if let which = r.opens {
                        Button {
                            withAnimation(DS.Motion.standard) { open = which; search = ""; focus = nil }
                            DSHaptic.selection()
                        } label: { ledgerRow(r, chevron: "chevron.right") }
                        .buttonStyle(RowPress())
                        .disabled(stage != nil)
                    } else {
                        ledgerRow(r)
                    }
                }
            }
            // In the answers' column, under the rows (prd §1892); a limit
            // order's lines have no rows' column to stand in.
            .padding(.leading, 0) // The facts stand at the page edge (prd §1897 item 1).
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ledgerRow(_ r: LedgerRow, chevron: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            if r.value.isEmpty { ForEach(r.marks, id: \.self) { Self.mark(of: $0).accessibilityHidden(true) } }
            Text(verbatim: r.name)
                .dsText(r.strong ? .heading20 : .body20)
                .foregroundStyle(r.ink ?? (r.strong ? DS.textPrimary : DS.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
            // The chevron follows the name, so every figure stands on the
            // page's own right edge, with the rows above it (user: "make
            // sure your indents match").
            if let chevron {
                Image(systemName: chevron).dsGlyph(.subhead, weight: .semibold)
                    .foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: DS.Space.s2)
            if !r.value.isEmpty {
                ForEach(r.marks, id: \.self) { Self.mark(of: $0).accessibilityHidden(true) }
                Text(verbatim: r.value)
                    .dsText(r.strong ? .heading20 : .body20)
                    // **FACTS ARE QUIETER THAN CHOICES (prd §1797).** A
                    // line under the rows is grey, name and figure; what
                    // comes back is the one figure in white.
                    .foregroundStyle(r.valueInk ?? r.ink ?? (r.strong ? DS.textPrimary : DS.textSecondary))
                    .monospacedDigit()
                    .lineLimit(1)
                    // Shrinks before it cuts, as `MoveFactRow` does.
                    .minimumScaleFactor(0.8)
                    .layoutPriority(1)
            }
        }
        // **FACTS ARE ONE QUIET BLOCK (prd §1892, amending §1872's "the rows
        // keep one pitch" for the facts):** closer than the choices over
        // them, in the answers' column, every line at one pitch
        // (`MoveSentence.factHeight`), so a swap's four facts stand as one
        // thing and "You get" is not a screen away.
        .frame(minHeight: Self.factHeight)
        .contentShape(Rectangle())
    }

    /// A fact's line under the choices: the smallest thing a finger can
    /// still take, since the Cost row among them is a door.
    /// **EVERY ROW 48 (prd §1916):** facts, receipt rows and lists.
    static let factHeight: CGFloat = 48

    // MARK: - Details (prd §1509)

    /// The preview of the sentence as it stands now; nil while it is read.
    private var shownPreview: Chain.Preview? {
        !previewKey.isEmpty && previewFor == previewKey ? preview : nil
    }

    /// Details is offered once there is a transaction to show.
    private var offersDetails: Bool { (verb == .send || verb == .swap || verb == .sweep) && !signing.isEmpty && !limiting }

    /// What the foot's verb signs: the sentence's lines, or Sweep's swaps.
    private var signing: [Chain.Item] { verb == .sweep ? sweepItems : all }

    /// The red line when this exact operation would fail.
    private var failNote: String? {
        guard verb == .send || verb == .swap || verb == .sweep, let p = shownPreview else { return nil }
        return YourAccountPreview.failLine(p.checked, swap: verb != .send, network: network.name)
    }

    // MARK: - Warnings (prd §1509 item 2, §1513)

    /// The addresses the sentence pays: each send's, and the one being typed.
    private var recipients: [String] {
        guard verb == .send else { return [] }
        var out = keptSends.map(\.to)
        if let r = resolved, !YourAccountDemo.isYours(r.address) { out.append(r.address) }
        return out.reduce(into: [String]()) { list, a in if !list.contains(where: { WalletWatch.sameAddress($0, a) }) { list.append(a) } }
    }

    /// What the sentence is checked for: its recipients, or a swap's token.
    private var checkKey: String {
        guard verb == .send || verb == .swap, receipt == nil else { return "" }
        let token = verb == .swap ? buy.map { "\($0.token.contract ?? "eth")|\($0.onList)" } : nil
        guard !recipients.isEmpty || token != nil else { return "" }
        return ([account, String(network.chainId), token ?? "-"] + recipients.map { $0.lowercased() }).joined(separator: ";")
    }

    /// The findings for the sentence as it stands, the simulation's refusal first.
    private var shownFindings: [MoveWarnings.Finding] {
        var all = !checkKey.isEmpty && findingsFor == checkKey ? findings : []
        if let fail = failNote { all.append(.fails(fail)) }
        return MoveWarnings.ordered(all)
    }

    private var leadWarning: MoveWarnings.Finding? { shownFindings.first }
    private func warningLine(_ f: MoveWarnings.Finding) -> String {
        MoveWarnings.line(f, short: { YourAccountPreview.short(EIP55.checksum($0)) },
                          day: { $0.formatted(.dateTime.month(.abbreviated).day()) })
    }

    /// The To word takes the colour of a warning about who it is.
    private var toWarningInk: Color? {
        guard let lead = leadWarning else { return nil }
        switch lead {
        case .scam, .sanctioned: return DS.destructiveInk
        case .lookalike, .firstSend: return DS.attentionInk
        case .contract(let token, _, _, _): return token ? nil : DS.attentionInk
        case .fails: return nil
        }
    }

    /// "Send anyway" stands while a warning that arms it is on screen.
    private var warned: Bool { MoveWarnings.arms(shownFindings) }

    /// Look the sentence's addresses and token up, a moment after it
    /// settles: history and OFAC on the phone, GoPlus and Blockscout through
    /// Tor. The demo's come off its table.
    private func recheck() async {
        let key = checkKey
        guard !key.isEmpty else { return }
        try? await Task.sleep(for: .milliseconds(YourAccountDemo.isDemo(account) ? 100 : 400))
        guard !Task.isCancelled else { return }
        let net = network
        let to = recipients
        let token = verb == .swap ? buy : nil
        var found: [MoveWarnings.Finding] = []
        var with: [String] = []
        let sanctions = MoveChecks.sanctions()
        if let sanctions {
            with.append(String(localized: "OFAC's sanctions list, \(sanctions.date.formatted(.dateTime.month(.abbreviated).day().year()))"))
            for a in to + [token?.token.contract].compactMap({ $0 }) where sanctions.addresses.contains(a.lowercased()) {
                found.append(.sanctioned(address: a, listed: sanctions.date))
            }
        }
        if YourAccountDemo.isDemo(account) {
            let demo = YourAccountDemo.findings(to: to.filter { !zkMoneyDeposits.contains($0.lowercased()) }, token: token)
            found += demo.findings
            with += demo.checkedWith
        } else {
            let sent = MoveChecks.sentTo(account, context: context)
            let named = MoveChecks.named()
            let own = Set([account.lowercased()] + [YourAccountKey.address?.lowercased()].compactMap { $0 })
            // A zk.money deposit address is new by design and proven to be
            // the tag's on chain: "never sent here" would be true of every one.
            for a in to where !zkMoneyDeposits.contains(a.lowercased())
                && !MoveWarnings.isKnown(a, sentTo: sent, named: Set(named.keys), own: own) {
                found.append(MoveWarnings.imitated(a, sentTo: sent, named: named, own: own,
                                                   looksLike: AddressSafety.isLookalike) ?? .firstSend)
            }
            // Both services, for every address at once: each is a Tor round
            // trip of a second or more (measured).
            let asked = to + [token?.token.contract].compactMap { $0 }
            var reports: [String: MoveWarnings.Report?] = [:]
            var made: [String: MoveWarnings.Creation?] = [:]
            await withTaskGroup(of: (String, MoveWarnings.Report?, MoveWarnings.Creation?).self) { group in
                for a in asked {
                    group.addTask {
                        async let r = MoveChecks.report(a, chainId: net.chainId)
                        async let c = MoveChecks.creation(a, chainId: net.chainId)
                        return (a, await r, await c)
                    }
                }
                for await (a, r, c) in group { reports[a] = r; made[a] = c }
            }
            let answered = asked.allSatisfy { reports[$0] ?? nil != nil }
            for a in to {
                if let r = reports[a] ?? nil, r.reported { found.append(.scam(address: a, sources: r.sources)) }
                if case .at(let when)? = made[a] ?? nil {
                    found.append(.contract(token: false, unverified: false, ageDays: MoveWarnings.ageDays(when, now: .now),
                                           neverUsed: sent[a.lowercased()] == nil))
                }
            }
            if let token, let contract = token.token.contract {
                if let r = reports[contract] ?? nil, r.reported { found.append(.scam(address: contract, sources: r.sources)) }
                var age: Int?
                if case .at(let when)? = made[contract] ?? nil { age = MoveWarnings.ageDays(when, now: .now) }
                found.append(.contract(token: true, unverified: !token.onList, ageDays: age,
                                       neverUsed: !held.contains { $0.token == token.token }
                                           && !MoveChecks.used(token.token.symbol, by: account, context: context)))
            }
            // Said only when GoPlus was asked something (§83).
            if !asked.isEmpty {
                with.append(answered ? String(localized: "GoPlus's reports (SlowMist, ScamSniffer)") : String(localized: "GoPlus did not answer: not checked"))
            }
        }
        // A contract finding that says nothing is no finding.
        found.removeAll { if case .contract(let t, let u, let d, let n) = $0 {
            MoveWarnings.contractLine(token: t, unverified: u, ageDays: d, neverUsed: n) == nil } else { false } }
        guard !Task.isCancelled, key == checkKey else { return }
        let lookedAlike = found.contains { if case .lookalike = $0 { true } else { false } }
        let wasAlike = findings.contains { if case .lookalike = $0 { true } else { false } } && findingsFor == key
        withAnimation(DS.Motion.standard) { findings = found; checkedWith = with; findingsFor = key }
        // A lookalike shakes the To word once (§1438b, kept).
        // A book name's lookalike already shook as it resolved.
        if lookedAlike, !wasAlike, resolved?.imitates == nil { shake += 1; DSHaptic.failure() }
        #if DEBUG
        if let probe = UserDefaults.standard.string(forKey: "moveWarnProbe"), !probe.isEmpty {
            NSLog("moveWarn| %@ | %@ | verb=%@ | findings=%d | with=%@", probe, leadWarning.map(warningLine) ?? "-",
                  footVerb, shownFindings.count, checkedWith.joined(separator: "; "))
        }
        #endif
    }

    /// **THE COST'S LIST (prd §1876):** in the rows' place, the foot where
    /// it was. Its name closes it; under it, this exact operation.
    private var costShown: Bool { details && receipt == nil && stage == nil && inlineOpen == nil }

    private var costList: some View {
        MoveCostList(name: feeFigure == nil ? String(localized: "Details") : String(localized: "Cost"), value: feeFigure,
                     close: { withAnimation(DS.Motion.standard) { details = false } }) {
            moveDetails
        }
    }

    private var moveDetails: some View {
        let sends = signing.compactMap { item -> String? in if case .send(let p) = item { p.to } else { nil } }
        let to = sends.reduce(into: [String]()) { list, a in if !list.contains(where: { WalletWatch.sameAddress($0, a) }) { list.append(a) } }
        return MoveDetails(preview: shownPreview, swap: verb != .send, to: to, account: account,
                           networkFeeUSD: networkFeeUSD,
                           warnings: shownFindings.map { (warningLine($0), $0.red) },
                           checkedWith: checkedWith,
                           network: networkPicked ? network.name : nil) {
            withAnimation(DS.Motion.standard) { rawOpen = true }
            DSHaptic.selection()
        }
    }

    /// The receipt is a list, as the pickers that stood in its place are
    /// (prd §2065); a warning is one of its rows, never a line over it too.
    private var readyListed: Bool { offersDetails && (deckReady || stepRowsShown) }

    private var readyReceipt: some View {
        MoveReadyReceipt(
            title: readyTitle,
            gets: readyGets,
            preview: shownPreview,
            networkFeeUSD: networkFeeUSD,
            others: readyFacts(listed: true),
            through: verb == .send ? String(localized: "Round-up") : String(localized: "Through"),
            warnings: readyWarnings + (impactWarning.map { [($0, false)] } ?? []) + (offMarketWarning.map { [($0, false)] } ?? []),
            checkedWith: checkedWith,
            network: signing.first?.network.name ?? (networkPicked ? network.name : nil),
            open: receiptDetails,
            onOpen: { withAnimation(DS.Motion.standard) { receiptDetails.toggle() } },
            onRaw: {
                withAnimation(DS.Motion.standard) { rawOpen = true }
                DSHaptic.selection()
            },
            sidesSaid: sidesShown || sweepSidesShown,
            takesSaid: sweepSidesShown)
    }

    /// Sweep's paper says its two sides as Swap's does (2026-12-07).
    private var sweepSidesShown: Bool { verb == .sweep && sweepPlan != nil && readyGets != nil }

    /// **SWEEP'S RECEIPT IS SWAP'S (user, 2026-12-07, of the Move canvas:
    /// "Build both"):** what leaves, large, over what comes back; the
    /// pickers stand over the paper and the tokens under it.
    @ViewBuilder private var sweepSides: some View {
        if sweepSidesShown, let plan = sweepPlan, let gets = readyGets {
            let only = plan.sweeps.count == 1 ? plan.sweeps.first : nil
            let worth = plan.sweptUSD > 0 ? Self.money(plan.sweptUSD) : nil
            // Dollars lead, as on Swap (2026-12-09).
            let leaves = only.map { "\(Self.short($0.units, decimals: $0.decimals)) \($0.symbol)" } ?? sweepCountWord
            MovePadSides(
                from: .init(text: worth ?? leaves,
                            line: [worth == nil ? nil : leaves, String(localized: "From \(network.name)")].compactMap { $0 }.joined(separator: " · "),
                            mark: MoveRowMark(token: only?.symbol, network: Self.networkMark(network)),
                            hint: Text(verbatim: "")) {},
                to: .init(text: gets.worth.map { "≈ " + $0 } ?? gets.figure,
                          line: [String(localized: "To \(network.name)"), gets.worth == nil ? nil : gets.figure].compactMap { $0 }.joined(separator: " · "),
                          mark: MoveRowMark(token: gets.token, network: gets.network),
                          hint: Text(verbatim: "")) {},
                disabled: true)
                .padding(.bottom, DS.Space.s3)
        }
    }

    /// A public move's steps tick under its receipt (prd §2068).
    private var stepRowsShown: Bool {
        receipt == nil && stage != nil && !limiting && (verb == .send || verb == .swap || verb == .sweep || verb == .buy)
    }

    private var readyTitle: String {
        switch verb {
        case .send: String(localized: "This send")
        case .swap: String(localized: "This swap")
        case .sweep: String(localized: "This sweep")
        default: String(localized: "This purchase")
        }
    }

    private var readyGets: MoveReadyReceipt.Gets? {
        if verb == .sweep {
            guard !sweepPricing, !sweepItems.isEmpty, DustSweep.isPositive(sweepBack) else { return nil }
            return .init(figure: "≈ " + Self.short(sweepBack, decimals: Op.eth.decimals) + " " + Op.eth.symbol,
                         token: Op.eth.symbol, network: Self.networkMark(network),
                         worth: ethPrice.flatMap { DustSweep.dollars(sweepBack, decimals: Op.eth.decimals, price: $0) }.map { Self.money($0) })
        }
        guard verb == .swap, let figure = quotePrint, let token = crossBuy ?? buy?.token else { return nil }
        return .init(figure: figure, token: token.symbol, network: Self.networkMark(buyHome), worth: backWorth)
    }

    /// The ledger's lines as the receipt's facts, each with its mark; `listed`
    /// leaves out what the receipt says itself (what comes back, the fee,
    /// where it goes, the price it moves, a quote off the market: the last
    /// two are its warnings, and listed here too they were said twice,
    /// found recording the 3.0.56 reel).
    private func readyFacts(listed: Bool) -> [MoveDeckFacts.Fact] {
        ledgerRows.filter { r in
            r.id != "total" && !(listed && (["get", "fee", "impact", "offMarket"].contains(r.id) || r.id.hasPrefix("through")))
        }.map { r in
            let lead: MoveFactLead = switch r.id {
            case "get": .token((crossBuy ?? buy?.token)?.symbol ?? Op.eth.symbol, network: Self.networkMark(buyHome))
            case "tagGets", "rounds", "roundsMove": .token("USDC")
            case "arrives": .none
            case "people": .none
            case "soldBy": .brand("Bitrefill")
            case "fee": .network(Self.networkMark(network))
            case "impact", "offMarket": .status("exclamationmark.circle.fill", DS.attention)
            default: r.marks.first.map { .brand($0) } ?? .none
            }
            return .init(name: r.name, value: r.value.isEmpty ? nil : r.value, ink: r.value.isEmpty ? r.ink ?? DS.textPrimary : DS.textPrimary, lead: lead)
        }
    }

    /// What comes back in dollars, at the Wallet's own price for it; nil
    /// with no price, and for a dollar, whose figure says it.
    private var backWorth: String? {
        guard let token = crossBuy ?? buy?.token, let back = shownBack?.units, !Self.isDollar(token) else { return nil }
        let held = heldBy[buyHome.chainId]?.first { $0.token == token }?.price
        guard let price = held ?? (token == Op.eth ? ethPrice : nil) else { return nil }
        return Self.money(Op.dollars(back, decimals: token.decimals, price: price))
    }

    private var rawPage: some View {
        let sends = signing.compactMap { item -> String? in if case .send(let p) = item { p.to } else { nil } }
        let to = sends.reduce(into: [String]()) { list, a in if !list.contains(where: { WalletWatch.sameAddress($0, a) }) { list.append(a) } }
        return MoveRawPage(raw: shownPreview?.raw, refusal: shownPreview?.refusal, onBack: {
            withAnimation(DS.Motion.standard) { rawOpen = false }
            DSHaptic.selection()
        }, to: to, from: account)
    }

    /// **SHORT OF ETH HAS A NEXT STEP (ruled 2026-12-08).** "Add 0.0007 ETH
    /// on Robinhood for the fee" told you what was missing and left you to
    /// work out how. Where another network of yours holds dollars it can pay
    /// its own fee from, or ETH, the door under the line opens Swap written
    /// to bring ETH over: three times what is short and never under $3, so
    /// the next few sends are paid too.
    private var getETH: (from: Op.Network, sell: Tokens.Held, amount: String)? {
        guard verb == .send || verb == .swap, let wei = shownPreview?.shortETHWei, let w = Double(wei), w > 0,
              let price = ethPrice, price > 0 else { return nil }
        let dollars = max(3, (w / 1e18 * price * 3).rounded(.up))
        for net in Op.networks where net != network {
            let mine = heldBy[net.chainId] ?? []
            let dollar = YourAccountOp.dollar(on: net).contract?.lowercased()
            if net.usdcGas != nil || net.pimlicoGas != nil,
               let h = mine.first(where: { $0.token.contract?.lowercased() == dollar }), (h.usd ?? 0) >= dollars + 1 {
                return (net, h, String(Int(dollars)))
            }
            if let h = mine.first(where: { $0.token == Op.eth }), (h.usd ?? 0) >= dollars * 2 {
                let eth = dollars / price
                return (net, h, eth.formatted(.number.precision(.significantDigits(2)).locale(Locale(identifier: "en_US_POSIX"))))
            }
        }
        return nil
    }

    @ViewBuilder private var getETHDoor: some View {
        if let way = getETH {
            let short = network
            DSDoorRow(icon: "arrow.left.arrow.right", label: "Get ETH on \(short.name)") {
                network = way.from
                swapDraft("\(way.amount)|\(way.sell.token.symbol)|ETH@\(short.name)")
                NSLog("getETH: %@ %@ on %@ for ETH on %@", way.amount, way.sell.token.symbol, way.from.name, short.name)
            }
        }
    }

    /// ETH's price for the fee: the Wallet's, read with the holdings.
    private var ethPrice: Double? {
        if YourAccountDemo.isDemo(account) { return YourAccountDemo.price(Op.eth) }
        return heldBy.values.joined().first { $0.token == Op.eth && $0.price != nil }?.price
    }

    /// The network fee's ceiling in dollars.
    private var networkFeeUSD: Double? {
        if let units = shownPreview?.gasUSDC, let u = Double(units) { return u / 1_000_000 }
        guard let wei = shownPreview?.feeWei, let price = ethPrice else { return nil }
        return Op.dollars(wei, decimals: 18, price: price)
    }

    /// A send's fee: "Fee up to $0.01", "Fee under a cent".
    private var sendFeePrint: String? {
        guard let wei = shownPreview?.feeWei else { return nil }
        return YourAccountPreview.feePhrase(usd: networkFeeUSD, wei: wei, money: Self.money)
    }

    /// A swap's fee is the network's alone (prd §1539): the pool's fee is in
    /// the price, and nobody stands between to charge another.
    private var swapFeePrint: String? {
        guard let wei = shownPreview?.feeWei else { return nil }
        return YourAccountPreview.feePhrase(usd: networkFeeUSD, wei: wei, money: Self.money)
    }

    /// The sentence the preview is of: its lines' contents, never their
    /// ids (the line being filled is a new value every read), the network
    /// and a round-up's buy.
    private var previewKey: String {
        guard verb == .send || verb == .swap || verb == .sweep, receipt == nil, !signing.isEmpty else { return "" }
        let lines = signing.map { item -> String in
            switch item {
            case .send(let p): "s|\(p.token.contract ?? "eth")|\(p.amount)|\(p.to.lowercased())"
            case .swap(let s): "w|\(s.sell.contract ?? "eth")|\(s.buy.contract ?? "eth")|\(s.amount)|\(s.to?.chainId ?? 0)"
            }
        }
        return ([account, String(network.chainId)] + lines).joined(separator: ";")
    }

    /// **MAX LEAVES THE FEE (prd §2072).** All of your ETH, sent or swapped,
    /// leaves nothing to pay the network with, so Max was refused on every
    /// network but Base (where the fee can come from USDC). Once the preview
    /// has priced the operation, an amount that is all the ETH there is
    /// becomes all of it but the most the fee can be, and a tenth more for a
    /// price that moves before the tap. True when it changed the amount: the
    /// sentence is asked again.
    private func maxLeavesFee(_ p: Chain.Preview) -> Bool {
        guard verb == .send || verb == .swap, let h = with, h.token.contract == nil, p.gasUSDC == nil,
              let fee = p.feeWei, let u = units, u != "0", u == left(h) else { return false }
        let keep = Op.sum(fee, Op.share(fee, percent: 10))
        guard !Op.atMost(u, keep) else { return false }
        inDollars = false
        amount = Op.display(Op.difference(u, keep), decimals: h.token.decimals, places: min(h.token.decimals, 8))
        #if DEBUG
        NSLog("maxLeavesFee| kept %@ wei of %@ for the fee", keep, u)
        #endif
        return true
    }

    /// Ask for the preview once the sentence settles, then again every 40
    /// seconds while it stands, so the operation kept for signing is never
    /// older than `Chain.Prepared.lifetime`: what Raw transaction shows is
    /// what Face ID signs.
    private func repreview() async {
        let key = previewKey
        guard !key.isEmpty else { return }
        // **A SHORTER BEAT BEFORE IT IS ASKED (prd §2007):** 0.4 s after the
        // last change, down from 0.7: the tap waits on this preview, and on
        // the phone it is the longest wait before Face ID. None once a
        // swap's quote has landed for what is written: `requote` already
        // waited out the typing. A quote left from the last amount, drawn
        // for a moment while the new one is asked, still waits.
        if !(verb == .swap && quote != nil && quotedFor == quoteKey) {
            try? await Task.sleep(for: .milliseconds(YourAccountDemo.isDemo(account) ? 150 : 400))
            guard !Task.isCancelled else { return }
        }
        var first = true
        while !Task.isCancelled {
            if stage != nil {
                try? await Task.sleep(for: .seconds(2))
                continue
            }
            // Timed, its requests counted: how long a sentence takes to be
            // ready to sign, and whether its reads ran one after another.
            let log = IngestSupport.TripLog()
            let began = Date()
            let p = await IngestSupport.$tripLog.withValue(log) { await Chain.preview(signing, account: account, roundUp: nil) }
            if first, !YourAccountDemo.isDemo(account), !Task.isCancelled {
                PerfReadings.record("MovePreview", ms: Date().timeIntervalSince(began) * 1000,
                                    note: "\(network.name) · \(Self.tripWords(log))")
            }
            first = false
            guard !Task.isCancelled, key == previewKey else { return }
            withAnimation(DS.Motion.standard) { preview = p; previewFor = key }
            if let p, maxLeavesFee(p) { return }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "moveRawProbe") { Self.logRaw(p) }
            #endif
            if YourAccountDemo.isDemo(account) { return }
            try? await Task.sleep(for: .seconds(40))
        }
    }

    /// What the line being filled is worth in its other unit, or, once a
    /// second line stands, what the whole sentence sells: the money is one
    /// line of small print, never a column (§1466, amends §1442g item 2).
    private var soldPrint: String? {
        let lines = (verb == .send ? keptSends.count : keptSwaps.count) + (units == nil ? 0 : 1)
        if lines > 1, let total = soldDollarsTotal { return String(localized: "\(Self.money(total)) in all") }
        guard let with, units != nil else { return nil }
        return otherUnit(with)
    }

    /// The quote exactly, with its ≈: "≈ 24.86 USDC" (§1479). The sentence
    /// says "24.9 USDC"; this is where the places went.
    private var quotePrint: String? {
        guard let buy, let back = shownBack?.units else { return nil }
        // To another network the token is the one that arrives there, and
        // Across pays exactly what it quoted: no ≈ (prd §1556).
        let token = crossBuy ?? buy.token
        // So does a wrap or an unwrap: one for one (prd §1559). A swap on
        // arrival is a pool's quote again, with its ≈ (prd §1566).
        let exact = quote?.across.map { $0.swap == nil } == true || quote?.wrap != nil
        return (exact ? "" : "≈ ") + Self.figure(back, decimals: token.decimals) + " " + token.symbol
    }

    /// The quote's figure alone, "≈ 38.38", for the To token's row, which
    /// already names the token (prd §1896).
    private var quoteFigure: String? {
        guard let print = quotePrint, let space = print.lastIndex(of: " ") else { return nil }
        return String(print[..<space])
    }

    /// "$0.004", or "0.004 USDC" when dollars are typed. nil when the token
    /// has no price, so there is nothing to flip to.
    private func otherUnit(_ h: Tokens.Held) -> String? {
        guard let price = h.price else { return nil }
        if inDollars {
            let u = units ?? "0"
            return Self.figure(u, decimals: h.token.decimals) + " " + h.token.symbol
        }
        return Self.money(Op.dollars(units ?? "0", decimals: h.token.decimals, price: price))
    }

    private func setDollars(_ dollars: Bool, _ h: Tokens.Held) {
        guard dollars != inDollars else { return }
        guard h.price != nil else {
            say(String(localized: "No dollar price for \(h.token.symbol)"))
            return
        }
        withAnimation(DS.Motion.standard) { flipUnit(h) }
        DSHaptic.selection()
    }

    /// The figure a flip replaced and the figure it wrote, so flipping back
    /// with nothing typed between returns exactly what was there: cents
    /// round, and $24.50 must not come back as 0.009998 ETH (§1442d).
    @State private var flipped: (before: String, after: String, token: String)?

    private func flipUnit(_ h: Tokens.Held) {
        guard let price = h.price else { return }
        let current = units
        let before = amount
        inDollars.toggle()
        if let f = flipped, f.after == amount, f.token == h.id {
            amount = f.before
            flipped = nil
            return
        }
        guard let current else { amount = ""; return }
        amount = inDollars
            ? String(format: "%.2f", Op.dollars(current, decimals: h.token.decimals, price: price))
            : Op.display(current, decimals: h.token.decimals, places: min(h.token.decimals, 8))
        flipped = (before, amount, h.id)
    }

    /// A token figure for the sentence: whole above a thousand, two places
    /// above one, four significant figures under it — so "≈ 28.96 AERO" fits
    /// the line (§1442a). Face ID and the receipt's link say the exact units.
    static func figure(_ units: String, decimals: Int) -> String {
        let v = Double(Op.display(units, decimals: decimals, places: min(decimals, 12))) ?? 0
        if v == 0 { return "0" }
        if v >= 1_000 { return v.formatted(.number.precision(.fractionLength(0))) }
        if v >= 1 { return v.formatted(.number.precision(.fractionLength(0...2))) }
        return v.formatted(.number.precision(.significantDigits(1...4)))
    }

    /// A tile's dollars (prd §1904 item 11): whole dollars from ten up, so
    /// "$324" fits Home's column; under ten, with cents.
    static func money(_ usd: Double, whole: Bool) -> String {
        // Whole dollars from $1 (2026-11-27, user, of Earn's "$2.00" beside
        // "$39": "i'd rather not show the decimals"); cents only under $1.
        guard whole, usd >= 1 else { return money(usd) }
        return usd.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }

    /// Dollars, with cents; under a cent, two significant figures.
    static func money(_ usd: Double) -> String {
        let text: String
        if usd >= 0.01 || usd == 0 {
            text = usd.formatted(.currency(code: "USD"))
        } else {
            text = "$" + usd.formatted(.number.precision(.significantDigits(2)))
        }
        return BalancePrivacy.shared.value(text)
    }

    // MARK: - The choices

    /// The private account's line wherever a list offers it (prd §1779: the
    /// rule in view whenever Aztec is).
    static var aztecRule: String { String(localized: "Aztec to Aztec only") }
    /// **WHAT EACH LIST MAY DO WITH IT (prd §1924, user: "our wallet says
    /// aztec to aztec only but can't you send from aztec to your safe").**
    /// "Aztec to Aztec only" is the ADDRESS's rule (only Aztec pays it), so
    /// it stands where the address is received at; sending from the account
    /// reaches Aztec or goes out to Ethereum, and money comes in from
    /// Ethereum through Shield.
    static var aztecSendRule: String { String(localized: "To Aztec, or out to Ethereum") }
    static var aztecInRule: String { String(localized: "From Ethereum, USDC, ETH or WETH") }
    static var aztecRules: Set<String> { [aztecRule, aztecSendRule, aztecInRule] }

    private func listRow(_ title: String, sub: String? = nil, trailing: String? = nil,
                         mark: String? = nil, on net: Op.Network? = nil, image: String? = nil, brand: String? = nil,
                         remote: String? = nil, symbol: String? = nil, face: String? = nil, dim: Bool = false,
                         picked: Bool = false, bareSymbol: Bool = false, rung: DSTextStyle = MoveSentence.choiceRung,
                         home: Bool = false, titleInk: Color = DS.textPrimary, subInk: Color? = nil,
                         act: @escaping () -> Void) -> some View {
        // A choice is a word a step under the sentence (prd §1681): the
        // mark, the word and its line under it, the figure trailing. The current
        // pick wears the pick's ink, the sentence's word in the list (prd
        // §1616); `dim` is for a row left out.
        let hasLead = face != nil || brand != nil || image != nil || remote != nil || symbol != nil || mark != nil
        return Button(action: act) {
            // The words stand in the rows' column (`MoveChoiceRowLabel`): the
            // mark centred in the row mark's width, the same gap after it, so
            // an open list's words start where the row's answer does.
            // **ONE ROW FOR EVERY LIST (prd §1899 item 1):** a 30pt lead in
            // its column, the name over a grey line, the figure trailing.
            // `home`: the token row's pitch, gap and rungs (`TokenRowLabel`),
            // so To's rows are the Token step's (prd §1923).
            // **ON THE RECEIPT'S GRID (prd §1932):** the mark in the
            // label column, the words where the chips start, one pitch.
            HStack(spacing: 0) {
                if hasLead { Group {
                if let face {
                    // A person: the face the Wallet draws for that address
                    // (its ENS avatar, else its tinted mark), never initials
                    // or an empty column (prd §1534).
                    WalletFace(address: face, size: DS.Face.list, circular: true)
                        .accessibilityHidden(true)
                } else if let brand {
                    // An app's or a company's own mark (`BridgeIcon`), not a
                    // token's (`AssetMark` reads token art only, prd §1481).
                    BridgeIcon(name: brand, size: DS.Face.list, circular: true)
                        .accessibilityHidden(true)
                } else if let image {
                    Image(image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: Self.listMark, height: Self.listMark)
                        .clipShape(Circle())
                        .accessibilityHidden(true)
                } else if let remote {
                    // A picture the read named (Relay's network icon), over
                    // the letters until it lands (prd §1534).
                    RemoteAssetMark(urlString: remote, size: Self.listMark,
                                    monogram: String((mark ?? title).prefix(2)).uppercased(), backing: .white)
                } else if let symbol, bareSymbol {
                    // A VERB'S GLYPH STANDS BARE (prd §1737): in the glyph's
                    // pink in the mark's column, as a Wallet door's and a
                    // Feed section's does. The grey disc was the one plate
                    // under a glyph in the app.
                    Image(systemName: symbol).dsGlyph(.title, weight: .semibold)
                        .foregroundStyle(DS.moveInk)
                        .frame(width: Self.listMark, height: Self.listMark)
                        .accessibilityHidden(true)
                } else if let symbol {
                    // A glyph for what has no logo of its own (Buy's
                    // categories, a person with no face, prd §1534).
                    Circle().fill(DS.fillStrong)
                        .frame(width: Self.listMark, height: Self.listMark)
                        .overlay(Image(systemName: symbol).dsGlyph(.body, weight: .semibold)
                            .foregroundStyle(DS.textSecondary))
                        .accessibilityHidden(true)
                } else if let mark {
                    MoveRowMark(token: mark, network: net.flatMap { Self.networkMark($0) }, size: Self.listMark)
                }
                }.moveListLead() }
                // The name and its line on one line where they fit (a tail,
                // a network); a long line, a private place's rule, under it.
                let name = Text(verbatim: title).dsText(home ? .heading20 : rung)
                    .foregroundStyle(picked ? DS.moveInk : titleInk)
                let subInk = subInk ?? DS.textSecondary
                // **ONE SHAPE PER ROW (prd §2019, the polish pass: Household
                // Safe wrapped its line and Bitrefill kept it beside, so one
                // list stood at two heights, 53pt and 40pt):** the name over
                // its grey line, always, whatever the name's length.
                VStack(alignment: .leading, spacing: 2) {
                    name.lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if let sub {
                        Text(verbatim: sub).dsText(.label15).foregroundStyle(subInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if let trailing {
                    // One line, always: a long name shrinks instead. A balance
                    // or a price, in one column (prd §1899 item 1).
                    Text(verbatim: trailing).dsText(.heading20).foregroundStyle(DS.textPrimary).monospacedDigit()
                        .lineLimit(1).fixedSize()
                }
            }
            .accessibilityAddTraits(picked ? [.isSelected] : [])
            // **THE WALLET'S PITCH (user, 2026-11-26: "please fix moves
            // rows"):** 40pt, as Home, Holdings and Activity (§1482).
            .walletRowPitch()
            .frame(minHeight: MoveDeck.listPitch)
            .contentShape(Rectangle())
            .opacity(dim ? 0.4 : 1)
        }
        .buttonStyle(RowPress())
    }

    /// **TO IS ROWS, THE TOKEN'S ROW (prd §1923, amending §1904 item 11's
    /// tiles for people; user, 2026-11-20: "names are long so it wraps
    /// weirdly", "faces should all be in horizontal rows and should be same
    /// size as tokens are in rest of move").** A face, a mark or a glyph at
    /// the token's 30pt, the whole name on one line, its tail or network
    /// under it: a name is never cut to a tile's column where money goes.
    /// The payment apps' icons in one sideways row, A–Z (prd §2034 item 2):
    /// the one row of tiles in To, since app names are one short word.
    private var peerAppStrip: some View {
        // **ALL FIVE IN THE COLUMN (2026-12-05 walk: Zelle stood cut at the
        // trailing edge):** the deck's scroll clips at the column, so the
        // apps share its width rather than scroll past it.
        // At the accessibility sizes three to a row (2026-12-09: "Cash"
        // alone was wider than a sixth of the column, "Cas…").
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top),
                                 count: typeSize.isAccessibilitySize ? 3 : PeerApp.allCases.count),
                  spacing: DS.Space.s3) {
            ForEach(PeerApp.allCases, id: \.self) { app in
                Button {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { peerApp = app; to = "" }
                    textFocus = .to
                } label: {
                    VStack(spacing: DS.Space.s1) {
                        // The fields' size, never a third (2026-12-08: 44pt
                        // beside 40 and 30), and no caption under the 11pt
                        // floor (0.8 of 12 was 9.6).
                        MoveRowMark(brand: app.name, size: MovePad.pillMark)
                        // Two lines before a cut: on an iPhone SE "Cash App"
                        // read "Cash A…" (the page pass, 2026-12-09).
                        Text(verbatim: app.name).dsText(.label15).foregroundStyle(DS.textPrimary)
                            .lineLimit(2).minimumScaleFactor(0.92)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Send to \(app.name)"))
            }
        }
        .padding(.top, DS.Space.s2)
        .padding(.bottom, DS.Space.s4)
        .task { await PeerSendMove.shared.loadWaits() }
    }

    /// The handle rows: on the app picked first, the handle typed and who
    /// you paid there; otherwise the apps a typed handle belongs to, those
    /// asked first only where Peer found it.
    @ViewBuilder private func peerRows(_ q: String) -> some View {
        let typed = to.trimmingCharacters(in: .whitespaces)
        let apps: [PeerApp] = {
            if let app = peerApp { return typed.isEmpty ? [] : [app] }
            let could = PeerSend.apps(forTyped: typed)
            // An @name stands only on the apps Peer found it on (prd §2034
            // item 3); a $cashtag, a paypal.me link and a Zelle address are
            // checked when Peer registers them, before anything is signed.
            return could.filter { ![.venmo, .revolut, .wise].contains($0) || (peerFound.handle == typed && peerFound.apps.contains($0)) }
        }()
        let paid = PeerSends.shared.sales.filter { s in peerApp.map { s.app == $0 } ?? false }
        let recentThere = Array(Dictionary(grouping: paid, by: { PeerSend.bare($0.handle, for: $0.app).lowercased() }).values
            .compactMap(\.first).sorted { $0.at > $1.at }.prefix(2))
        let atTag = peerApp == nil ? ZkMoneyWire.atTag(typed) : nil
        if !apps.isEmpty || atTag != nil || (peerApp != nil && !recentThere.isEmpty) {
            listHeader(peerApp.map { typed.isEmpty ? String(localized: "Recent on \($0.name)") : $0.name } ?? String(localized: "Payment apps"), first: true)
        }
        ForEach(apps, id: \.self) { app in
            toRow(app.shown(typed), sub: [app.name, PeerSendMove.shared.waitWords(app)].compactMap { $0 }.joined(separator: " · "),
                  image: Self.peerMark(app), symbol: Self.peerMark(app) == nil ? "dollarsign.circle" : nil) {
                pickPeer(app, typed)
            }
        }
        if typed.isEmpty {
            ForEach(recentThere) { sale in
                toRow(sale.app.shown(sale.handle), sub: sale.app.name, image: Self.peerMark(sale.app),
                      symbol: Self.peerMark(sale.app) == nil ? "dollarsign.circle" : nil) {
                    pickPeer(sale.app, sale.handle)
                }
            }
        }
        // An @name is also zk.money's spelling of a tag (prd §1767): its row
        // stands beside the apps, and a tap reads it as the tag.
        if let atTag {
            toRow(atTag, sub: "zk.money", mark: atTag) {
                DSHaptic.selection()
                to = atTag
            }
        }
        Color.clear.frame(height: 0)
            .task(id: typed) { await findPeerHandle(typed) }
            .task { await PeerSendMove.shared.loadWaits() }
            .containerValue(\.bubbleHidden, true)
    }

    /// Asks Peer which of Venmo, Revolut and Wise know an @name.
    private func findPeerHandle(_ typed: String) async {
        guard peerApp == nil, PeerSend.apps(forTyped: typed).contains(.venmo) else { return }
        if peerFound.handle == typed { return }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        if DemoMode.isActive {
            withAnimation(DS.Motion.standard) { peerFound = (typed, [.venmo]) }
            return
        }
        var found: [PeerApp] = []
        await withTaskGroup(of: PeerApp?.self) { group in
            for app in [PeerApp.revolut, .venmo, .wise] {
                group.addTask { @MainActor in
                    (try? await PeerSendEngine.shared.check(app: app.rawValue, handle: typed)) == true ? app : nil
                }
            }
            for await app in group { if let app { found.append(app) } }
        }
        guard !Task.isCancelled, typed == to.trimmingCharacters(in: .whitespaces) else { return }
        withAnimation(DS.Motion.standard) { peerFound = (typed, found.sorted { $0.rawValue < $1.rawValue }) }
    }

    private func pickPeer(_ app: PeerApp, _ handle: String, amount: String? = nil) {
        DSHaptic.selection()
        textFocus = nil
        withAnimation(DS.Motion.standard) { open = nil; peerPick = PeerPick(app: app, handle: handle, amount: amount) }
    }

    /// **A PAYMENT APP'S HANDLE IS SENT BY PEER'S OWN SEND (prd §2034;
    /// 2026-12-05 walk).** Typed on an app and left unpicked, the pad stood
    /// with a grey Hold to send that could never act and Add another under
    /// it: Next carries the handle, and a dollar figure, to Peer's page.
    private var peerHandoff: (app: PeerApp, handle: String)? {
        guard verb == .send, let app = peerApp, resolved == nil else { return nil }
        let handle = to.trimmingCharacters(in: .whitespaces)
        return handle.isEmpty ? nil : (app, handle)
    }

    /// The figure in dollars, for Peer's page: typed in dollars, or in USDC.
    private var peerDollars: String? {
        guard amountAboveZero else { return nil }
        return amountInDollars || with?.token.symbol == "USDC" ? amount : nil
    }

    /// An app's bundled mark, or nil where none is bundled yet.
    static func peerMark(_ app: PeerApp) -> String? {
        let name = BridgeIconArt.assetName(for: app.name)
        return UIImage(named: name) != nil ? name : nil
    }

    private func toRow(_ title: String, sub: String? = nil, trailing: String? = nil, mark: String? = nil, image: String? = nil,
                       symbol: String? = nil, face: String? = nil, bareSymbol: Bool = false,
                       titleInk: Color = DS.textPrimary, subInk: Color? = nil, act: @escaping () -> Void) -> some View {
        listRow(title, sub: sub, trailing: trailing, mark: mark, image: image, symbol: symbol, face: face, bareSymbol: bareSymbol,
                home: true, titleInk: titleInk, subInk: subInk, act: act)
    }

    /// **EACH OF YOUR PLACES SAYS WHAT IT HOLDS (user, 2026-12-07, of To's
    /// Private rows: "it also doesn't show their balances").** Home's own
    /// sum for each place (`FeedScreen.privatePlaces`), as From's lines
    /// print it, so the two lists never disagree.
    private var yourPlaceTotals: [String: Double] {
        let held = Dictionary(FeedScreen.privatePlaces.map { ($0.id, $0.usd) }, uniquingKeysWith: { a, _ in a })
        let ids = ["aztec": FeedScreen.homeAztecPlace, "pools": FeedScreen.homePoolsPlace,
                   "railgun": FeedScreen.homeRailgunPlace, "tacit": FeedScreen.homeTacitPlace]
        return ids.compactMapValues { id in held[id] ?? nil }
    }

    /// Your public money, as Home's Public rows print it (`placeTotal`),
    /// or what Move read on each network before Home has drawn.
    private var yourPublicTotal: Double {
        let home = FeedScreen.publicPlaceFigures.values.reduce(0, +)
        if home >= 0.01 { return home }
        return heldBy.values.joined().reduce(0) { $0 + ($1.usd ?? 0) }
    }

    private func placeFigure(_ usd: Double?) -> String? {
        guard let usd, usd >= 0.01 else { return nil }
        return WalletValue.exactMoney(usd)
    }

    /// **THE WARNING COMES TO THE ACT (round 2, 2026-12-08).** A pasted
    /// address that imitates one you know: both whole, the difference
    /// marked, a row to the one you know. It stands in the warning's line,
    /// and on the slip in its row's place (`readyWarnings`).
    private var lookalikePair: MoveLookalikePair? {
        guard verb == .send, receipt == nil, let pasted = resolved?.address,
              let found = shownFindings.first(where: { if case .lookalike = $0 { true } else { false } }),
              case .lookalike(let real, let name, let paid) = found else { return nil }
        return MoveLookalikePair(
            pasted: pasted, known: real,
            knownWords: name.map { String(localized: "\($0), in your contacts") }
                ?? paid.map { String(localized: "You paid it on \($0.formatted(.dateTime.month(.abbreviated).day()))") }
                ?? String(localized: "Yours"),
            sendKnown: { sendToKnown(real, name: name) })
    }

    /// The slip's warning rows: a lookalike is said by its pair over the slip.
    private var readyWarnings: [(String, Bool)] {
        shownFindings.filter { f in
            guard lookalikePair != nil, case .lookalike = f else { return true }
            return false
        }.map { (warningLine($0), $0.red) }
    }

    /// The lookalike's way out: To becomes the address it imitated.
    private func sendToKnown(_ address: String, name: String?) {
        DSHaptic.selection()
        let checked = EIP55.checksum(address)
        to = checked
        resolved = Recipient(address: checked, name: name ?? AddressBook.shared.name(for: checked), imitates: nil)
        pick {}
    }

    /// **BACK TO YOUR PUBLIC ACCOUNT (user, 2026-12-07: "shouldn't public
    /// also be there? i mean you can send from private to public").** To
    /// becomes you, as typing your own address does, and From's list,
    /// Private's places first, says which pays; every private place already
    /// takes money back to you when you are the recipient.
    private func takeBackToPublic() {
        DSHaptic.selection()
        let address = EIP55.checksum(account)
        to = address
        resolved = Recipient(address: address, name: String(localized: "yourself"), imitates: nil)
        pick {}
    }

    /// Sweep's trust rule (`DustSweep.Holding.trusted`) with Holdings' dust
    /// line: the network's coin, its dollar, a token on its list, one a swap
    /// here bought or an app's own (TAC) is trusted; anything else worth
    /// under `WalletIngest.holdingFloor` is spam. Before the list is read,
    /// nothing is judged.
    static func looksLikeSpam(_ h: Tokens.Held, on net: Op.Network, listed: [Tokens.Listed]?) -> Bool {
        guard let listed, let contract = h.token.contract?.lowercased() else { return false }
        guard let usd = h.usd, usd < WalletIngest.holdingFloor else { return false }
        if contract == Op.dollar(on: net).contract?.lowercased() { return false }
        if listed.contains(where: { $0.onList && $0.id == h.id }) { return false }
        if (Tokens.appTokens[net.chainId] ?? []).contains(where: { $0.id == h.id }) { return false }
        if Tokens.remembered(on: net).contains(where: { $0.contract?.lowercased() == contract }) { return false }
        return true
    }

    /// The network Privacy Pools stands on, as a list names it. The demo
    /// names a real account's (Ethereum), never a DEBUG build's Sepolia
    /// (2026-12-05 walk).
    static var poolsNetworkName: String {
        DemoMode.isActive ? Op.ethereum.name
            : (PrivacyNetwork.current(debugAsks: PrivateMove.debugNetwork) ?? .ethereum).name
    }

    /// **ONE FIGURE PER PLACE (2026-12-05 walk: Base $692 here, $848 on
    /// Home):** a network's total on Send and Swap is Home's Public row for
    /// it (`FeedScreen.publicPlaceFigures`, Aave's lending counted there),
    /// printed as Home prints it; Spend's list, which holds only what pays,
    /// keeps its own sum, as does any page Home has not drawn for.
    private func placeTotal(_ net: Op.Network, worth: Double) -> String? {
        if verb != .buy, let home = FeedScreen.publicPlaceFigures[net.name], home >= 0.01 {
            return WalletValue.exactMoney(home)
        }
        return worth > 0 ? Self.money(worth, whole: true) : nil
    }

    private var withList: some View {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        // Spend looks on every network (prd §1666): what pays is turned into
        // USDC on Base first, wherever it is. Send, Swap and Spend list every
        // network's tokens, one pick for both (prd §1909, §1910).
        let all: [(key: String, net: Op.Network, held: Tokens.Held)] = lookIn.flatMap { n in
            (heldBy[n.chainId] ?? []).map { ("\(n.chainId)|\($0.id)", n, $0) }
        }
        // **NO AIRDROP SPAM (2026-12-05 screen walk: PEPE2 was offered):** a
        // token off the network's list, never bought here, worth under
        // Holdings' floor, is what an airdrop leaves; it is not offered.
        let trusted = all.filter { row in !Self.looksLikeSpam(row.held, on: row.net, listed: listedBy[row.net.chainId]) }
        let rows: [(key: String, net: Op.Network, held: Tokens.Held)] = trusted
        .filter { q.isEmpty || $0.held.token.symbol.lowercased().hasPrefix(q) }
        // What the whole swap buys is never also what it sells.
        .filter { row in lockedBuy.map { row.held.token != $0 || verb != .swap } ?? true }
        // Spend pays with ETH or USDC on Base or Ethereum (prd §1666).
        .filter { row in verb != .buy || SpendTopUp.pays(row.held.token, on: row.net) }
        // **NO DUST (prd §2017, user, 2026-11-28, of "TAC 0.00000000201
        // $0.0000000013": "tac is showing all those decimals, not good"):**
        // a token priced under a cent is nothing to move; one with no price
        // yet stays.
        .filter { row in row.held.usd.map { $0 >= 0.01 } ?? true }
        // Biggest first, whichever network it is on.
        .sorted { ($0.held.usd ?? -1) > ($1.held.usd ?? -1) }
        // **BY WORTH, NOT BY NETWORK (prd §1916, user, 2026-11-19: "do you
        // think we need to say which networks … if we already have badges?"):**
        // one grid, biggest first; each face's badge says where it is.
        // **PUBLIC BY NETWORK, AS HOLDINGS (prd §1988, amends §1916; user,
        // 2026-11-26: "shouldn't your public account separate by network like
        // we do in holdings?"):** each network a grey side head under Public,
        // richest first, its tokens by worth, each row its amount.
        let netOrder = Dictionary(grouping: rows, by: { $0.net.chainId })
            .map { (id: $0.key, worth: $0.value.reduce(0.0) { $0 + ($1.held.usd ?? 0) }) }
            .sorted { $0.worth > $1.worth }.map(\.id)
        let publicPlaces = netOrder.compactMap { id -> MoveTokenPlace? in
            let here = rows.filter { $0.net.chainId == id }
            guard let net = here.first?.net else { return nil }
            // What the place's line says when the list folds (prd §2016): how
            // many tokens are there, and what they are worth.
            let worth = here.reduce(0.0) { $0 + ($1.held.usd ?? 0) }
            let count = here.count == 1 ? String(localized: "1 token") : String(localized: "\(here.count) tokens")
            return MoveTokenPlace(id: "public|\(id)", title: net.name, group: String(localized: "Public"), choices: here.map { row in
                let h = row.held
                return MoveTokenChoice(id: row.key, symbol: h.token.symbol, network: row.net.name, badge: Self.networkMark(row.net),
                                       sub: h.usd.map { Self.money($0, whole: true) } ?? Op.spoken(left(h), decimals: h.token.decimals),
                                       // With no price the figure IS the amount: never said twice.
                                       line: h.usd == nil ? nil : Op.spoken(left(h), decimals: h.token.decimals),
                                       picked: with?.id == h.id && networkPicked && row.net == network,
                                       // The token From already holds does not
                                       // share the chip's flight key: with every
                                       // place open its row is on screen beside
                                       // the chip, and two marks under one key
                                       // threw the chip down to the row (2026-12-08).
                                       flies: !(with?.id == h.id && row.net == network)) {
                    pick { takeToken(h, on: row.net) }
                }
            }, mark: Self.networkMark(net), word: count, wordCounts: true, total: placeTotal(net, worth: worth))
        }
        // **TWO PRIVATE PLACES, TWO TITLES (prd §1908):** your private balance
        // (Privacy Pools, Railgun) by network, then your private account on
        // Aztec in its own ink, only where Aztec can pay the To (§1907).
        let privateRows = verb == .send ? privateWithRows(q) : verb == .swap ? privateSwapRows(q) : []
        func privateChoices(_ list: [(key: String, symbol: String, network: String, amount: String, usd: Double?, act: () -> Void)],
                            badge: (String) -> String?) -> [MoveTokenChoice] {
            list.map { p in
                // The place's side head names it: the line is the amount (prd §1988).
                MoveTokenChoice(id: p.key, symbol: p.symbol, network: p.network, badge: badge(p.network),
                                sub: p.usd.map { Self.money($0, whole: true) } ?? p.amount, line: p.amount) {
                    pick {}
                    p.act()
                }
            }
        }
        // **EACH PRIVATE PLACE BY ITS NAME (prd §1929):** Privacy Pools,
        // Railgun and Aztec, as Home and Receive name them.
        let pools = privateRows.filter { $0.key.hasPrefix("pools|") }
        let railgunHeld = privateRows.filter { !$0.key.hasPrefix("pools|") && !$0.key.hasPrefix("aztec|") }
        let aztec = aztecCanPay ? privateRows.filter { $0.key.hasPrefix("aztec|") } : []
        let badge: (String) -> String? = { name in Op.networks.first { $0.name == name }.flatMap { Self.networkMark($0) } }
        // Each private place's line as From draws it: its mark, its network
        // and Home's own sum for it (`FeedScreen.privatePlaces`).
        let held = Dictionary(uniqueKeysWithValues: FeedScreen.privatePlaces.map { ($0.id, $0.usd) })
        // Home's figure, as Home prints it (whole dollars, rounded alike).
        let sum: (String) -> String? = { id in (held[id] ?? nil).map { $0 < 0.01 ? "$0" : WalletValue.exactMoney($0) } }
        let privateNet = Self.poolsNetworkName
        let privatePlaces: [MoveTokenPlace] = [
            MoveTokenPlace(id: "aztec", title: "Aztec", group: String(localized: "Private"),
                           choices: privateChoices(aztec) { _ in "brand-aztec" },
                           // Its name says where it is: no word repeats it.
                           mark: "brand-aztec", word: nil, total: sum(FeedScreen.homeAztecPlace)),
            MoveTokenPlace(id: "pools", title: "Privacy Pools", group: String(localized: "Private"), choices: privateChoices(pools, badge: badge),
                           mark: "brand-privacy-pools", word: privateNet, total: sum(FeedScreen.homePoolsPlace)),
            MoveTokenPlace(id: "railgun", title: "Railgun", group: String(localized: "Private"), choices: privateChoices(railgunHeld, badge: badge),
                           mark: "brand-railgun", word: Op.ethereum.name, total: sum(FeedScreen.homeRailgunPlace)),
            // **TACIT, A PLACE OF ITS OWN (prd §1977):** its private TAC on
            // the Tacit chain, sent back to public by Tacit's other Send.
            // **STARFISH INSIDE IT (owner, 2026-12-22: "starfish should be
            // with Tacit in a Tacit category").** It stood as a place of its
            // own under the same mark, and Tacit's figure, Home's, counted
            // its money too. A token there says Starfish on its line, as
            // Home's do, and opens its Take out.
            MoveTokenPlace(id: "tacit", title: "Tacit", group: String(localized: "Private"), choices: tacitFromChoices + starfishFromChoices,
                           mark: "brand-tacit", word: nil, total: sum(FeedScreen.homeTacitPlace)),
        ]
        // **PRIVATE BY WORTH, AS PUBLIC (prd §2016, user, 2026-11-28: "private
        // should be ordered by amount just like public is"):** richest first,
        // as Home lists them; a place with no reading yet stands last.
        let worthOf: [String: Double] = [
            "aztec": (held[FeedScreen.homeAztecPlace] ?? nil) ?? -1, "pools": (held[FeedScreen.homePoolsPlace] ?? nil) ?? -1,
            "railgun": (held[FeedScreen.homeRailgunPlace] ?? nil) ?? -1, "tacit": (held[FeedScreen.homeTacitPlace] ?? nil) ?? -1,
        ]
        // **PRIVATE FIRST (user, 2026-12-07):** private is the default, so
        // its places lead and Public follows, one tap away.
        let places = privatePlaces.sorted { (worthOf[$0.id] ?? -1) > (worthOf[$1.id] ?? -1) } + publicPlaces
        // **EVERY PLACE ARRIVES FOLDED (prd §2016, user, 2026-11-28: "it
        // should show under public Base, Ethereum, Robinhood collapsible like
        // Aztec, Privacy Pools, Railgun and Tacit are").** Public's networks
        // fold as Private's places do; typing opens them all.
        return VStack(alignment: .leading, spacing: 0) {
            // **SWEEP LEADS (user, 2026-12-09):** it is chosen at the start,
            // in place of a token, so it stands over the tokens, not under.
            if verb == .swap, q.isEmpty {
                // The list's own row, so its glyph and words stand in the
                // places' columns.
                listRow(String(localized: "Sweep small tokens"), symbol: "wind", bareSymbol: true, home: true) { pickVerb(.sweep) }
                    .padding(.bottom, DS.Space.s2)
            }
            // Swap picks what it sells from what you hold, as Send picks
            // what it sends: the same bubbles over the same list (2026-12-14).
            if verb == .send || verb == .swap, q.isEmpty {
                MovePlaceBubbles(places: places)
            } else {
                MoveTokenGrid(places: places, folds: true, allOpen: !q.isEmpty)
            }
            if places.allSatisfy({ $0.choices.isEmpty }) {
                if !heldEverywhere && (!networkPicked || heldBy[network.chainId] == nil) {
                    readingLine
                } else if q.isEmpty, lookIn.count == 1, unread.contains(network.chainId) {
                    readFailedLine([network.chainId])
                } else {
                    Text(verbatim: !q.isEmpty ? String(localized: "You have no \(search.trimmingCharacters(in: .whitespaces).uppercased())")
                         : lookIn.count == 1 ? String(localized: "Nothing on \(network.name) yet")
                         : String(localized: "Nothing to spend yet"))
                        .dsText(.body20).foregroundStyle(DS.textSecondary).frame(minHeight: 44)
                }
            } else if q.isEmpty {
                olderReadingStamp
            }
        }
    }

    /// Your private TAC on the Tacit chain, a From on Send only, while the
    /// last reading holds some (prd §1977).
    /// Starfish's tokens as From lists them; each opens Take out on it.
    private var starfishFromChoices: [MoveTokenChoice] {
        let starfish = TacitStarfish.shared
        guard verb == .send, YourAccountKey.address != nil || starfish.shows else { return [] }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return starfish.held.filter { TacitStarfish.assets[$0.symbol] != nil }
            .filter { q.isEmpty || $0.symbol.lowercased().contains(q) || "starfish".contains(q) || "tacit".contains(q) }
            .map { coin in
                MoveTokenChoice(id: "starfish|" + coin.symbol, symbol: coin.symbol, network: "Starfish", badge: "brand-tacit",
                                sub: starfish.usd(coin).map { Self.money($0, whole: true) } ?? TacitStarfish.amountText(coin.amount, coin.symbol),
                                line: "Starfish · " + TacitAccountRows.amount(coin.amount)) {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { open = nil; chrome.moveStarfishOut = coin.symbol }
                }
            }
    }

    private var tacitFromChoices: [MoveTokenChoice] {
        // Only while Tacit can pay To (prd §1988): an address read, or a Tacit one.
        guard verb == .send, YourAccountKey.address != nil || DemoMode.isActive, sendsFromTacit,
              let tac = TacitAccount.shared.reading?.privateTAC, tac > 0 else { return [] }
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.isEmpty || "tac".contains(q) || "tacit".contains(q) else { return [] }
        let usd = TacitAccount.shared.tacPrice.map { tac * $0 }
        return [MoveTokenChoice(id: "tacit|TAC", symbol: "TAC", network: String(localized: "Tacit chain"), badge: "brand-tacit",
                                sub: usd.map { Self.money($0, whole: true) } ?? "\(TacitAccountRows.amount(tac)) TAC",
                                line: TacitAccountRows.amount(tac)) {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { open = nil; tacitPayTo = typedTacit; tacitElse = tacitOutsider; tacitOutOpen = true }
        }]
    }

    /// A token picked off the one list: its network with it (prd §1909).
    /// A swap's For stays where it can still arrive, as a pick on another
    /// network would leave it (prd §1910).
    private func takeToken(_ h: Tokens.Held, on net: Op.Network) {
        let keep = buy
        let home = buyHome
        if !networkPicked || net != network { switchNetwork(net) }
        if verb == .swap, let keep, buy == nil, keep.token != h.token {
            if home == network {
                buy = keep
                destinationPicked = true
            } else if destinations.contains(home), Self.arrives(keep.token, from: network, on: home) {
                buy = keep
                buyOn = home
                destinationPicked = true
            }
        }
        // Spend's amount is the card's value in dollars, whatever pays.
        if verb == .buy { with = h } else { choose(h) }
    }

    /// Your private tokens as Send's "what" rows (prd §1719): what your
    /// private balance holds on Ethereum (Privacy Pools' approved notes, by
    /// token) and on Aztec, biggest first, filtered as the list is.
    ///
    /// **ONLY A PLACE THAT CAN PAY TO (2026-12-11, prd §1988).** Each place's
    /// rows stand only while it can pay what To holds, and carry it along: the
    /// pad rewrite (12-05) left the guards unread, so a Railgun row with a 0zk
    /// address in To went back to your own account, and Privacy Pools dropped
    /// a 0zk, Aztec or Tacit address it cannot pay.
    private func privateWithRows(_ q: String) -> [(key: String, symbol: String, network: String, amount: String, usd: Double?, act: () -> Void)] {
        var out: [(key: String, symbol: String, network: String, amount: String, usd: Double?, act: () -> Void)] = []
        if PrivateMove.available, poolsCanPay {
            let pools = PrivateMoneyStore.shared
            // By token and by the network the money is on (the row's own,
            // never the build's test network).
            var byToken: [String: (symbol: String, network: String, amount: Decimal, usd: Double?)] = [:]
            for r in pools.rows where r.kind == .held {
                let units = (Decimal(string: r.amount) ?? 0) / pow(10, r.decimals)
                let usd = PrivateMoney.rowUSD(r, prices: pools.shownPrices)
                let key = "\(r.chainId)|\(r.symbol)"
                let was = byToken[key]
                byToken[key] = (r.symbol, PrivateMoney.network(r.chainId), (was?.amount ?? 0) + units,
                                usd.map { $0 + (was?.usd ?? 0) } ?? was?.usd)
            }
            for (key, v) in byToken {
                let symbol = v.symbol, net = v.network
                let amount = NSDecimalNumber(decimal: v.amount).doubleValue
                    .formatted(.number.precision(.significantDigits(1...4)))
                out.append(("pools|" + key, symbol, net, amount, v.usd, { [self] in
                    if privateMove.symbol != symbol { privateMove.amount = "" }
                    privateMove.symbol = symbol
                    goPrivate(.send)
                }))
            }
        }
        // Railgun's tokens (prd §1721): picking one sends it to the recipient
        // already in the sentence through a broadcaster, or takes it back to
        // your account when there is none (§1721 item 3).
        let railgun = RailgunHoldings.shared
        for h in railgun.spendableShown where sendsFromRailgun {
            out.append(("railgun|" + h.id, h.symbol, "Ethereum", RailgunHoldings.figure(h.spendable, decimals: h.decimals),
                        railgun.usd(h, units: h.spendable), { [self] in
                goRailgun(.takeBack, contract: h.contract, recipient: railgunPayee)
            }))
        }
        if AztecProver.isAvailable, YourAccountKey.address != nil || DemoMode.isActive, aztecCanPay {
            let aztec = AztecAccountStore.shared
            if aztec.isShown {
                for h in aztec.privateHeld {
                    out.append(("aztec|" + h.name, h.name, "Aztec", FeedScreen.aztecFigure(h, units: h.privateUnits),
                                aztec.usd(h, units: h.privateUnits), { [self] in
                        aztecMove.symbol = h.name
                        // An Aztec address already typed in To goes along (prd §1988).
                        let typed = to.trimmingCharacters(in: .whitespacesAndNewlines)
                        goAztec(.send, recipient: AztecAddressText.isAztec(typed) ? typed.lowercased() : resolved?.address)
                    }))
                }
            }
        }
        return out.filter { q.isEmpty || $0.symbol.lowercased().hasPrefix(q) }
            .sorted { ($0.usd ?? -1) > ($1.usd ?? -1) }
    }

    /// Your private tokens Swap can sell (prd §1875): what Railgun holds,
    /// spendable now, biggest first, filtered as the list is.
    private func privateSwapRows(_ q: String) -> [(key: String, symbol: String, network: String, amount: String, usd: Double?, act: () -> Void)] {
        var out: [(key: String, symbol: String, network: String, amount: String, usd: Double?, act: () -> Void)] = []
        // What 0xBow has approved in Privacy Pools (2026-12-14): it swaps
        // inside the pool, and never comes out.
        for h in PoolsSwap.held {
            out.append(("pools|" + h.symbol, h.symbol, "Ethereum", h.figure, h.usd, { [self] in
                pick { poolsSwapFrom = h.symbol }
            }))
        }
        guard RailgunPocket.available else { return out.filter { q.isEmpty || $0.symbol.lowercased().hasPrefix(q) } }
        let railgun = RailgunHoldings.shared
        out += railgun.spendableShown.map { h in
            ("railgun|" + h.id, h.symbol, "Ethereum", RailgunHoldings.figure(h.spendable, decimals: h.decimals),
             railgun.usd(h, units: h.spendable), { [self] in goRailgun(.swap, contract: h.contract) })
        }
        return out.filter { q.isEmpty || $0.symbol.lowercased().hasPrefix(q) }
        .sorted { ($0.usd ?? -1) > ($1.usd ?? -1) }
    }

    /// What For offers, on the picked network or on each: what you hold
    /// there, then its ETH and USDC, until something is typed (prd §1617).
    private var buyRows: [(key: String, net: Op.Network, listed: Tokens.Listed)] {
        let typed = !search.trimmingCharacters(in: .whitespaces).isEmpty
        var out: [(key: String, net: Op.Network, listed: Tokens.Listed)] = []
        var seen: Set<String> = []
        // This network, then each other it can arrive on (prd §1566): what
        // can arrive there, its ETH and USDC until something is typed (§1617).
        if crossesInFor {
            // **EVERY NETWORK IT CAN ARRIVE ON (prd §1910):** For has no
            // Network row; this one first, each other under its title.
            for n in destinations {
                let pool = (typed ? (found[n.chainId] ?? []) : []) + (listedBy[n.chainId] ?? [])
                var rows = Tokens.matches(search, in: pool, held: heldBy[n.chainId] ?? [], shows: Tokens.offeredUnasked)
                if let p = pasted[n.chainId], !rows.contains(where: { $0.id == p.id }) { rows.insert(p, at: 0) }
                if n == network {
                    // **THE FLIP IS A PICK (prd §1915):** what you sell stays
                    // in the second list while the swap can turn round, and
                    // picking it does.
                    if flipHeld == nil { rows = rows.filter { $0.token != with?.token } }
                } else {
                    // Never its WETH: ETH is ETH there (prd §1559).
                    let weth = YourAccountSwap.book(n.chainId)?.weth
                    rows = rows.filter { Self.arrives($0.token, from: network, on: n) && $0.token.contract?.lowercased() != weth }
                }
                for l in rows {
                    let key = "\(n.chainId)|\(l.id)"
                    if seen.insert(key).inserted { out.append((key, n, l)) }
                }
            }
            return out
        }
        for n in lookIn {
            let pool = (typed ? (found[n.chainId] ?? []) : []) + (listedBy[n.chainId] ?? [])
            var rows = Tokens.matches(search, in: pool, held: heldBy[n.chainId] ?? [], shows: Tokens.offeredUnasked)
            if let p = pasted[n.chainId], !rows.contains(where: { $0.id == p.id }) { rows.insert(p, at: 0) }
            for l in rows where !(n == network && networkPicked && l.token == with?.token && flipHeld == nil) {
                let key = "\(n.chainId)|\(l.id)"
                if seen.insert(key).inserted { out.append((key, n, l)) }
            }
        }
        return out
    }

    /// **THE SECOND LIST IS SEND'S (prd §2030, user, 2026-11-30: "it's list
    /// is confusing and unclear why it is showing what it is showing", "i
    /// need you proposal to be aligned w/ how it is in send").** Public, a
    /// line per network with its count and what you hold there, its tokens
    /// under it; it was every network's list run together under no head.
    private var buyPlaces: [MoveTokenPlace] {
        let rows = buyRows
        var order: [Op.Network] = []
        for r in rows where !order.contains(r.net) { order.append(r.net) }
        // Private first, as From lists it (user, 2026-12-07): Tacit's place
        // leads, Public's networks follow.
        return tacitSwapPlace + order.map { net in
            let held = heldBy[net.chainId] ?? []
            let here = rows.filter { $0.net == net }
            let worth = here.reduce(0.0) { sum, row in sum + (held.first { $0.id == row.listed.id }?.usd ?? 0) }
            let count = here.count == 1 ? String(localized: "1 token") : String(localized: "\(here.count) tokens")
            let choices = here.map { row -> MoveTokenChoice in
                let l = row.listed
                let mine = held.first { $0.id == l.id }
                let amount = mine.map { Op.spoken($0.units, decimals: $0.token.decimals) }
                // Send's row: the amount beside the name, its dollars
                // trailing; a token you hold none of is its name alone, and
                // one off the list says so in amber.
                let unlisted = String(localized: "Unlisted")
                return MoveTokenChoice(id: row.key, symbol: l.token.symbol, network: row.net.name, badge: Self.networkMark(row.net),
                                       sub: l.onList ? (mine?.usd.map { Self.money($0, whole: true) } ?? amount) : unlisted,
                                       subInk: l.onList ? nil : DS.attentionInk,
                                       line: l.onList ? (mine?.usd == nil ? "" : amount) : unlisted,
                                       picked: buy?.id == l.id && buyHome == row.net,
                                       flies: !(row.net == network && l.token == with?.token) && !(buy?.id == l.id && buyHome == row.net)) {
                    // Your sold token, picked as the other side: the swap turns
                    // round (prd §1915).
                    if row.net == network, l.token == with?.token, flipHeld != nil {
                        pick { flipSides() }
                        return
                    }
                    pick {
                        if crossesInFor {
                            // Picked on another network: it arrives there, and
                            // what is sold stays where it is (prd §1566).
                            buyOn = row.net == network ? nil : row.net
                        } else if row.net != buyHome || !networkPicked {
                            switchNetwork(row.net)
                        }
                        buy = l
                        destinationPicked = true
                    }
                }
            }
            return MoveTokenPlace(id: "for|\(net.chainId)", title: net.name, group: String(localized: "Public"), choices: choices,
                                  mark: Self.networkMark(net), word: count, wordCounts: true, total: worth > 0 ? Self.money(worth, whole: true) : nil)
        }
    }

    /// **PRIVATE, IN SWAP'S OWN LIST (2026-12-08, no new verb):** ETH on
    /// Ethereum buys TAC, USD or BTC in Tacit's pool, landing in your Tacit
    /// account (`TacitSwap`); a pick raises its page over Swap's.
    /// The ETH your account holds on Ethereum, as From lists it: Tacit's
    /// swap and farm deposit take it from there.
    private var ethOnEthereum: Double {
        guard let h = heldBy[1]?.first(where: { $0.token.contract == nil && $0.token.symbol == "ETH" }) else { return 0 }
        return FeedScreen.wholeUnits(h.units, decimals: h.token.decimals)
    }

    private var tacitSwapPlace: [MoveTokenPlace] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard verb == .swap, TacitAccount.shared.connected, !DemoMode.isActive || TacitWalk.on, TacitWalk.account != nil,
              network == Op.ethereum, with == nil || with?.token.contract == nil else { return [] }
        let tokens = TacitSwap.tokens.filter { q.isEmpty || $0.lowercased().hasPrefix(q) || "tacit".hasPrefix(q) || String(localized: "Private").lowercased().hasPrefix(q) }
        guard !tokens.isEmpty else { return [] }
        let choices = tokens.map { t in
            MoveTokenChoice(id: "tacit-swap|\(t)", symbol: t, network: "Tacit", sub: String(localized: "Private"),
                            picked: tacitSwapTo == t, flies: false) {
                pick { tacitSwapTo = t }
            }
        }
        return [MoveTokenPlace(id: "tacit-swap", title: "Tacit", group: String(localized: "Private"), choices: choices,
                               mark: "brand-tacit", word: String(localized: "Private"))]
    }

    private var buyList: some View {
        let typed = !search.trimmingCharacters(in: .whitespaces).isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            // The network you are selling on opens; typing opens them all.
            MoveTokenGrid(places: buyPlaces, folds: true, allOpen: typed)
            if networkPicked, !YourAccountSwap.supported(network) {
                Text("Swaps are not on \(network.name)").dsText(.body20).foregroundStyle(DS.textSecondary).frame(minHeight: 44)
            }
        }
        // The lists of the networks it can arrive on, read once (prd §1566).
        .task(id: crossesInFor ? destinations.map(\.chainId) : []) {
            for n in (crossesInFor ? destinations : []) where listedBy[n.chainId] == nil { listedBy[n.chainId] = await Tokens.list(n) }
        }
    }

    /// On an app picked first (prd §2034 item 4), To lists only that app's
    /// handle and who you paid there.
    @ViewBuilder private var toList: some View {
        if peerApp != nil {
            VStack(alignment: .leading, spacing: 0) {
                peerRows(to.trimmingCharacters(in: .whitespaces).lowercased())
            }
        } else {
            toListAll
        }
    }

    private var toListAll: some View {
        let q = to.trimmingCharacters(in: .whitespaces).lowercased()
        // No contract and no key (prd §1773): machinery in the book is not
        // someone to send to. A name typed in full still resolves, and Move
        // warns on a contract before Face ID (§1513).
        let book = AddressBook.shared.all.filter { e in
            ENS.isHexAddress(e.address) && e.kind != .contract && e.kind != .key
                && (q.isEmpty || e.name.lowercased().contains(q) || e.address.lowercased().hasPrefix(q))
        }
        // People the book's own names did not find: a contact whose card,
        // handle or ENS name matches, or one whose wallet is not in the book.
        let found = people.filter { p in
            !book.contains { WalletWatch.sameAddress($0.address, p.address) }
                && (q.isEmpty ? AddressBook.shared.entry(for: p.address) == nil : p.terms.contains(q))
        }
        // The person the line above goes to leads, said so (§1442h).
        let above = keptSends.last.flatMap { p in WalletWatch.sameAddress(p.to, resolved?.address ?? "") ? nil : p }
        return DSBubbleStack {
            let recent = q.isEmpty ? recentTo.filter { a in
                !(above.map { WalletWatch.sameAddress($0.to, a) || $0.toName?.caseInsensitiveCompare(a) == .orderedSame } ?? false)
            } : []
            let privateNet = Self.poolsNetworkName
            let picked = with?.token.symbol.uppercased()
            let searched: (String) -> Bool = { name in q.isEmpty || name.lowercased().contains(q) }
            // **EACH PLACE ON ITS OWN RULE (prd §1976, the Move audit of
            // 2026-11-26):** Privacy Pools takes ETH, USDC and USDT; Aztec takes
            // USDC, ETH and WETH from Ethereum; Railgun every Ethereum token
            // (2026-11-27, ETH and USDC too); Tacit takes TAC. No place hangs off another's switch.
            let toRailgun = RailgunPocket.available && with.map { held in
                network == Op.ethereum && RailgunRouting.goesToRailgun(symbol: held.token.symbol, contract: held.token.contract,
                                                                       chainId: network.chainId)
            } ?? false
            // Both take ETH, USDC and USDT: both are offered, you pick (2026-11-27).
            // A picked token only on the pool's own network (2026-12-17):
            // USDC on Base offered Privacy Pools, whose page reads Ethereum.
            let poolsHere = PrivateMove.available
                // Its shown network, not its chain: the demo shows Ethereum
                // over a test network's pool.
                && (picked == nil || (network.name == privateNet
                    && (picked == "ETH" || picked == "USDC" || picked == "USDT")))
                && (searched("Privacy Pools") || privateNet.lowercased().contains(q))
            let railgunHere = RailgunPocket.available && (with == nil || toRailgun) && searched("Railgun")
            let aztecHere = (YourAccountKey.address != nil || DemoMode.isActive) && AztecProver.isAvailable
                && (picked == nil || (network == Op.ethereum && ["ETH", "USDC", "WETH"].contains(picked ?? "")))
                && searched("Aztec")
            // TAC on Ethereum, sent, with a co-signer to open Tacit (prd §1976).
            // ETH too, to its pool's deposit address (2026-12-18).
            let tacitETHHere = picked == "ETH" && network == Op.ethereum && tacitPoolAddress != nil
            let takesTacit = verb == .send && TacitAccount.shared.connected
                && (with == nil || (network == Op.ethereum && with?.token.contract?.lowercased() == TacitPocket.tacToken.lowercased())
                    || tacitETHHere)
                && searched("Tacit")
            // **ONE SCROLL, EVERY SECTION TITLED (prd §1916, user, 2026-11-19:
            // "don't know what 'people' means, are these 'recent'? also they
            // aren't all 'people'"), YOURS FIRST (prd §1923, user, 2026-11-20:
            // "your private balance and private account should be at top
            // instead of at bottom"):** Yours, Recent, then Contacts; no
            // group words to pick between.
            // **PAYMENT APPS (prd §2034).** At rest, one row of the apps'
            // icons, so you can see Send pays them; a tap starts from the app.
            // Typed, a $cashtag, an @name, a paypal.me link or a Zelle email
            // or number lists the apps that take it, each with its wait.
            if verb == .send, items.isEmpty, PeerSend.offered { peerRows(q) }
            // **RECENT FIRST, TITLED (prd §2035, user, 2026-12-01: "it looks
            // weird that the 'again' is above the payment apps … maybe
            // 'again' should be it's own section title or we call it
            // 'recent'"):** the app row, then Recent (the last send whole,
            // then the last person), then Private, then Contacts.
            // **RECENT (prd §1752):** the last people Send sent to from here,
            // above your book; typing searches the book, so they stand only
            // while the field is blank.
            // **TO FITS THE SCREEN (prd §2016, user, 2026-11-28: "i don't like
            // that the screen has to scroll … it should have most recent.
            // private accounts. and one or two contacts but not scroll").**
            // With the field blank: Again is the most recent; Recent is one
            // row and only where there is no Again; Contacts is two. Typing
            // finds everyone else.
            let atRest = q.isEmpty
            let againShows = atRest && items.isEmpty && verb == .send && again != nil
            let stripShown = verb == .send && peerApp == nil && atRest && items.isEmpty && PeerSend.offered
            // **YOURS FIRST, THEN THE PEOPLE (user, 2026-12-08: "for sends
            // most often a user is sending back and forth to themselves").**
            // Private and Public, then the wallets you follow, then Recent:
            // the last send whole and up to two more, so paying someone you
            // have paid needs no typing for more than the last one.
            let recentShown = atRest ? Array(recent.prefix(againShows ? 2 : 3)) : recent
            // **PASTE LEADS, UNDER THE FIELD (Move review, 2026-12-09):** last
            // in the list it read as one more address you follow.
            if atRest { pasteRow { to = $0; pastedTo = true } }
            // **A PRIVATE ADDRESS (prd §1877):** a Railgun address pasted in
            // To is someone's private balance: the send stays inside Railgun,
            // and nothing public names either side or the amount.
            if RailgunPocket.available, RailgunSwap.isPrivateAddress(q) {
                // A saved one is called by the name you gave it (prd §1965).
                // Every row names its place (prd §1965a, as §1964b).
                toRow(AddressBook.shared.name(for: q) ?? String(localized: "Their private balance"),
                      sub: "Railgun · " + AddressTail.short(q), image: "brand-railgun") {
                    goRailgun(.takeBack, contract: nil, recipient: q)
                }
            }
            // **AGAIN, PRIVATELY (prd §1983):** the last Tacit send, whole.
            if q.isEmpty, verb == .send, let a = TacitOut.again, TacitOut.isTacitAddress(a.to),
               (TacitAccount.shared.reading?.privateTAC ?? 0) >= a.tac {
                let who = AddressBook.shared.name(for: a.to) ?? AddressTail.short(a.to)
                toRow(String(localized: "Again: \(TacitAccountRows.amount(a.tac)) TAC to \(who)"),
                      sub: "Tacit · " + AddressTail.short(a.to), symbol: "arrow.clockwise", bareSymbol: true) {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) {
                        open = nil
                        tacitPayTo = a.to
                        tacitElse = nil
                        tacitAgainAmount = TacitShieldSheet.maxText(a.tac)
                        tacitOutOpen = true
                    }
                }
            }
            // A Tacit address typed: a private send of TAC on the Tacit chain
            // (prd §1982), while the last reading holds some.
            // A .wei name with a Tacit address on it is the same (prd §2031).
            if let address = typedTacit, (TacitAccount.shared.reading?.privateTAC ?? 0) > 0 || DemoMode.isActive {
                toRow(AddressBook.shared.name(for: address) ?? tacitName(address) ?? String(localized: "Their Tacit account"),
                      sub: "Tacit · " + AddressTail.short(address), image: "brand-tacit") {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { open = nil; tacitPayTo = address; tacitElse = nil; tacitOutOpen = true }
                }
            }
            // An Aztec address typed: a private send from Aztec (prd §1700f item 14).
            if AztecAddressText.isAztec(to), AztecProver.isAvailable {
                // As Railgun's and Tacit's: a name or "Their Aztec account", place · tail (prd §1985).
                let aztecTo = to.trimmingCharacters(in: .whitespaces)
                toRow(AddressBook.shared.name(for: aztecTo) ?? String(localized: "Their Aztec account"),
                      sub: "Aztec · " + AddressTail.short(aztecTo), image: "brand-aztec") {
                    goAztec(.send, recipient: to.trimmingCharacters(in: .whitespaces).lowercased())
                }
            }
            // **YOUR PRIVATE BALANCE AND YOUR PRIVATE ACCOUNT, TWO NOUNS (prd
            // §1779), EACH A ROW AT THE TOP (prd §1923).** Your private
            // balance is Ethereum's, its network under it (user, 2026-11-19:
            // "it should how else does user know"); your private account is
            // Aztec, in Aztec's ink with its rule under it. No protocol is
            // ever picked: on Ethereum the token decides (ETH and USDC to
            // Privacy Pools, any other token to Railgun). One tap, never typed.
            // Grouped as Home and Holdings group money (prd §1985).
            // The first head in the list stands on the list's top (prd §2019):
            // no row above it but Again, the last send whole.
            // **STARFISH, ITS OWN PLACE (user, 2026-12-17: "would any of this
            // show in the send menu"):** Tacit's second chain takes ETH from
            // your account, so Send lists it beside Tacit; it was reached only
            // from a Starfish row, which a first deposit never has.
            let starfishHere = verb == .send && TacitAccount.shared.connected
                && (TacitStarfish.shared.shows || !DemoMode.isActive)
                && (picked == nil || (network == Op.ethereum && picked == "ETH"))
                && searched("Starfish")
            let privateShown = poolsHere || railgunHere || aztecHere || takesTacit || starfishHere
            let totals = privateShown ? yourPlaceTotals : [:]
            if privateShown { listHeader(String(localized: "Private"), first: !atRest, quiet: true) }
            // **MAKE PRIVATE'S COMPARISON, HERE TOO (2026-12-17, owner: "the
            // more we make those cohesive the better").** With a token picked
            // and two places or more, the same choices change each row's line
            // in place, in the same words as Make private's cards.
            let comparing = picked != nil && [poolsHere, railgunHere, aztecHere, takesTacit, starfishHere].filter { $0 }.count >= 2
            if comparing {
                PrivatePlaceTopics(topic: sendTopicBinding)
                    .padding(.bottom, DS.Space.s2)
                    .transition(.opacity)
            }
            // **A–Z UNDER PRIVATE (prd §1985)**, as From lists them.
            if aztecHere {
                // Its chain alone, as every place (prd §1985): the token
                // picked already keeps to what it takes (`aztecHere`).
                toRow("Aztec", sub: privateLine(.aztec, base: nil, picked: picked, comparing: comparing),
                      trailing: placeFigure(totals["aztec"]), image: "brand-aztec") {
                    goAztec(.deposit)
                }
            }
            if poolsHere {
                toRow("Privacy Pools", sub: privateLine(.pools, base: privateNet, picked: picked, comparing: comparing),
                      trailing: placeFigure(totals["pools"]), image: "brand-privacy-pools") {
                    goPrivate(.deposit)
                }
            }
            if railgunHere {
                toRow("Railgun", sub: privateLine(.railgun, base: String(localized: "Ethereum"), picked: picked, comparing: comparing),
                      trailing: placeFigure(totals["railgun"]), image: "brand-railgun") {
                    goRailgun(.deposit, contract: with?.token.contract)
                }
            }
            // Starfish's money, apart: Tacit's row is Tacit's first chain alone,
            // so the two rows never count the same dollars (user, 2026-12-17).
            let starfishUSD = TacitStarfish.shared.held.compactMap { TacitStarfish.shared.usd($0) }.reduce(0, +)
            // Tacit, then its Starfish: one family, side by side.
            if takesTacit {
                toRow("Tacit", sub: privateLine(.tacit, base: nil, picked: picked, comparing: comparing),
                      trailing: placeFigure(totals["tacit"].map { max(0, $0 - starfishUSD) }), image: "brand-tacit") {
                    if tacitETHHere { sendToTacitPool(); return }
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { open = nil; tacitOpen = true }
                }
            }
            if starfishHere {
                toRow("Starfish", sub: privateLine(.starfish, base: "Tacit", picked: picked, comparing: comparing), trailing: placeFigure(starfishUSD), image: "brand-tacit") {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { open = nil; chrome.moveStarfish = picked ?? "ETH" }
                }
            }
            // **PUBLIC (user, 2026-12-07):** your own account, under its own
            // head as Receive and From group it, offered while a private place
            // holds money to take back and no public token is picked.
            let mayTakeBack = verb == .send && with == nil && items.isEmpty && (YourAccountKey.address != nil || DemoMode.isActive)
            let backTotal = mayTakeBack ? (privateShown ? totals : yourPlaceTotals).values.reduce(0, +) : 0
            let publicShown = mayTakeBack && backTotal >= 0.01
                && (searched(String(localized: "Public")) || searched(String(localized: "Your public account")))
            if publicShown {
                listHeader(String(localized: "Public"), first: !atRest && !privateShown, quiet: true)
                toRow(String(localized: "Your public account"), sub: AddressTail.short(account),
                      trailing: placeFigure(yourPublicTotal), face: account) {
                    takeBackToPublic()
                }
            }
            // **THE PAYMENT APPS AFTER YOUR OWN PLACES (Move review,
            // 2026-12-09):** six other companies' icons led a list whose
            // sends are mostly to yourself; they stand under Private and
            // Public, before the people.
            if stripShown {
                peerAppStrip.containerValue(\.bubbleLoose, true)
            }
            // **ANYONE, WITH A LINK (docs/specs/claim-links-spec.md):** your
            // private ETH into a link they claim on the web, no address and
            // no app; beside the payment apps, the other way to pay someone
            // without their address.
            if verb == .send, items.isEmpty, PrivateMove.available, picked == nil || picked == "ETH",
               atRest || searched(String(localized: "Anyone, with a link")) || searched("link") {
                toRow(String(localized: "Anyone, with a link"), sub: String(localized: "Make a link they can claim on the web"),
                      symbol: "link", bareSymbol: true) {
                    goPrivateLink()
                }
            }
            // **THE WALLETS YOU FOLLOW (2026-12-08):** most are your own
            // other wallets, so they stand before the people. At rest two;
            // typed, every one whose name or address matches.
            let followed = verb == .send && items.isEmpty
                ? WalletStore.shared.addresses.filter { w in
                    !WalletWatch.sameAddress(w.address, account)
                        && !recentShown.contains { WalletWatch.sameAddress($0, w.address) }
                        && (q.isEmpty || w.label.lowercased().contains(q) || w.address.lowercased().hasPrefix(q))
                }
                : []
            let followedShown = Array(followed.prefix(atRest ? 2 : 8))
            if !followedShown.isEmpty {
                listHeader(String(localized: "Following"), first: !atRest && !privateShown && !publicShown, quiet: true)
                ForEach(followedShown) { w in
                    let name = w.label.isEmpty ? (AddressBook.shared.name(for: w.address) ?? AddressTail.short(w.address)) : w.label
                    toRow(name, sub: name == AddressTail.short(w.address) ? nil : AddressTail.short(w.address), face: w.address) {
                        to = name
                        resolved = Recipient(address: EIP55.checksum(w.address), name: w.label.isEmpty ? nil : w.label, imitates: nil)
                        pick {}
                    }
                }
            }
            if againShows || !recentShown.isEmpty {
                listHeader(String(localized: "Recent"), first: !atRest && !privateShown && !publicShown && followedShown.isEmpty, quiet: true)
            }
            // Again, the last send whole, leads (prd §1904 item 5).
            if q.isEmpty, items.isEmpty, verb == .send, let a = again,
               Op.networks.contains(where: { $0.chainId == a.chainId }) {
                let net = Op.networks.first { $0.chainId == a.chainId }?.name ?? ""
                let who = a.to == a.address ? AddressTail.short(a.address) : a.to
                toRow(String(localized: "\(a.amount) \(a.symbol) to \(who)"),
                      sub: String(localized: "On \(net) · \(a.day)"), symbol: "arrow.clockwise", bareSymbol: true) {
                    takeAgain(a)
                }
            }
            if !recentShown.isEmpty {
                ForEach(recentShown, id: \.self) { entry in
                    if ZkMoneyWire.tag(entry) != nil {
                        // A tag is resolved as a typed one is: To looks it up.
                        // One you saved wears the name you gave it (prd §1767).
                        let saved = ContactBook.shared.name(for: Identity.key(.zkMoney, entry))
                        toRow(saved ?? entry, sub: saved == nil ? "zk.money" : entry, mark: entry) {
                            to = entry
                            pick {}
                        }
                    } else {
                        let name = AddressBook.shared.name(for: entry)
                        // A company in the book wears its logo; a person,
                        // their face (prd §1534).
                        let logo = name.map { AssetMark.hasAsset($0) } ?? false
                        toRow(name ?? YourAccount.short(entry), sub: name == nil ? nil : YourAccount.short(entry),
                              mark: logo ? name : nil, face: logo ? nil : entry) {
                            to = name ?? entry
                            resolved = Recipient(address: EIP55.checksum(entry), name: name, imitates: nil)
                            pick {}
                        }
                    }
                }
            }
            // Your book under its own word, so no row of the book reads as
            // someone you just paid, or as yours.
            // **THE TAGS YOU SAVED (prd §1767).** A zk.money tag in Contacts
            // is someone to pay, so it stands in the book beside the
            // addresses, found by its name, its tag or `@name`.
            let tags = ZkMoneyWire.savedTags(ContactBook.shared.all.map { ($0.id, $0.name) }, query: q)
                .filter { saved in !recent.contains { $0.caseInsensitiveCompare(saved.tag) == .orderedSame } }
            // **THE RAILGUN ADDRESSES YOU SAVED (prd §1965)**, by name: a
            // send to one stays inside Railgun, as a pasted one does.
            let railgunSaved = RailgunPocket.available && !RailgunSwap.isPrivateAddress(q)
                ? AddressBook.shared.railgunAccounts.filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.address.lowercased().hasPrefix(q) }
                : []
            // **THE TACIT ADDRESSES YOU SAVED (prd §1983)**, by name: a send
            // to one stays on the Tacit chain, as a pasted one does.
            let tacitSaved = !TacitOut.isTacitAddress(q) && ((TacitAccount.shared.reading?.privateTAC ?? 0) > 0 || DemoMode.isActive)
                ? AddressBook.shared.tacitAccounts.filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.address.lowercased().hasPrefix(q) }
                : []
            // At rest the book's rows share one small budget, in the order
            // they are drawn (prd §2016); a search keeps each list's own cap.
            // Fewer where the rows above already reach the foot
            // (`toRestTrim`, measured), so the last row, Paste, clears it.
            let cap = atRest ? max(0, Self.toRestContacts - toRestTrim) : Int.max
            if cap > 0, !(book.isEmpty && tags.isEmpty && found.isEmpty && railgunSaved.isEmpty && tacitSaved.isEmpty) {
                listHeader(String(localized: "Contacts"), first: !stripShown && !privateShown && !publicShown && followedShown.isEmpty && !againShows && recentShown.isEmpty, quiet: true)
            }
            let tacitShown = Array(tacitSaved.prefix(min(8, cap)))
            let afterTacit = cap - tacitShown.count
            let railgunShown = Array(railgunSaved.prefix(min(8, afterTacit)))
            let afterRailgun = afterTacit - railgunShown.count
            let tagsShown = Array(tags.prefix(min(8, afterRailgun)))
            let afterTags = afterRailgun - tagsShown.count
            let aboveShown = afterTags > 0 ? above : nil
            let afterAbove = afterTags - (aboveShown == nil || !q.isEmpty ? 0 : 1)
            let bookShown = Array(book.filter { e in
                (above.map { !(q.isEmpty && WalletWatch.sameAddress($0.to, e.address)) } ?? true)
                    && !recent.contains { WalletWatch.sameAddress($0, e.address) }
                    && !followedShown.contains { WalletWatch.sameAddress($0.address, e.address) }
            }.prefix(min(20, afterAbove)))
            let foundShown = Array(found.prefix(min(8, afterAbove - bookShown.count)))
            ForEach(tacitShown, id: \.address) { e in
                toRow(e.name, sub: "Tacit · " + AddressTail.short(e.address), image: "brand-tacit") {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { open = nil; tacitPayTo = e.address; tacitElse = nil; tacitOutOpen = true }
                }
            }
            ForEach(railgunShown, id: \.address) { e in
                toRow(e.name, sub: "Railgun · " + AddressTail.short(e.address), image: "brand-railgun") {
                    goRailgun(.takeBack, contract: nil, recipient: e.address)
                }
            }
            ForEach(tagsShown, id: \.tag) { saved in
                toRow(saved.name, sub: saved.name.lowercased() == saved.tag ? "zk.money" : saved.tag, mark: saved.tag) {
                    to = saved.tag
                    pick {}
                }
            }
            if let above = aboveShown, q.isEmpty {
                toRow(above.toName ?? YourAccount.short(above.to), sub: String(localized: "Same as above"),
                      face: above.to) {
                    to = above.toName ?? above.to
                    resolved = Recipient(address: above.to, name: above.toName, imitates: nil)
                    pick {}
                }
            }
            if let r = resolved, !book.contains(where: { WalletWatch.sameAddress($0.address, r.address) }) {
                // **A LOOKALIKE SAYS WHO IT IS NOT (prd §1933):** the same
                // ending as a name you know, its own face, "Not Ana" in amber.
                toRow(r.name ?? YourAccount.short(r.address),
                      sub: r.imitates.map { String(localized: "Not \($0)") } ?? (r.name == nil ? nil : YourAccount.short(r.address)),
                      face: r.address, subInk: r.imitates == nil ? nil : DS.attentionInk) {
                    pick {}
                }
            }
            ForEach(bookShown, id: \.address) { e in
                // A company in the book (Uniswap, Coinbase) wears its logo; a
                // person, their face (prd §1534). Its place and tail under the
                // name: one Ana can be on Ethereum, Aztec and Railgun (§1965a).
                let logo = AssetMark.hasAsset(e.name)
                toRow(e.name, sub: "Ethereum · " + AddressTail.short(e.address), mark: logo ? e.name : nil, face: logo ? nil : e.address) {
                    to = e.name
                    resolved = Recipient(address: EIP55.checksum(e.address), name: e.name, imitates: nil)
                    pick {}
                }
            }
            ForEach(foundShown) { p in
                // The line is the name the book has for the address, when it
                // is another word than the person's; else its tail.
                let bookName = AddressBook.shared.name(for: p.address)
                toRow(p.name, sub: bookName.flatMap { $0.caseInsensitiveCompare(p.name) == .orderedSame ? nil : $0 }
                          ?? YourAccount.short(p.address), face: p.address) {
                    to = p.name
                    resolved = Recipient(address: EIP55.checksum(p.address), name: p.name, imitates: nil)
                    pick {}
                }
            }
        }
        // Reset as the list goes, never as it comes: an appear lands after
        // the first measure and undid its trim (walked 2026-12-06).
        .onDisappear { toRestTrim = 0 }
    }


    /// Receive's one network list (prd §1486): the account's own networks,
    /// your own address on each.
    private var elsewhereList: some View {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(networksByWorth.filter { q.isEmpty || $0.name.lowercased().contains(q) }) { n in
                listRow(n.name, sub: n.isTest ? String(localized: "Test network · its tokens have no value") : String(localized: "your own address"),
                        image: Self.networkMark(n), picked: networkPicked && n == network) {
                    pick {
                        switchNetwork(n)
                        // A pick ends the arrival (prd §1488).
                        if fresh { fresh = false; arrived = true }
                    }
                }
            }
        }
    }


    private var networkList: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Spend pays from Base or Ethereum only (prd §1666).
            ForEach(networksByWorth.filter { n in
                verb != .buy || SpendTopUp.pays(contract: nil, dollar: n.dollar, chainId: n.chainId)
            }) { n in
                let total = (heldBy[n.chainId] ?? []).compactMap(\.usd).reduce(0, +)
                listRow(n.name, sub: n.isTest ? String(localized: "Test network · its tokens have no value") : nil,
                        trailing: total > 0 ? Self.money(total) : nil, image: Self.networkMark(n),
                        picked: networkPicked && n == network) {
                    pick { switchNetwork(n) }
                }
            }
            // Real networks only (prd §1719, retiring §1700f item 11's
            // "Ethereum · Private" and "Aztec · Private" rows): private money
            // is picked as its tokens, in the token list (`withList`).
        }
    }

    /// **"GET USDC ON" (prd §1555, the user's design).** Where what Swap
    /// buys arrives: this network ("Same network"), or another the account
    /// is on that Across carries it to. Only ETH and the dollar cross, so a
    /// token that cannot never opens this list.
    private var destinationList: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Before a token is picked the list is just the networks; For then
            // opens on the one picked (prd §1600).
            listHeader(buy.map { String(localized: "Get \($0.token.symbol) on") } ?? String(localized: "Get it on"), first: true)
            ForEach(destinations) { n in
                // The same token there, or none: For then opens on that
                // network's list (prd §1566).
                let there = buy.flatMap { b in n == buyHome ? b : equivalent(b.token, from: buyHome, to: n) }
                let sub: String? = n == network ? String(localized: "Same network")
                    : there.flatMap { t in buy.flatMap { t.token.symbol != $0.token.symbol ? String(localized: "As \(t.token.symbol)") : nil } }
                listRow(n.name, sub: sub, image: Self.networkMark(n), picked: buyHome == n) {
                    pick {
                        self.buy = there
                        buyOn = n == network ? nil : n
                        destinationPicked = true
                    }
                    if there == nil { open = .buy }
                }
            }
        }
        .task(id: destinations.map(\.chainId)) {
            for n in destinations where listedBy[n.chainId] == nil { listedBy[n.chainId] = await Tokens.list(n) }
        }
    }

    /// Each network's own mark, from the brand set the Wallet already draws.
    static func networkMark(_ n: Op.Network) -> String? { networkMark(chainId: n.chainId) }

    /// A network's name from its bundled mark (`networkMark`): the account's
    /// three by their own names, another by its L2BEAT mark's one word.
    static func networkName(mark: String) -> String? {
        if let n = YourAccountOp.networks.first(where: { networkMark($0) == mark }) { return n.name }
        guard mark.hasPrefix("brand-l2b-") else { return nil }
        let word = String(mark.dropFirst("brand-l2b-".count))
        guard !word.contains("-") else { return nil }
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    /// **EVERY NETWORK WEARS ITS MARK (prd §1534).** The bundled set by chain
    /// id — the L2BEAT marks the Wallet already ships, Base's for its test
    /// network — and nil where none is bundled, so the row falls back to
    /// Relay's own picture of the network, never a letter.
    static func networkMark(chainId: Int) -> String? {
        let l2b: [Int: String] = [
            10: "optimism", 100: "gnosis", 130: "unichain", 137: "polygon-pos", 169: "mantapacific",
            196: "xlayer", 288: "bobanetwork", 324: "zksync2", 360: "shape", 480: "worldchain",
            999: "hyperliquid", 1088: "metis", 1135: "lisk", 1337: "hyperliquid", 1868: "soneium",
            2020: "roninnetwork", 2741: "abstract", 2818: "morph", 4326: "megaeth", 4663: "robinhood",
            5000: "mantle", 8453: "base", 84532: "base", 33139: "apechain", 34443: "mode",
            42161: "arbitrum", 42220: "celo", 48900: "zircuit", 57073: "ink", 59144: "linea",
            60808: "bob", 98866: "plumenetwork", 534352: "scroll", 747474: "katana",
            3586256: "lighter", 5064014: "ethereal", 7777777: "zora", 9286185: "eclipse",
            548123634: "lighter-robinhood",
        ]
        if let name = l2b[chainId] { return "brand-l2b-" + name }
        switch chainId {
        case 1: return "brand-eth"
        case 792703809: return "brand-sol"
        case 8253038: return "brand-wbtc"
        default: return nil
        }
    }

    /// Where you hold the most first; the test network last.
    private var networksByWorth: [Op.Network] {
        func worth(_ n: Op.Network) -> Double { (heldBy[n.chainId] ?? []).compactMap(\.usd).reduce(0, +) }
        // One holding a token is listed whatever the reach read said: a read
        // that failed hid Ethereum and its USDC (user, 2026-12-15).
        let usable = reach.map { r in Op.networks.filter { r.contains($0) || !(heldBy[$0.chainId] ?? []).isEmpty } } ?? Op.networks
        return usable.enumerated()
            .sorted { ($0.element.isTest ? 1 : 0, -worth($0.element), $0.offset) < ($1.element.isTest ? 1 : 0, -worth($1.element), $1.offset) }
            .map(\.element)
    }

    /// One contact fewer at rest while the To list's settled rows run past
    /// `space` (prd §2016; `toRestTrim`).
    private func fitToList(_ space: CGFloat, inset: CGFloat) {
        guard open == .to, to.trimmingCharacters(in: .whitespaces).isEmpty,
              rowsHeight + inset > space, toRestTrim < Self.toRestContacts else { return }
        toRestTrim += 1
    }

    private func pasteRow(_ put: @escaping (String) -> Void) -> some View {
        MovePasteRow {
            guard let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else {
                say(String(localized: "Nothing to paste"))
                return
            }
            put(text)
        }
    }

    private func pick(_ change: () -> Void) {
        advances = true
        withAnimation(DS.Motion.standard) {
            change()
            open = nil
        }
        search = ""
        DSHaptic.snap()
        if focus == .search || focus == .to { focus = nil }
    }

    /// A token picked: dollars typed before it stay, and become its units;
    /// an amount in another token's units does not carry over.
    private func choose(_ h: Tokens.Held) {
        if with?.id != h.id {
            if let request = payingRequest, amount == request.amount, ZkMoneyWire.payTokens.contains(h.id) {
                // Paying a request (prd §1749): each token a deposit takes
                // is a dollar, so the amount asked stands in whichever is
                // picked. It was cleared: an unpriced DAI took the dollars
                // with it, and one deposit token's units never carried to
                // the next.
                inDollars = false
            } else if inDollars, h.price != nil {
                // The dollars stand.
            } else if inDollars {
                inDollars = false
                amount = ""
            } else {
                amount = ""
            }
        }
        with = h
        if buyOn == nil, buy?.token == h.token { buy = nil }
    }

    private func switchNetwork(_ n: Op.Network) {
        networkPicked = true
        guard n != network else { return }
        network = n
        with = nil
        buy = nil
        buyOn = nil
        destinationPicked = false
        sweepLeftOut = []
        if !inDollars { amount = "" }
        quote = nil
    }

    // MARK: - Kept lines

    /// What Add kept, folded on what lines share: several tokens to one
    /// person, or several for one token, read as one line.
    private var keptLines: [(id: String, words: String, ids: [UUID])] {
        var order: [String] = []
        var groups: [String: [Chain.Item]] = [:]
        for item in items {
            let key: String
            switch item {
            case .send(let p): key = "to|" + p.to.lowercased()
            case .swap(let s): key = "for|" + (s.buy.contract?.lowercased() ?? s.buy.symbol)
            }
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(item)
        }
        return order.map { key in
            let group = groups[key] ?? []
            let spent = group.map { item -> String in
                switch item {
                case .send(let p): return Self.figure(p.amount, decimals: p.token.decimals) + " " + p.token.symbol
                case .swap(let s): return Self.figure(s.amount, decimals: s.sell.decimals) + " " + s.sell.symbol
                }
            }.formatted(.list(type: .and))
            let words: String
            switch group.first {
            case .send(let p):
                words = String(localized: "\(spent) to \(p.toName ?? YourAccount.short(p.to))")
            case .swap(let s):
                let back = group.reduce("0") { sum, item in
                    if case .swap(let x) = item { return Op.sum(sum, x.quote.buyAmount) }
                    return sum
                }
                words = String(localized: "\(spent) for ≈ \(Self.figure(back, decimals: s.buy.decimals)) \(s.buy.symbol)")
            case nil:
                words = ""
            }
            return (key, words, group.map(\.id))
        }
    }

    private var kept: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(keptLines.filter(showsKept).enumerated()), id: \.element.id) { n, line in
                row("\(n + 1)", ink: DS.textTertiary) {
                    Text(verbatim: line.words)
                        .dsText(.heading20)
                        .foregroundStyle(DS.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: DS.Space.s2)
                    Button {
                        withAnimation(DS.Motion.standard) {
                            items.removeAll { line.ids.contains($0.id) }
                            slot = min(slot, items.count)
                        }
                        DSHaptic.selection()
                    } label: {
                        Image(systemName: "xmark")
                            .dsGlyph(.caption, weight: .semibold)
                            .foregroundStyle(DS.textSecondary)
                            .frame(width: DS.Hit.min, height: DS.Hit.min)
                    }
                    .buttonStyle(PressSpring())
                    .disabled(stage != nil)
                    .accessibilityLabel(Text("Remove from this transaction"))
                }
                .frame(minHeight: 36)
            }
        }
    }

    // MARK: - The foot

    // MARK: - When (prd §1673)

    /// The pair "when" is asked for: another network or token asks again.
    private var limitPair: String {
        "\(network.chainId)|\(with?.token.symbol ?? "")|\(buy?.token.contract ?? buy?.token.symbol ?? "")"
    }

    /// Swap ends "when": one network CoW settles on, a price to state, one
    /// swap alone (an order is never batched).
    private var whenOffered: Bool {
        guard verb == .swap, receipt == nil, items.isEmpty, let with, let buy, buyHome == network else { return false }
        return YourAccountOrder.offersWhen(sell: with.token, buy: buy.token, from: network, to: buyHome)
    }

    /// The word stands at rest, before the tokens and network are picked
    /// (prd §1673 item 2: "swap token on network for token on network
    /// when"), and leaves only once the sentence rules it out: two
    /// networks (item 6), a network CoW does not settle on, or a pair with
    /// no price to state.
    private var whenDrawn: Bool {
        guard verb == .swap, receipt == nil, items.isEmpty else { return false }
        if whenOffered { return true }
        guard buyHome == network, !networkPicked || YourAccountOrder.supported(network) else { return false }
        return with == nil || buy == nil
    }

    /// An unanswerable "when" opens the blank it waits on: the network,
    /// then the token bought, then the token sold.
    private var whenWaitsOn: Blank {
        if !networkPicked { return .network }
        return buy == nil ? .buy : .with
    }

    /// The answer, for this pair only; Now until a price is picked (prd
    /// §1683: the sentence at rest ends "now.", whole and signable).
    private var when: WhenPick? {
        guard whenOffered else { return nil }
        return whenFor == limitPair ? (whenPick ?? .now) : .now
    }

    /// A price was picked: the sentence is a CoW order.
    private var limiting: Bool { when == .price }

    /// "when ETH is …": the token the price is of.
    private var pricedToken: Op.Token? {
        guard let with, let buy else { return nil }
        return YourAccountOrder.priced(sell: with.token, buy: buy.token, on: network)
    }

    /// The price the order is placed at: typed in dollars, or a percent
    /// from today's turned into dollars now (CoW holds a price).
    private var limitPrice: YourAccountOrder.Decimal? {
        guard limiting, let typed = YourAccountOrder.Decimal.parse(priceText, signed: priceInPercent) else { return nil }
        if priceInPercent { return nowPrice.flatMap { YourAccountOrder.price(percent: typed, from: $0) } }
        return typed.isZero || typed.negative ? nil : typed
    }

    /// At least this much comes back at that price.
    private var limitBuyUnits: String? {
        guard let with, let buy, let units, let p = limitPrice else { return nil }
        return YourAccountOrder.buyUnits(sellUnits: units, sell: with.token, buy: buy.token, on: network,
                                         price: p, sellDollars: sellDollars)
    }

    private var limitDraft: YourAccountOrders.Draft? {
        guard limiting, let with, let buy, let units, units != "0", let b = limitBuyUnits,
              let p = limitPrice, let v = YourAccountOrder.value(p), let priced = pricedToken else { return nil }
        return .init(network: network, sell: with.token, buy: buy.token, sellUnits: units, buyUnits: b,
                     pricedSymbol: priced.symbol, priceWords: Self.priceWords(v, places: p.places), seconds: orderSeconds)
    }

    private var limitKey: String { "\(limitPair)|\(whenOffered)" }

    /// "$2,248", "$41.20", "$0.8512": a price as people say it.
    static func dollarWords(_ v: Double) -> String {
        if v >= 1000 { return v.formatted(.currency(code: "USD").precision(.fractionLength(0))) }
        if v >= 1 { return v.formatted(.currency(code: "USD").precision(.fractionLength(2))) }
        return v.formatted(.currency(code: "USD").precision(.significantDigits(1...4)))
    }

    /// A typed price as typed, grouped: "$2,400", "$2,400.5".
    static func priceWords(_ v: Double, places: Int) -> String {
        v.formatted(.currency(code: "USD").precision(.fractionLength(min(places, 8))))
    }

    /// The day a week from now, the order's expiry.
    private var untilWords: String { Self.untilDay(orderSeconds) }

    /// The day an order placed now stops waiting: "Nov 9".
    static func untilDay(_ seconds: UInt32) -> String {
        Date.now.addingTimeInterval(TimeInterval(seconds)).formatted(.dateTime.month(.abbreviated).day())
    }

    /// "now." or "when ETH is $2,400." — Swap's last word, inside the
    /// sentence, before its full stop (prd §1683).
    @ViewBuilder private var whenClause: some View {
        switch when {
        case nil:
            // Until the pair is known there is no price to ask for: the
            // word opens the blank it waits on (prd §83, no dead control).
            MoveClause { blank(String(localized: "now."), ink: MoveSentence.settledInk, whenWaitsOn, lit: .when, label: Text("Now, change")) }
        case .now:
            MoveClause { blank(String(localized: "now."), ink: MoveSentence.settledInk, .when, label: Text("Now, change")) }
        case .price:
            MoveClause(glue: String(localized: "when \(pricedToken?.symbol ?? "") is")) { priceWord }
        }
    }

    /// The price, a field while it is typed or empty, else a word that
    /// opens the two rows again (prd §1673a).
    @ViewBuilder private var priceWord: some View {
        if focus == .price || limitPrice == nil {
            priceField
        } else if let p = YourAccountOrder.Decimal.parse(priceText, signed: priceInPercent), let v = YourAccountOrder.value(p) {
            let words = priceInPercent
                ? (v < 0 ? "−" : "+") + String(priceText.drop { $0 == "-" || $0 == "+" || $0 == "−" }) + "%"
                : Self.priceWords(v, places: p.places)
            blank(words + ".", ink: MoveSentence.settledInk, .when, label: Text("When \(pricedToken?.symbol ?? "") is \(words), change"))
        }
    }

    private var priceField: some View {
        MoveRungReader { rung in
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if !priceInPercent { Text(verbatim: "$").dsText(rung).foregroundStyle(DS.moveInk) }
                TextField(text: $priceText, prompt: Text(verbatim: "0").foregroundStyle(DS.textTertiary)) { Text(verbatim: "0") }
                    // A percent may fall: the minus is on the punctuation keys.
                    .keyboardType(priceInPercent ? .numbersAndPunctuation : .decimalPad)
                    .focused($textFocus, equals: .price)
                    .dsText(rung)
                    .monospacedDigit()
                    .foregroundStyle(DS.moveInk)
                    .fixedSize()
                if priceInPercent { Text(verbatim: "%").dsText(rung).foregroundStyle(DS.moveInk) }
                Text(verbatim: ".").dsText(rung).foregroundStyle(DS.textPrimary)
            }
        }
        // The price being typed is still a word with a line (prd §1989): with
        // none, a limit without its price had no When line to type it on.
        .preference(key: MoveSentenceBlanksKey.self,
                    value: [MoveSentenceBlank(opens: .when, names: .when, text: priceFieldText, empty: limitPrice == nil)])
        .accessibilityLabel(Text(priceInPercent ? "Percent from today's price" : "Price in dollars"))
    }

    /// The presets a price is picked from, in percent from today's (prd §1683).
    static let whenPresets = [5, 10, 25]

    /// A preset picked, until the price is typed over.
    @State private var whenPreset: Int?

    /// Selling the priced token waits for it to rise, buying it for it to
    /// fall: the presets carry that sign.
    private var presetSign: Int { with?.token.symbol == pricedToken?.symbol ? 1 : -1 }

    /// A preset: the price it names, in the unit the price is typed in;
    /// the keys stay up, so it can be typed over (prd §1989).
    private func setPreset(_ signed: Int) {
        withAnimation(DS.Motion.standard) {
            whenPick = .price
            whenFor = limitPair
            whenPreset = signed
            if !priceInPercent, let nowPrice {
                priceText = Self.plainPrice(nowPrice * (1 + Double(signed) / 100))
            } else {
                priceInPercent = true
                priceText = String(signed)
            }
        }
    }

    /// % or $: the same price in the other unit, or only the unit while
    /// none is set.
    private func setPriceUnit(percent: Bool) {
        guard percent != priceInPercent else { return }
        if limitPrice != nil { tradePriceUnit() } else {
            withAnimation(DS.Motion.standard) { priceInPercent = percent }
            DSHaptic.selection()
        }
    }

    /// A price as typed into the field: "2473.6", "0.8512".
    static func plainPrice(_ v: Double) -> String {
        var t = v >= 1 ? String(format: "%.2f", v) : String(format: "%.6f", v)
        while t.contains("."), t.last == "0" || t.last == "." { t.removeLast() }
        return t
    }

    /// "+6.8% · Now $2,248 · At least 2,400 USDC · Until Nov 9": the pink
    /// figure trades dollars and percent (prd §1673 item 3), and Until is
    /// a word that opens how long it waits (item 5); the rest is grey.
    private var limitPrint: (pink: String, rest: String) {
        var rest: [String] = []
        var pink = ""
        if let price = limitPrice.flatMap(YourAccountOrder.value), let nowPrice {
            pink = priceInPercent ? Self.dollarWords(price) : (YourAccountOrder.percentWords(price, from: nowPrice) ?? "")
        }
        if let nowPrice { rest.append(String(localized: "Now \(Self.dollarWords(nowPrice))")) }
        if let buy, let b = limitBuyUnits {
            rest.append(String(localized: "At least \(Self.figure(b, decimals: buy.token.decimals)) \(buy.token.symbol)"))
        }
        return (pink, rest.joined(separator: " · "))
    }

    @ViewBuilder private func limitLine(_ with: Tokens.Held) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s6) {
            // Over what you have: the foot says it (prd §2068).
            // One line, two words in it that act: the pink figure and Until.
            Text(limitLineText)
                .dsText(.body20)
                .tint(DS.moveInk)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.openURL, OpenURLAction { url in
                    switch url.host() {
                    case "unit": tradePriceUnit()
                    case "until":
                        withAnimation(DS.Motion.standard) { open = .until }
                        DSHaptic.selection()
                    default: break
                    }
                    return .handled
                })
            // No amount rows here: the keys are the amount on every verb
            // (prd §1931). The §1776 rows drew a second amount picker under a
            // limit order's line, on Ready, pushing its facts under the foot
            // (walked 2026-11-21).
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var limitLineText: AttributedString {
        let print = limitPrint
        // The acting words carry their pink themselves: a colour set on the
        // whole line would grey them over the link tint.
        func grey(_ s: String) -> AttributedString {
            var a = AttributedString(s)
            a.foregroundColor = DS.textSecondary
            return a
        }
        func act(_ s: String, _ host: String) -> AttributedString {
            var a = AttributedString(s)
            a.link = URL(string: "casberi-move://" + host)
            a.foregroundColor = DS.moveInk
            return a
        }
        var line = AttributedString()
        if !print.pink.isEmpty { line += act(print.pink, "unit") + grey(" · ") }
        if !print.rest.isEmpty { line += grey(print.rest + " · ") }
        line += act(String(localized: "Until \(untilWords)"), "until")
        return line
    }

    /// A day, a week, a month: how long CoW may fill it (prd §1673 item 5).
    private var untilList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(YourAccountOrder.expiries, id: \.self) { seconds in
                listRow(YourAccountOrder.expiryWords(seconds), sub: String(localized: "Until \(Self.untilDay(seconds))"),
                        symbol: "calendar", picked: orderSeconds == seconds) {
                    pick { orderSeconds = seconds }
                }
            }
        }
    }

    /// The pink figure tapped: the price is typed in the other unit, the
    /// same price either way.
    private func tradePriceUnit() {
        guard let nowPrice, let v = limitPrice.flatMap(YourAccountOrder.value) else { return }
        withAnimation(DS.Motion.standard) {
            if priceInPercent {
                priceText = Self.plainPrice(v)
                priceInPercent = false
            } else {
                let pct = (v / nowPrice - 1) * 100
                priceText = String(format: "%.1f", pct)
                if priceText.hasSuffix(".0") { priceText.removeLast(2) }
                if priceText == "-0" { priceText = "0" }
                priceInPercent = true
            }
        }
        DSHaptic.selection()
    }

    /// Today's dollars for the priced token (and the sold one when neither
    /// is a dollar), off the pools as every price here is (prd §1542 item 7).
    private func readLimitPrices() async {
        nowPrice = nil
        sellDollars = nil
        guard whenOffered, let with, let buy, let priced = pricedToken else { return }
        #if DEBUG || TESTS
        if let draft = whenDraftPending {
            whenDraftPending = nil
            whenFor = limitPair
            // "<price>|until" lands on the Until rows (prd §1673 item 5).
            let parts = draft.split(separator: "|").map(String.init)
            let w = parts.first ?? ""
            if parts.count > 1, parts[1] == "until" { open = .until }
            switch w {
            case "open": open = .when
            case "now": whenPick = .now
            default:
                whenPick = .price
                priceInPercent = w.hasSuffix("%")
                priceText = String(w.drop { $0 == "+" }).replacingOccurrences(of: "%", with: "")
            }
            NSLog("moveWhenDraft: %@ for %@", draft, limitPair)
        }
        #endif
        let net = network
        nowPrice = await Chain.exchangePrice(net, priced)
        if !YourAccountOrder.isDollar(with.token, on: net), !YourAccountOrder.isDollar(buy.token, on: net) {
            sellDollars = await Chain.exchangePrice(net, with.token)
        }
        #if DEBUG
        NSLog("moveWhen| now %@ %@ | sell %@", priced.symbol, nowPrice.map { String($0) } ?? "-", sellDollars.map { String($0) } ?? "-")
        #endif
    }

    /// Place the order: CoW must name back the id this phone built, then one
    /// Face ID pre-signs it (prd §1673 items 5, 7).
    private func placeOrder() {
        if YourAccountDemo.isDemo(account) { say(YourAccountDemo.actsLater); return }
        guard let draft = limitDraft else {
            say(limitPrice == nil ? String(localized: "Type a price first") : String(localized: "Pick an amount first"))
            if limitPrice == nil { withAnimation(DS.Motion.standard) { open = .when } }
            return
        }
        focus = nil
        let net = network
        let sold = Op.spoken(draft.sellUnits, decimals: draft.sell.decimals)
        // A rate order says its rate, never a dollar trigger (prd §1988).
        let reason = draft.rateWords.map { String(localized: "Swap \(sold) \(draft.sell.symbol) for \(draft.buy.symbol) at \($0)") }
            ?? String(localized: "Swap \(sold) \(draft.sell.symbol) for \(draft.buy.symbol) when \(draft.pricedSymbol) is \(draft.priceWords)")
        stage = .preparing
        Task {
            do {
                let (sent, placed) = try await Chain.placeOrder(draft, reason: reason) { s in
                    await MainActor.run { advance(to: s) }
                }
                stage = nil
                chrome.refreshRooms()
                let made = Self.orderReceipt(placed, sent: sent, on: net)
                withAnimation(DS.Motion.standard) {
                    amount = ""
                    quote = nil
                    whenPick = nil
                    priceText = ""
                    priceInPercent = false
                    orderSeconds = YourAccountOrder.defaultSeconds
                    receipt = made
                    if case .landed = sent.outcome { orderShown = placed }
                }
                if case .landed = sent.outcome {
                    DSHaptic.success()
                    chrome.rain(sources: ["Wallet"])
                }
            } catch let failure as Chain.Failure {
                stage = nil
                #if DEBUG
                NSLog("moveOrder: failed %@", failure.message)
                #endif
                say(MoveFailure.words(failure.message, moved: .nothing, next: failure.next), failure: true, seconds: 6, from: failure.from)
            } catch {
                stage = nil
                say(String(localized: "Not sent"), failure: true)
            }
        }
    }

    /// "Waiting to swap 1 ETH on Base for USDC on Base when ETH is $2,400."
    static func orderReceipt(_ p: YourAccountOrders.Placed, sent: Chain.Sent, on net: Op.Network) -> Receipt {
        typealias Line = Receipt.Line
        if case .pending = sent.outcome {
            return Receipt(past: String(localized: "Sent,"),
                           lines: [Line(glue: nil, text: String(localized: "not yet seen")), Line(glue: String(localized: "on"), text: net.name + ".")],
                           detail: String(localized: "Check before placing it again"))
        }
        let tx: String? = { if case .landed(let t, _) = sent.outcome { return t } else { return nil } }()
        let link = tx.flatMap { explorer($0, on: net) }
        let linkName: String? = net.chainId == 1 ? "Etherscan" : "Basescan"
        let until = p.expires.formatted(.dateTime.month(.abbreviated).day())
        return Receipt(past: String(localized: "Waiting to swap"),
                       lines: [Line(glue: nil, text: figure(p.sellUnits, decimals: p.sellDecimals) + " " + p.sellSymbol),
                               Line(glue: String(localized: "on"), text: net.name),
                               Line(glue: String(localized: "for"), text: p.buySymbol),
                               Line(glue: String(localized: "on"), text: net.name),
                               p.rateWords.map { Line(glue: String(localized: "at"), text: $0 + ".") }
                                   ?? Line(glue: String(localized: "when \(p.pricedSymbol) is"), text: p.priceWords + ".")],
                       detail: String(localized: "Order placed · Until \(until) · CoW Swap"),
                       link: link, linkName: link == nil ? nil : linkName)
    }

    /// "Swapped 1 ETH on Base for 2,401.2 USDC on Base." once CoW filled it.
    static func filledReceipt(_ p: YourAccountOrders.Placed, on net: Op.Network) -> Receipt {
        typealias Line = Receipt.Line
        let paid = p.paidUnits ?? p.buyUnits
        var detail = [String(localized: "Filled by CoW Swap")]
        let more = Op.difference(paid, p.buyUnits)
        if more != "0", Op.atMost(p.buyUnits, paid) {
            detail.append(String(localized: "\(figure(more, decimals: p.buyDecimals)) \(p.buySymbol) more than asked"))
        }
        return Receipt(past: String(localized: "Swapped"),
                       lines: [Line(glue: nil, text: figure(p.sellUnits, decimals: p.sellDecimals) + " " + p.sellSymbol),
                               Line(glue: String(localized: "on"), text: net.name),
                               Line(glue: String(localized: "for"), text: figure(paid, decimals: p.buyDecimals) + " " + p.buySymbol),
                               Line(glue: String(localized: "on"), text: net.name + ".")],
                       detail: detail.joined(separator: " · "))
    }

    /// While its receipt is up, the order is asked after every ten seconds.
    private func followOrder() async {
        guard let shown = orderShown, let net = shown.network else { return }
        while !Task.isCancelled, orderShown?.uid == shown.uid {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, orderShown?.uid == shown.uid else { return }
            await Chain.refreshOrders()
            guard let now = YourAccountOrders.all.first(where: { $0.uid == shown.uid }), now.state != .open else { continue }
            withAnimation(DS.Motion.standard) {
                switch now.state {
                case .filled: receipt = Self.filledReceipt(now, on: net)
                case .expired: receipt?.detail = String(localized: "Expired · nothing was swapped")
                case .cancelled: receipt?.detail = String(localized: "Cancelled · nothing was swapped")
                case .open: break
                }
                orderShown = nil
            }
            if now.state == .filled {
                DSHaptic.success()
                chrome.rain(sources: ["Wallet"])
                chrome.refreshRooms()
            }
            return
        }
    }

    /// Cancel: `invalidateOrder`, one Face ID (prd §1673 item 7).
    private func cancelOrder(_ p: YourAccountOrders.Placed) {
        guard stage == nil else { return }
        if YourAccountDemo.isDemo(account) { say(YourAccountDemo.actsLater); return }
        stage = .preparing
        Task {
            do {
                let sent = try await Chain.cancelOrder(p, reason: String(localized: "Cancel your order: \(YourAccountOrders.title(p))")) { s in
                    await MainActor.run { advance(to: s) }
                }
                stage = nil
                withAnimation(DS.Motion.standard) {
                    if case .landed = sent.outcome {
                        receipt?.detail = String(localized: "Cancelled · nothing was swapped")
                        orderShown = nil
                    } else {
                        receipt?.detail = String(localized: "Cancel sent, not yet seen · check before cancelling again")
                    }
                }
                chrome.refreshRooms()
            } catch let failure as Chain.Failure {
                stage = nil
                say(MoveFailure.words(failure.message, moved: .nothing, next: failure.next), failure: true, seconds: 6, from: failure.from)
            } catch {
                stage = nil
                say(String(localized: "Not cancelled"), failure: true)
            }
        }
    }

    // MARK: - The deck (prd §1897–§1901)

    /// The page's side inset: the tray brings its own.
    static func sideInset(_ inTray: Bool) -> CGFloat {
        inTray ? DSRoomChassis.leadInset - DS.Space.s4 : DSRoomChassis.leadInset
    }

    /// The step whose list stands in the deck: every list but the verbs'.
    private var deckOpen: Blank? { open == .verb ? nil : open }

    /// **THE DECK (prd §1897 item 1, on Home's panel since §1900).** Its steps
    /// as words, what the step on asks, and the foot, at one height whichever
    /// step is on, so nothing above it moves.
    private var deck: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The verb's name, then its receipt (prd §1931).
            // Done, the past tense alone: "Sent", how it went is the Status line (prd §1932).
            if kindsShown {
                // One title, its two kinds under it, A–Z (design pass D22).
                MoveDeckKinds(title: pageTitle(verb), kinds: verbKinds.sorted { kindWord($0).localizedStandardCompare(kindWord($1)) == .orderedAscending }.map { v in
                    MoveKindTitle.Kind(id: kindWord(v), word: kindWord(v), on: v == verb) { pickVerb(v) }
                }, disabled: stage != nil)
            } else if receipt == nil {
                // Done, the paper says how it ended (its stamp, or its head).
                Text(verbatim: pageTitle(verb))
                    .dsText(.heading34)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .moveGrowTitle()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 0) {
            receiptLines
                // **THE PAPER STANDS A ROW'S GAP UNDER THE ROWS (owner,
                // 2026-12-22: "practically touching the item above").** It
                // started 4pt under When; now the gap the rows keep.
                .padding(.bottom, paperOn && !limitReady ? DS.Space.s3 : 0)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.paperSpace)).maxY } action: { pickersEnd = $0 }
                .padding(.top, MoveReceipt.gap)
                // **THE SLIP SITS ON THE FOOT (round 4, 2026-12-08).** Ready,
                // the paper stands on the hold, its torn edge just over it,
                // so what you agree to and the act are one glance.
                .padding(.top, paperLiftShown)
                .onPreferenceChange(MoveChipLinesKey.self) { chipLinesShown = $0 }
                // Over the deck: When's fact row tucks into the deck's top
                // air (`whenFact`), and the deck drawn over it took its tap.
                .zIndex(1)
            // What the open line asks, down to the foot; a list runs under
            // the foot and fades there (§1904 item 9).
            ZStack(alignment: .bottom) {
                GeometryReader { geo in
                    deckBody(room: geo.size.height)
                        // **A SIDE'S LIST STANDS IN ITS PILL'S EDGES (user,
                        // 2026-12-05: "would be great if these were aligned"):**
                        // its marks start under From's word, its figures end
                        // under the pills' marks.
                        .padding(.horizontal, padListing || sweepListing ? MovePad.inset : 0)
                        .environment(\.moveWordsColumn, paperOn ? 0 : MoveReceipt.column(chipsAbove: chipLinesShown))
                        .environment(\.moveMarkCentred, !chipLinesShown)
                        .safeAreaPadding(.bottom, MoveDeck.footHeight)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                }
                .padding(.top, MoveReceipt.gap)
                .deckUnderFoot()
                MoveDeckFoot(backDisabled: stage != nil, back: { withAnimation(DS.Motion.standard) { deckBack() } },
                             lead: receipt.map { AnyView(shareWord($0)) }
                                // A warned act stands alone: beside Add another its word
                                // shrank to two thirds of Hold to send (2026-12-08);
                                // an amount over what you have can't be added
                                // either, and its amber word was cut off.
                                ?? (canAddAnother && deckReady && !warned && !over ? AnyView(addAnotherWord) : nil)) {
                    footWord
                }
            }
            .frame(maxHeight: .infinity)            }
            .environment(\.movePaper, paperOn)
            // **READY IS THE PAPER (user, 2026-12-06, of the canvas's "Ready
            // as the slip"):** the same paper the slip and the receipt are,
            // come up from the foot once the move is answered; the hold is
            // at its foot, and what prints after is this sheet.
            // **THE PAPER ENDS (user, 2026-12-06, of the canvas "Ready page
            // as a receipt": "i like A"):** as tall as its lines, then torn,
            // as the slip in the toast is; run to the floor it read as a slab.
            .background(alignment: .top) {
                // Sweep's pickers are controls: they stand over the paper,
                // never on it (2026-12-07).
                // The rows stand over the paper, never on it, as Sweep's
                // pickers always did: it starts where they end.
                // A ready limit order still draws its sides on the paper, so its
                // paper starts at the top as before.
                if paperOn { MoveReadyPaper(end: paperEnd, top: limitReady ? MoveReceipt.gap : pickersEnd + MoveReceipt.gap - DS.Space.s2) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { paperRoom = $0; relift() }
            .coordinateSpace(.named(Self.paperSpace))
            .animation(DS.Motion.standard, value: paperOn)
            .frame(maxHeight: .infinity)
        }
        // Done folds the page down into Activity (prd §1935).
        .scaleEffect(folding ? 0.3 : 1, anchor: .bottom)
        .opacity(folding ? 0 : 1)
        .padding(.horizontal, Self.sideInset(inTray))
        .padding(.top, inTray ? DS.Space.s2 : DS.Space.s6)
        .modifier(MoveFootClearance(inTray: inTray, intoBody: true))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(alignment: .top) {
            Group { if inTray { DS.surfaceSheet } else { DSPageBackground() } }
                .padding(.horizontal, inTray ? -DS.Space.s4 : 0)
                .ignoresSafeArea(edges: .bottom)
        }
        .animation(DS.Motion.standard, value: deckOpen)
        .animation(DS.Motion.standard, value: keying)
        .environment(\.moveFlight, flight)
        .onChange(of: over) { was, now in
            if now, !was, focus == .amount {
                overShakes += 1
                DSHaptic.failure()
            }
        }
        // The lines as signed are the ones the receipt keeps (prd §1932).
        .onChange(of: stage != nil) { _, going in
            if going, receipt == nil {
                doneLines = choiceRowListAt(stageOK: true)
                doneAt = nil
            }
        }
        .onChange(of: receipt?.id) { _, id in
            receiptPrinted = false
            if id == nil {
                doneLines = []
                doneAt = nil
            } else if doneAt == nil {
                doneAt = .now
            }
        }
        // **THE DECK OPENS ON THE FIRST STEP STILL TO ANSWER (prd §1782):**
        // never an empty panel under a sentence that asks.
        .task(id: verb) {
            try? await Task.sleep(for: .milliseconds(450))
            if open == nil, focus == nil, missingRow != nil { advance() }
        }
    }

    // MARK: - The receipt (prd §1931)

    /// The lines whose chip turns into the search when open; their lists
    /// lead with no bar of their own.
    static func searchesInChip(_ which: Blank) -> Bool {
        which == .buy || which == .to || which == .merchant
    }

    /// A key of the big keypad: four rows in a little under two fifths of
    /// the screen, the same on every verb (prd §1931).
    static var bigKeyHeight: CGFloat {
        min(84, max(56, (UIScreen.main.bounds.height * 0.38 / 4).rounded(.down)))
    }

    /// **THE RECEIPT'S LINES (prd §1931, user, of the mock: "this is the
    /// closest we have gotten").** The verb's two kinds on a Type line, then
    /// one line per row the move asks (read off its words, as the rows were),
    /// then, once it is held, the Status line.
    @ViewBuilder private var receiptLines: some View {
        if receipt != nil {
            // Done, the lines are the paper's (`donePaper`).
            EmptyView()
        } else if limitReady {
            limitSides.transition(.opacity)
        } else if padShown {
            // **ONE SHAPE FOR FROM AND TO (user, 2026-12-09, of Fable's
            // review: "yes"):** Ready keeps the rows you answered, bare under
            // the title; the paper under them holds the receipt's lines
            // alone. Large sides on the paper were a third way to draw them.
            padHead.transition(.opacity)
        } else if verb == .sweep {
            sweepWell
        } else {
            chipLines
        }
    }

    /// **A LIMIT ORDER, ANSWERED, IS THE PAPER TOO (user, 2026-12-08, of the
    /// polish canvas's "One page, four layouts": "please fix"; amending
    /// §2076's "a limit order keeps its lines").** Its amount, what it buys,
    /// its price and how long it waits are all known: what leaves and what
    /// comes back stand large, as a market swap's do, and the price, today's
    /// price, Until and CoW are the paper's lines. While something is still
    /// being chosen the lines stay, and so does a batch.
    private var limitReady: Bool {
        limiting && limitDraft != nil && receipt == nil && (stage != nil || (deckOpen == nil && focus != .amount))
    }

    @ViewBuilder private var limitSides: some View {
        if let with, let buy, let draft = limitDraft {
            let rows = choiceRowListAt(stageOK: true)
            let worth = with.price.map { Self.money(Op.dollars(draft.sellUnits, decimals: with.token.decimals, price: $0)) }
            VStack(alignment: .leading, spacing: 0) {
                MovePadSides(
                    from: .init(text: Self.figure(draft.sellUnits, decimals: with.token.decimals) + " " + with.token.symbol,
                                line: [String(localized: "From \(network.name)"), worth].compactMap { $0 }.joined(separator: " · "),
                                mark: rowMark(.with), hint: Text("Changes the amount")) {
                        if let r = rows.first(where: { $0.opens == .amount }) { lineTap(r) }
                    },
                    to: .init(text: Self.figure(draft.buyUnits, decimals: buy.token.decimals) + " " + buy.token.symbol,
                              line: String(localized: "To \(network.name) · at least"),
                              mark: rowMark(.buy), hint: Text("Changes what you get")) {
                        if let r = rows.first(where: { $0.opens == .buy }) { lineTap(r) }
                    },
                    disabled: stage != nil)
                    .padding(.bottom, DS.Space.s3)
                // In the paper's edges, as Sweep's lines are (2026-12-22: they
                // ran to the paper's cut sides).
                Group {
                    if let price = limitPrice.flatMap(YourAccountOrder.value) {
                        Button {
                            withAnimation(DS.Motion.standard) { open = .when }
                            DSHaptic.selection()
                        } label: {
                            MoveReceiptRow(title: String(localized: "\(draft.pricedSymbol) at \(Self.dollarWords(price))"),
                                           sub: Self.rowName(.when, verb: verb), door: true) { EmptyView() }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPress())
                        .disabled(stage != nil)
                        .accessibilityHint(Text("Changes when"))
                    }
                    if let nowPrice {
                        MoveReceiptRow(title: Self.dollarWords(nowPrice),
                                       sub: String(localized: "\(draft.pricedSymbol) now")) { EmptyView() }
                    }
                    Button {
                        withAnimation(DS.Motion.standard) { open = .until }
                        DSHaptic.selection()
                    } label: {
                        MoveReceiptRow(title: untilWords, sub: String(localized: "Until"), door: true) { EmptyView() }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .disabled(stage != nil)
                    .accessibilityHint(Text("Changes how long it waits"))
                    MoveReceiptRow(title: "CoW Swap · " + YourAccountOrder.feeWords,
                                   sub: String(localized: "Through")) { EmptyView() }
                    if let word = stageWord, !stepRowsShown { MoveStatusLine(word: word) }
                }
                .padding(.horizontal, MovePad.inset + MovePad.plateOutset)
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.paperSpace)).maxY } action: { paperEnd = $0 + DS.Space.s3 }
        }
    }

    /// **SWEEP'S CHOICES ARE SWAP'S WELL (2026-12-07, user: "sweep doesn't
    /// look like swap look at the choose pill"):** Network and Under stand
    /// as Swap's From and To do, the mark leading, the word over its answer,
    /// never a word beside a pill.
    private var sweepWell: some View {
        let rows = choiceRowListAt(stageOK: true)
        return VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            MovePadWell(joined: false) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    let on = r.opens != nil && r.opens == deckOpen
                    let last = i == rows.count - 1
                    let seat: MovePadSeat = rows.count == 1 ? .alone : i == 0 ? .top : last ? .bottom : .middle
                    MovePadSide(word: r.opens.map(deckWord) ?? r.name, text: padText(r), mark: r.mark,
                                glyph: r.opens == .under ? "dollarsign" : nil,
                                tone: chipTone(r, on: on), disabled: stage != nil, seat: seat) { lineTap(r) }
                        .environment(\.moveHoldSlot, (i, holdLines))
                }
            }
            if let word = stageWord, !stepRowsShown {
                MoveStatusLine(word: word)
            }
        }
        .animation(DS.Motion.standard, value: deckOpen)
    }

    // MARK: - The pad (prd §2076)

    /// **SEND, SWAP AND BUY ARE A PAD (prd §2076).** A batch keeps its
    /// lines; a limit order keeps the pad too since 2026-12-22 (owner: "yes",
    /// of grey words beside pills on that one screen; answered, it is the
    /// paper: `limitReady`); Send's From (your public account or a private
    /// place) is a line under the pills, as Swap's When is.
    private var padShown: Bool {
        [.send, .swap, .buy, .deposit].contains(verb) && receipt == nil && items.isEmpty
    }

    /// Sweep's Network or Under list is open under its well, which is the
    /// pad's (user, 2026-12-09: "not aligned"): it stands in the same edges.
    private var sweepListing: Bool {
        verb == .sweep && receipt == nil && deckOpen.map { [.network, .under].contains($0) } == true
    }

    /// A side's list is open under the pad's pills.
    private var padListing: Bool {
        padShown && deckOpen.map { [.with, .buy, .to, .group, .merchant, .depositCoin].contains($0) } == true
    }

    /// Send, Swap and a gift card say their two sides large once answered;
    /// Buy's tokens keep their pill over their facts.
    /// Ready, and while it is sent: the page under the title is the paper.
    /// Where the Ready paper's last line ends, in `paperSpace`.
    @State private var paperEnd: CGFloat = 0
    /// The page's height under the title, in `paperSpace` (round 4).
    @State private var paperRoom: CGFloat = 0

    /// How far the Ready paper is lowered to stand on the foot (round 4):
    /// the room left under its last line, less the foot and a step of air.
    /// None while the keyboard or a stage is up, once done, or for Sweep,
    /// whose pickers stand over the paper.
    private var paperLiftShown: CGFloat {
        // The slip no longer stands on the foot: with the rows over it,
        // lowering it opened a void under them (Fable's review, gift cards).
        return 0
    }
    /// The lift, worked out from where the paper ends with the lift it was
    /// measured under taken off, so lowering it never moves its own measure.
    @State private var paperLift: CGFloat = 0

    private func notePaperEnd(_ end: CGFloat) {
        paperEnd = end
        relift()
    }

    private func relift() {
        guard paperEnd > 0, paperRoom > 0 else { return }
        let unlowered = paperEnd - paperLiftShown
        let lift = max(0, (paperRoom - MoveDeck.footHeight - DS.Space.s3 - unlowered).rounded())
        if abs(lift - paperLift) > 1 { paperLift = lift }
    }
    /// Where Sweep's pickers end, in `paperSpace`: its paper starts under them.
    @State private var pickersEnd: CGFloat = 0
    private static let paperSpace = "movePaper"

    /// Sweep's Ready is the paper too (user, 2026-12-07: "Yes, paper").
    private var paperOn: Bool {
        if limitReady { return true }
        guard receipt == nil, deckReady || stage != nil else { return false }
        if verb == .sweep { return !sweepItems.isEmpty }
        return sidesShown && with != nil && units != nil
    }

    private var sidesShown: Bool { padShown && (verb == .send || verb == .swap || (verb == .buy && buyProduct != nil)) }

    /// The side the move goes to: who gets it, what a swap buys, the
    /// merchant a gift card is for.
    private var toSideKind: Blank { verb == .send ? .to : verb == .buy ? .merchant : .buy }

    /// The sides, in their order: From then To on Send and Swap,
    /// Buy's token, a gift card's Merchant and what pays.
    private func padSideRows(_ rows: [LedgerRow]) -> [LedgerRow] {
        let order: [Blank] = switch verb {
        case .send: [.with, .to]
        case .swap: [.with, .buy]
        case .buy: [.merchant, .with]
        default: [.depositCoin]
        }
        return order.compactMap { b in rows.first { $0.opens == b } }
    }

    /// A pill says the token alone: its mark's badge says the network.
    private func padText(_ r: LedgerRow) -> String {
        if r.value == Self.unpicked { return String(localized: "Choose") }
        guard r.opens == .with || r.opens == .buy || r.opens == .depositCoin else { return r.value }
        return r.value.components(separatedBy: " · ").first ?? r.value
    }

    /// While the move is being made: the two sides, then any other choice
    /// (Swap's When) as a line; the amount stands over the keys.
    private var padHead: some View {
        let rows = choiceRowListAt(stageOK: true)
        let sides = padSideRows(rows)
        let others = rows.filter { r in !sides.contains { $0.id == r.id } && r.opens != .amount }
        // **CATEGORY LEADS A GIFT CARD (user, 2026-12-05: "don't you think
        // someone would pick category first?"):** it narrows the merchants,
        // so it stands over the pills, asked first, as the steps ask it.
        let leads = verb == .buy ? others.filter { $0.opens == .group } : []
        let rest = others.filter { r in !leads.contains { $0.id == r.id } }
        return VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            ForEach(leads) { r in padLine(r) }
            // **A LIST OPENS UNDER ITS ROW (Move review item 9, 2026-12-09):**
            // Category's list started under four other rows; while a leading
            // row is open, the rows under it fold away until it shuts.
            let leadOpen = deckOpen.map { o in leads.contains { $0.opens == o } } ?? false
            // While a side's list is open, the list comes straight under its
            // pill: the amount and the other lines step aside until it shuts.
            let listing = leadOpen || (deckOpen.map { o in sides.contains { $0.opens == o } } ?? false)
            if !leadOpen {
            let amountShown = !listing && rows.contains(where: { $0.opens == .amount })
            // **ONE WELL (user, 2026-12-05: "build B for all of move"):** the
            // sides stack, and the open one is the search itself. **The
            // amount closes it (user, 2026-12-06):** how much leaves From is
            // the well's last row, a seam under To.
            VStack(alignment: .leading, spacing: MovePad.seam) {
                // The arrow says money goes from the first side to the
                // second. A gift card's sides are the merchant, then what
                // you pay with: the arrow pointed the wrong way (2026-12-08
                // walk), so Buy's well has none.
                MovePadWell(joined: sides.count == 2 && verb != .buy) {
                    ForEach(Array(sides.enumerated()), id: \.element.id) { i, r in
                        let on = r.opens != nil && r.opens == deckOpen
                        let last = i == sides.count - 1
                        let seat: MovePadSeat = i == 0 && !(last && amountShown)
                            ? (last ? .alone : .top)
                            : last ? (amountShown ? (i == 0 ? .top : .middle) : .bottom) : .middle
                        let word = r.opens.map(deckWord) ?? r.name
                        if on, let o = r.opens, Self.searchesInChip(o) {
                            MovePadFieldRow(word: word, seat: seat, mark: r.mark, close: { lineTap(r) }) { chipField(for: o, rung: .heading24) }
                        } else {
                            // A picked category keeps the glyph its list
                            // drew (the 2026-12-08 walk: an empty disc).
                            MovePadSide(word: word, text: padText(r), mark: r.mark, face: chipFace(r, side: true),
                                        glyph: r.opens == .group ? buyGroup?.glyph : nil,
                                        tone: chipTone(r, on: on), disabled: stage != nil, seat: seat,
                                        fact: padFact(r)) { lineTap(r) }
                                .moveFlight(flightKey(r), in: flight)
                        }
                    }
                }
                if amountShown {
                    padAmount(seat: sides.isEmpty ? .alone : .bottom)
                        // **IT LEAVES BEFORE THE LIST ARRIVES (Fable's review,
                        // 2026-12-09):** fading at the list's pace, Amount drew
                        // through Send's opening list ("Pri($)ate").
                        .transition(.asymmetric(insertion: .opacity.animation(DS.Motion.standard.delay(0.1)),
                                                removal: .opacity.animation(DS.Motion.swap.speed(2))))
                }
            }
            .transition(.opacity)
            }
            // Any other choice (Send's From, Swap's When) is a line under
            // the well: it is the move's, not the money's.
            ForEach(listing ? [] : rest) { r in
                padLine(r)
                if let note = fieldNote(for: r) {
                    // When's word is in its well: its note starts under the figure.
                    MoveFieldNote(text: note.text, ink: note.ink,
                                  inset: r.opens == .when ? MoveReceipt.wordsColumn : MovePad.inset)
                }
            }
            // **NAME IT BEFORE IT GOES (2026-12-11, owner: "how would i save
            // this address?"), as Railgun's and Aztec's §1964–§1965:** an
            // address the book has no name for has a Name line under the
            // well; Done's "Name …" row stays for one sent before.
            if !listing, let address = unsavedTo {
                MovePadSide(word: String(localized: "Name"), text: String(localized: "Save"),
                            glyph: "person.crop.circle.badge.plus") {
                    nameDraft = ""
                    naming = address
                }
                .transition(.opacity)
            }
        }
        .animation(DS.Motion.standard, value: deckOpen)
    }

    /// **THE FACTS STAND IN THEIR ROWS (user, 2026-12-06, of the canvas's
    /// "A2": "functionally what we want"):** what you have at From's end,
    /// what comes back at To's, never a caption under the well.
    private func padFact(_ r: LedgerRow) -> MovePadFact? {
        // What you have stands at From's end on every verb that spends it,
        // in one unit (review item 6): Send, Swap and a gift card's Pay with.
        guard receipt == nil, let with, verb == .send || verb == .swap || verb == .buy else { return nil }
        if r.opens == .with {
            let token = Op.spoken(left(with), decimals: with.token.decimals)
            let dollars = with.price != nil ? with.usd.map { Self.money($0) } : nil
            let value = Self.isDollar(with.token) ? (dollars ?? token) : amountInDollars ? (dollars ?? token) : token
            return MovePadFact(word: String(localized: "You have"), value: value, warn: over)
        }
        // **ITS UNIT, AS "IN DOLLARS" CARRIES ITS OWN (design pass D21,
        // owner, 2026-12-10):** "≈ 191.92 USDC", never a bare figure.
        if r.opens == .buy, verb == .swap, !over, let back = quotePrint {
            return MovePadFact(word: String(localized: "You get"), value: back)
        }
        return nil
    }

    /// The amount, the well's last row: its unit leading, the figure in the
    /// other unit at its end, a tap flipping to it.
    private func padAmount(seat: MovePadSeat) -> some View {
        let typing = focus == .amount
        let row = choiceRowListAt(stageOK: true).first { $0.opens == .amount }
        let sends = verb == .send || verb == .swap
        let flip: (word: String, value: String, act: () -> Void)? = {
            guard flips, let with, stage == nil, !Self.isDollar(with.token), let other = otherUnit(with) else { return nil }
            return (word: inDollars ? with.token.symbol : String(localized: "In dollars"), value: other,
                    act: { setDollars(!inDollars, with) })
        }()
        return MovePadAmount(text: amountChipText, placeholder: amount.isEmpty, warn: over, typing: typing,
                             disabled: stage != nil, unit: flip == nil && !sends ? amountSwitch : nil, note: sends ? nil : amountNote, seat: seat,
                             lead: with.map { MoveRowMark(token: $0.token.symbol) },
                             leadDollars: amountInDollars, leadBlank: with == nil, flip: flip) {
            if let row { lineTap(row) }
        }
        .shake(on: overShakes)
    }

    @ViewBuilder private var chipLines: some View {
        let rows = receipt != nil ? doneLines : choiceRowListAt(stageOK: true)
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            // The hold reads them in order (prd §1933); done, their fills
            // drain one after another, top to bottom.
            ForEach(Array(rows.enumerated()), id: \.element.id) { n, r in
                receiptLine(r)
                    .environment(\.moveHoldSlot, (n, holdLines))
                    .animation(DS.Motion.standard.delay(Double(n) * 0.09), value: receipt?.id)
                if let note = fieldNote(for: r) {
                    MoveFieldNote(text: note.text, ink: note.ink)
                }
            }
            // The steps' rows say it once they show (prd §2068).
            if let word = stageWord, !stepRowsShown {
                MoveStatusLine(word: word)
            }
            // **SENT KEEPS ITS LINES (prd §1932, user picked 6):** the
            // chips flat, then how it ended and when.
            if let receipt, !doneLines.isEmpty {
                let status = doneStatus(receipt)
                VStack(alignment: .leading, spacing: MoveReceipt.factGap) {
                    MoveStatusLine(word: status.word, ink: status.ink)
                    if let doneAt {
                        MoveReceiptFact(label: String(localized: "When"), value: doneAt.formatted(date: .omitted, time: .shortened))
                    }
                }
            }
        }
        .animation(DS.Motion.standard, value: deckOpen)
        .animation(DS.Motion.standard, value: focus)
        .animation(DS.Motion.standard, value: receipt?.id)
    }

    /// How a done move ended, in a word: arrived, on its way, not seen yet.
    private func doneStatus(_ r: Receipt) -> (word: String, ink: Color) {
        if r.past.hasSuffix(",") { return (String(localized: "Not seen yet"), DS.attentionInk) }
        if let moving = r.detail.components(separatedBy: " · ").first(where: { $0.hasPrefix(String(localized: "Moving to")) }) {
            return (moving, DS.textPrimary)
        }
        if r.link == nil { return (String(localized: "Not sent"), DS.textSecondary) }
        let word = switch verb {
        case .send: String(localized: "Arrived")
        case .sweep: String(localized: "Swept")
        default: String(localized: "Swapped")
        }
        return (word, DS.confirmInk)
    }

    /// One line: its word, and the answer as a chip; the open line's chip is
    /// lit, or is the search where its list searches.
    /// **A PAD'S OTHER CHOICES ARE PILLS TOO (prd §2076 item 10, user:
    /// "When as a pill"):** Swap's When, a gift card's Category, a send's
    /// From stand as the sides do, their word over a full-width pill. Open,
    /// a field keeps its word over it: the custom price and a search type in it.
    /// **WHEN IS A FACT ONCE THE SIDES ARE SAID (user, 2026-12-05: "it
    /// should look different" on the review; "stick with white"):** a box
    /// asks, and From and To stop asking when they turn into the sides, so
    /// When stops too: the first fact row, its clock, its answer in white,
    /// "When" under it. A tap still opens it.
    private func whenFact(_ r: LedgerRow) -> some View {
        Button { lineTap(r) } label: {
            MoveReceiptRow(title: r.value, sub: Self.rowName(.when, verb: verb)) {
                MoveFactMark(lead: .symbol("clock.fill"))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .disabled(stage != nil)
        .environment(\.moveWordsColumn, MoveReceipt.padColumn)
        .environment(\.moveMarkCentred, true)
        // It leads the facts' column, so it takes their pitch: the deck
        // under it opens with its own air (a receipt gap and the facts'
        // s2, measured on the simulator: 20pt), which here split one
        // column in two.
        .padding(.bottom, -(MoveReceipt.gap + DS.Space.s2))
        .accessibilityHint(Text("Changes when"))
    }

    /// Send's To, when it is a 0x the book has no name for and not yours:
    /// what the pad's Name line saves.
    private var unsavedTo: String? {
        guard verb == .send, receipt == nil, stage == nil,
              let a = resolved?.address, ENS.isHexAddress(a), resolved?.name == nil,
              AddressBook.shared.entry(for: a) == nil,
              !(YourAccountKey.address.map { WalletWatch.sameAddress($0, a) } ?? false) else { return nil }
        return a
    }

    @ViewBuilder private func padLine(_ r: LedgerRow) -> some View {
        let which = r.opens
        let on = which != nil && (which == deckOpen || (which == .amount && focus == .amount))
        let word = which.map { $0 == .from ? Self.rowName(.from, verb: verb) : deckWord($0) } ?? r.name
        if on, let which, Self.searchesInChip(which) {
            MovePadFieldRow(word: word, mark: r.mark, close: { lineTap(r) }) { chipField(for: which, rung: .heading24) }
        } else if on, which == .when, receipt == nil {
            // **WHEN KEEPS ITS WORD IN ITS WELL, AS FROM AND TO DO (user,
            // 2026-12-05, "do 1-7" of the canvas "Move: things to
            // tighten"):** it stood over the well, the one open line that did.
            MovePadFieldRow(word: word, searches: false, glyph: "clock", close: { lineTap(r) }) { priceField(r) }
        } else if on, let which, which == .amount {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                Text(verbatim: word)
                    .dsText(.label15)
                    .foregroundStyle(DS.textSecondary)
                    .padding(.leading, MovePad.inset)
                    .accessibilityHidden(true)
                receiptChip(r)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            MovePadSide(word: word,
                        text: chipText(r, on: on), mark: r.mark, face: chipFace(r, side: true),
                        glyph: which == .group ? buyGroup?.glyph
                            : r.mark == nil && chipFace(r) == nil && which == .when ? "clock" : nil,
                        tone: receipt != nil ? .done : chipTone(r, on: on),
                        disabled: stage != nil || receipt != nil) { lineTap(r) }
                .moveFlight(flightKey(r), in: flight)
        }
    }

    @ViewBuilder private func receiptLine(_ r: LedgerRow) -> some View {
        let which = r.opens
        let on = which != nil && (which == deckOpen || (which == .amount && focus == .amount))
        // From keeps its own word: the deck folded it into Token (prd §1909),
        // but on the receipt it is where the money leaves.
        MoveReceiptLine(label: which.map { $0 == .from ? Self.rowName(.from, verb: verb) : deckWord($0) } ?? r.name, chip: true) {
            receiptChip(r)
        }
    }

    /// **A CUSTOM PRICE IS TYPED ON MOVE'S KEYS (prd §1989, retiring
    /// §1683's Custom row and the iPhone's keyboard):** the When chip is the
    /// field, + / − before a percent, % | $ at its end. The figure carries no
    /// % of its own: the switch says the unit, once.
    private func priceField(_ r: LedgerRow, bare: Bool = true) -> some View {
        MoveField(text: priceFieldFigure, tone: limitMet ? .warn : .open,
                  placeholder: priceDigits.wrappedValue.isEmpty,
                  lead: priceInPercent ? AnyView(priceSign) : nil,
                  accessory: AnyView(MoveUnitSwitch(symbol: "$", dollars: priceInPercent, disabled: stage != nil, first: "%") {
                      setPriceUnit(percent: $0)
                  }),
                  disabled: stage != nil, bare: bare) { lineTap(r) }
    }

    /// The price field's figure: `priceFieldText` without its "%", which
    /// the % | $ switch beside it already says.
    private var priceFieldFigure: String {
        let digits = priceDigits.wrappedValue
        if priceInPercent { return digits.isEmpty ? "0" : digits }
        return digits.isEmpty ? "$0" : "$" + Self.grouped(digits)
    }

    /// A line's chip, under whichever label stands over it.
    @ViewBuilder private func receiptChip(_ r: LedgerRow) -> some View {
        let which = r.opens
        let on = which != nil && (which == deckOpen || (which == .amount && focus == .amount))
        Group {
            if on, let which, Self.searchesInChip(which) {
                MoveChipField { chipField(for: which) }
            } else if on, which == .when, receipt == nil {
                priceField(r, bare: false)
            } else {
                let typing = on && which == .amount
                MoveChip(text: chipText(r, on: on), mark: r.mark, face: chipFace(r),
                         tone: receipt != nil ? .done : chipTone(r, on: on),
                         caret: typing, disabled: stage != nil || receipt != nil,
                         placeholder: typing && amount.isEmpty,
                         accessory: typing ? amountSwitch : nil) { lineTap(r) }
                    // **TOO MUCH SAYS SO IN THE CHIP (prd §1933):** amber and
                    // one shake as it goes over; the foot says by how much.
                    .shake(on: which == .amount ? overShakes : 0)
                    .moveFlight(flightKey(r), in: flight)
            }
        }
    }

    /// **EVERY ADDRESS WEARS ITS FACE (prd §1933):** To's chip carries the
    /// face the Wallet draws for that address, so a lookalike looks like
    /// someone else.
    /// `paper`: the receipt's end, a circle standing on its own (`shelf`);
    /// otherwise beside a chip's words (`row`). Named here, never passed in
    /// as a number, so every face stays on the ramp (`face-ramp-audit.py`).
    private func chipFace(_ r: LedgerRow, paper: Bool = false, side: Bool = false) -> AnyView? {
        // On the pad's sides it stands at the token mark's size over it.
        let size = side ? MovePad.sideMark : paper ? DS.Face.shelf : DS.Face.row
        // Your own account wears your face too (user, 2026-12-08: "who i'm
        // sending it to - me").
        guard r.opens == .to, r.mark == nil, let a = resolved?.address, ENS.isHexAddress(a) else { return nil }
        // A company in the book wears its logo here as in To's list (prd
        // §1534, §2076 item 14), never a generated face.
        if let name = resolved?.name, AssetMark.hasAsset(name) {
            return AnyView(MoveRowMark(token: name, size: size).accessibilityHidden(true))
        }
        return AnyView(WalletFace(address: a, size: size, circular: true).accessibilityHidden(true))
    }

    /// The token chip's flight key: its row in the list shares it.
    private func flightKey(_ r: LedgerRow) -> String? {
        guard r.opens == .with, let with else { return nil }
        return MoveFlight.key(symbol: with.token.symbol, network: network.name)
    }

    private func chipText(_ r: LedgerRow, on: Bool) -> String {
        if r.opens == .amount, on { return amountChipText }
        return r.value == Self.unpicked ? String(localized: "Choose") : r.value
    }

    /// **$ | TOKEN IN THE FIELD, BESIDE THE NUMBER IT CHANGES (prd §1989,
    /// moving §1931's switch off the Token line), only where it changes
    /// something (§1932):** a dollar token's figure is its dollars.
    private var amountSwitch: AnyView? {
        guard flips, let with, stage == nil, !Self.isDollar(with.token) else { return nil }
        return AnyView(MoveUnitSwitch(symbol: with.token.symbol, dollars: inDollars) { setDollars($0, with) })
    }

    /// The line under an open field (prd §1989): the Amount's, or When's.
    private func fieldNote(for r: LedgerRow) -> (text: String, ink: Color)? {
        guard receipt == nil, stage == nil else { return nil }
        if r.opens == .amount, focus == .amount { return amountNote }
        if r.opens == .when, deckOpen == .when { return priceNote }
        return nil
    }

    /// **WHAT THE FIGURE MEANS (prd §1989).** What you have before a digit;
    /// the figure in the other unit and what it is out of while you type;
    /// once over, what you have, in amber (the foot says by how much).
    private var amountNote: (text: String, ink: Color)? {
        guard let with, verb == .send || verb == .swap || verb == .buy else { return nil }
        let token = Op.spoken(left(with), decimals: with.token.decimals) + " " + with.token.symbol
        let dollars = with.price != nil ? with.usd.map { Self.money($0) } : nil
        let both = dollars.map { Self.isDollar(with.token) ? token : $0 + " · " + token } ?? token
        // **A GIFT CARD'S HOLD HAS SOMETHING TO READ (the 2026-12-08 walk:
        // "Hold to buy" stood off the keys with no seller and no balance).**
        // Who sells it and what you pay from, under the figure; the price in
        // the token is the seller's, said on the receipt once it answers.
        // What you have stands at Pay with's end, as From's does (review item 6).
        // Once a figure is typed the receipt under it says who sells it
        // (the 2026-12-17 walk: "Sold by Bitrefill" twice, one over the other).
        if verb == .buy { return amount.isEmpty ? (String(localized: "Sold by") + " Bitrefill", DS.textSecondary) : nil }
        // **A FIGURE HELIOS COULD NOT PROVE SAYS SO (ruled 2026-12-08).** It
        // was read from the node as before and shown as any other; only the
        // Nodes page said which was which. Before a digit, where the balance
        // is the line's whole subject.
        if amount.isEmpty || units == nil {
            let unproven: Bool = {
                guard network.chainId == ChainVerify.chainId, ChainVerifyStore.available,
                      case .notVerified = ChainVerifyModel.shared.state else { return false }
                return true
            }()
            return (unproven ? String(localized: "You have \(both) · not checked against Ethereum")
                    : String(localized: "You have \(both)"), DS.textSecondary)
        }
        if over { return (String(localized: "You have \(both)"), DS.attentionInk) }
        // "You have" before a digit and after it (canvas "Move: things to
        // tighten", item 3): "of 0.0842 ETH" changed the line's grammar mid-typing.
        let other = Self.isDollar(with.token) ? nil : otherUnit(with).map { "≈ " + $0 }
        let have = String(localized: "You have \(amountInDollars ? (dollars ?? token) : token)")
        return ([other, have].compactMap { $0 }.joined(separator: " · "), DS.textSecondary)
    }

    /// The price as typed, in its unit: "5 %", "$3,700"; "0 %" before a digit.
    private var priceFieldText: String {
        let digits = priceDigits.wrappedValue
        if priceInPercent { return (digits.isEmpty ? "0" : digits) + " %" }
        return digits.isEmpty ? "$0" : "$" + Self.grouped(digits)
    }

    /// The price's digits, its sign apart: the keys type only digits and a
    /// point, and the sign is the field's own + / −.
    private var priceDigits: Binding<String> {
        Binding(get: { String(priceText.drop { $0 == "-" || $0 == "+" || $0 == "−" }) },
                set: { new in
                    let negative = priceInPercent && (priceText.hasPrefix("-") || (priceText.isEmpty && presetSign < 0))
                    whenPick = .price
                    whenFor = limitPair
                    whenPreset = nil
                    priceText = (negative ? "-" : "") + new
                })
    }

    /// The price falls or rises from today's: a percent's sign, in the field.
    private var priceNegative: Bool {
        priceText.hasPrefix("-") || (priceDigits.wrappedValue.isEmpty && !priceText.hasPrefix("+") && presetSign < 0)
    }

    private var priceSign: some View {
        Button {
            let digits = priceDigits.wrappedValue
            withAnimation(DS.Motion.standard) {
                whenPick = .price
                whenFor = limitPair
                whenPreset = nil
                priceText = (priceNegative ? "+" : "-") + digits
                if priceText.hasPrefix("+"), !digits.isEmpty { priceText.removeFirst() }
            }
            DSHaptic.selection()
        } label: {
            Text(verbatim: priceNegative ? "−" : "+")
                .dsText(.heading20)
                .foregroundStyle(DS.textPrimary)
                .frame(width: 30, height: 30)
                .background(DS.fillFaint, in: Circle())
                .dsTapTarget()
                .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .disabled(stage != nil)
        .accessibilityLabel(priceNegative ? Text("Below today's price") : Text("Above today's price"))
        .accessibilityHint(Text("Changes it"))
    }

    /// A price the market already meets fills at once: selling the priced
    /// token at or under today's, buying it at or over.
    private var limitMet: Bool {
        guard let nowPrice, let p = limitPrice.flatMap(YourAccountOrder.value) else { return false }
        return presetSign > 0 ? p <= nowPrice : p >= nowPrice
    }

    /// Under the price: today's before a digit, the price in the other unit
    /// and when it swaps, or in amber that it fills at once.
    private var priceNote: (text: String, ink: Color)? {
        guard let nowPrice, let t = pricedToken else { return nil }
        let now = Self.dollarWords(nowPrice)
        guard let p = limitPrice.flatMap(YourAccountOrder.value) else {
            return (String(localized: "\(t.symbol) is \(now) now"), DS.textSecondary)
        }
        if limitMet {
            return (presetSign > 0 ? String(localized: "Not over today's \(now), so it fills at once")
                                   : String(localized: "Not under today's \(now), so it fills at once"), DS.attentionInk)
        }
        let price = priceInPercent ? Self.dollarWords(p)
            : (YourAccountOrder.percentWords(p, from: nowPrice).map { String(localized: "\($0) from today") } ?? now)
        return (String(localized: "\(price) · swaps when \(t.symbol) reaches it"), DS.textSecondary)
    }

    /// When's keys: Now and the presets as the top row, then the digits.
    private var priceKeys: some View {
        VStack(spacing: MoveReceipt.gap) {
            Spacer(minLength: 0)
            MoveQuickKeys(keys: whenQuickKeys, disabled: stage != nil)
            MoveKeypad(text: priceDigits,
                       places: priceInPercent ? 2 : ((nowPrice ?? 1) < 1 ? 6 : 2),
                       disabled: stage != nil,
                       keyHeight: Self.bigKeyHeight, big: true)
        }
        .transition(.opacity)
    }

    /// Now, then the three presets in the unit the price is typed in.
    private var whenQuickKeys: [MoveQuickKeys.Key] {
        var keys = [MoveQuickKeys.Key(id: "now", word: String(localized: "Now"), on: when == .now) {
            pick {
                whenPick = .now
                whenFor = limitPair
                whenPreset = nil
                priceText = ""
            }
        }]
        for pct in Self.whenPresets {
            let signed = pct * presetSign
            let percentWords = (signed < 0 ? "−" : "+") + "\(pct)%"
            let word = priceInPercent ? percentWords : (nowPrice.map { Self.dollarWords($0 * (1 + Double(signed) / 100)) } ?? percentWords)
            keys.append(MoveQuickKeys.Key(id: "\(signed)", word: word, on: limiting && whenPreset == signed) { setPreset(signed) })
        }
        return keys
    }

    private func chipTone(_ r: LedgerRow, on: Bool) -> MoveChipTone {
        if r.opens == .amount, over { return .warn }
        if on { return .open }
        return r.value == Self.unpicked ? .empty : .answered
    }

    /// The figure typed, in the unit it is typed in; "$0" before a digit.
    private var amountChipText: String {
        if let with { return heroFigure(with) }
        return amount.isEmpty ? "$0" : "$" + Self.grouped(amount)
    }

    /// A line's chip: opens its list or raises the keys; tapped again, closes.
    private func lineTap(_ r: LedgerRow) {
        guard var which = r.opens else { return }
        if which == deckOpen || (which == .amount && focus == .amount) {
            withAnimation(DS.Motion.standard) { open = nil }
            focus = nil
            return
        }
        if which == .destination, !networkPicked { which = .network }
        tapBlank(which)
    }

    /// The open chip's field: a name, an ENS name or an address for To; a
    /// token's name or a pasted contract for the others.
    /// `rung` is the answer's size where the field stands: a pad pill's
    /// heading20, a chip's heading20, so Search reads as Choose does.
    @ViewBuilder private func chipField(for which: Blank, rung: DSTextStyle = .heading20) -> some View {
        if which == .to {
            HStack(spacing: DS.Space.s2) {
            // An app tapped in To's row (prd §2034 item 4): its mark leads the
            // field, which asks for that app's handle; a tap on the mark
            // goes back to the plain field.
            if let app = peerApp {
                Button {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { peerApp = nil }
                } label: {
                    MoveRowMark(brand: app.name, size: MoveReceipt.chipMark)
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("\(app.name), tap to search everything"))
            }
            ZStack(alignment: .leading) {
                if to.isEmpty {
                    Text(verbatim: peerApp?.askFor ?? String(localized: "Name or address")).dsText(rung).foregroundStyle(DS.textTertiary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                TextField(String(localized: "Name, ENS or address"), text: $to, prompt: Text(verbatim: ""))
                    .focused($textFocus, equals: .to)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { if resolved != nil { pick {} } }
                    .onChange(of: to) { _, typed in takeTacitRequest(typed) }
                    .dsText(rung)
                    .foregroundStyle(DS.textPrimary)
            }
            }
        } else {
            let prompt = which == .buy ? String(localized: "Search or paste an address") : String(localized: "Search")
            ZStack(alignment: .leading) {
                if search.isEmpty {
                    Text(verbatim: prompt).dsText(rung).foregroundStyle(DS.textTertiary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                TextField(prompt, text: $search, prompt: Text(verbatim: ""))
                    .focused($textFocus, equals: .search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .task(id: search) { await lookUpPasted() }
                    .dsText(rung)
                    .foregroundStyle(DS.textPrimary)
            }
        }
    }

    /// **QUICK AMOUNTS ON THE KEYS (prd §1932, retiring §1931's chips on the
    /// Amount line, which pushed a long figure off the page).** A share of
    /// the token for Send and Swap; Buy's round sums.
    private var quickKeys: [MoveQuickKeys.Key] {
        if verb == .deposit {
            return Self.amountSteps.map { step in
                MoveQuickKeys.Key(id: "\(step)", word: "$\(step)", on: amount == "\(step)") {
                    withAnimation(DS.Motion.standard) { amount = "\(step)" }
                    keysDone()
                }
            }
        }
        guard let with, verb == .send || verb == .swap else { return [] }
        let share = shareBinding(with)
        return MoveQuickKeys.shares.map { p in
            // Over what there is, no share is the pick (it only reads as Max).
            MoveQuickKeys.Key.share(p, on: share.wrappedValue == p && !over) {
                if p == 100 {
                    useAll(with)
                } else {
                    withAnimation(DS.Motion.standard) { share.wrappedValue = p }
                    keysDone()
                }
            }
        }
    }

    /// **A SUM IS A WHOLE ANSWER (prd §2076 item 12):** 25%, 50% and Earn's
    /// sums lower the keys and go on, as Max already did, so a move made
    /// with one tap lands on its ready page; a typed figure keeps the keys
    /// up, since the next digit may still come.
    private func keysDone() {
        guard !over else { return }
        focus = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            advance()
        }
    }

    /// A dollar token: its figure is its dollars, so $ | token changes
    /// nothing (prd §1932).
    static func isDollar(_ t: Op.Token) -> Bool { isDollar(symbol: t.symbol) }

    /// One list for every page: Aztec knew one, Railgun three, Earn seven,
    /// so "$ | USDS" showed on one page and not its sibling (2026-12-08).
    static func isDollar(symbol: String) -> Bool {
        ["USDC", "USDT", "USDG", "USDS", "DAI", "PYUSD", "USDE", "USDBC", "FRAX", "LUSD", "GHO", "RLUSD", "USD₮0", "USDT0"]
            .contains(symbol.uppercased())
    }

    /// **ADD ANOTHER IN THE FOOT, BESIDE BACK (prd §1931, user: "option 1").**
    private var addAnotherWord: some View {
        MoveAddAnotherWord(hint: Text("Keeps this in the transaction and starts the next one")) { add() }
    }

    /// A done fact's mark, as ready's: a cost wears the $, how long the
    /// clock; anything else stands in the rows' column with no mark.
    static func doneLead(_ fact: String) -> MoveFactLead {
        if fact.contains("$") { return .symbol("dollarsign") }
        if fact.rangeOfCharacter(from: .decimalDigits) != nil,
           ["second", "minute", "hour", "day"].contains(where: fact.localizedLowercase.contains) { return .symbol("clock.fill") }
        return .none
    }

    /// **DONE STAYS ON THE PAGE (prd §1904 item 7).** The sentence is in the
    /// past tense and the facts are its receipt; the deck offers what comes
    /// next: the same send again, the explorer, Activity, the receipt shared.
    @ViewBuilder private func receiptRows(_ r: Receipt) -> some View {
        // The facts and the explorer's door are the paper's (`donePaper`);
        // here, what comes next, once the paper is out.
        VStack(alignment: .leading, spacing: 0) {
            // A first send to an unnamed address: name it here, and the
            // next send is a pick from your book (prd §1586).
            ForEach(r.names, id: \.self) { address in
                Button {
                    nameDraft = ""
                    naming = address
                } label: {
                    MoveReceiptRow(title: String(localized: "Name \(AddressTail.short(address))"), ink: DS.moveInk) { MoveFactMark(lead: .symbol("person.crop.circle.badge.plus")) }
                }
                .buttonStyle(RowPress())
                .transition(.opacity)
            }
            // A tag you paid and have not saved: one tap keeps it as a
            // contact, under the tag's own name (prd §1767). Contacts
            // renames it.
            ForEach(r.tags, id: \.self) { tag in
                Button {
                    let name = tag
                    ContactBook.shared.save(Identity.make(.zkMoney, tag), name: name)
                    withAnimation(DS.Motion.standard) { self.receipt?.tags.removeAll { $0 == tag } }
                    DSHaptic.success()
                    say(String(localized: "Saved \(name)"))
                } label: {
                    MoveReceiptRow(title: String(localized: "Save \(tag)"), ink: DS.moveInk) { MoveFactMark(lead: .symbol("person.crop.circle.badge.plus")) }
                }
                .buttonStyle(RowPress())
                .transition(.opacity)
            }
            if verb == .send, let a = Again.read(account) {
                Button {
                    withAnimation(DS.Motion.standard) { receipt = nil; orderShown = nil }
                    takeAgain(a)
                } label: {
                    MoveReceiptRow(title: String(localized: "Send again"), ink: DS.moveInk) { MoveFactMark(lead: .symbol("arrow.clockwise")) }
                }
                .buttonStyle(RowPress())
            }
            if let symbol = r.makePrivate {
                Button { makePrivateAfterSwap(symbol) } label: {
                    MoveReceiptRow(title: String(localized: "Make private"), ink: DS.moveInk) { MoveFactMark(lead: .symbol("eye.slash")) }
                }
                .buttonStyle(RowPress())
            }
            if let tac = r.tac {
                Button {
                    TacitAfterSwap.opening = tac
                    withAnimation(DS.Motion.standard) { receipt = nil; orderShown = nil; tacitOpen = true }
                } label: {
                    MoveReceiptRow(title: TacitAfterSwap.verb, ink: DS.moveInk) { MoveFactMark(lead: .brand("Tacit")) }
                }
                .buttonStyle(RowPress())
            }
            // Where the move is kept (prd §1805).
            Button {
                DSHaptic.selection()
                chrome.moveTray = false
                chrome.openWalletActivity()
            } label: {
                MoveReceiptRow(title: String(localized: "See in your activity"), ink: DS.moveInk) { MoveFactMark(lead: .symbol("list.bullet")) }
            }
            .buttonStyle(RowPress())
        }
        .padding(.top, DS.Space.s3)
        .opacity(receiptPrinted ? 1 : 0)
        .allowsHitTesting(receiptPrinted)
    }

    // MARK: - The paper (canvas "Review turns into a receipt", 2026-12-05)

    /// The word the paper's stamp presses on: how it ended, only once it
    /// has (prd §83). Not seen yet, an order still open and a move that was
    /// never sent wear none, and say it in the paper's head.
    private func doneStamp(_ r: Receipt) -> String? {
        guard r.link != nil, !r.past.hasSuffix(","), orderShown?.state != .open else { return nil }
        return r.past
    }

    /// **DONE IS A RECEIPT THE PAGE PRINTS (user, 2026-12-05: "Build
    /// it").** The move's lines, how it went and the explorer's door on one
    /// strip of paper that feeds up out of the foot as it lands, then its
    /// stamp. What a swap got leads; what it paid is said under it.
    @ViewBuilder private func donePaper(_ r: Receipt) -> some View {
        let stamp = doneStamp(r)
        let several = r.lines.contains(where: \.starts)
        let first = several ? nil : r.lines.first { $0.glue == nil }
        let got = several || verb != .swap ? nil : r.lines.first { $0.glue == String(localized: "for") }
        let lead = (got ?? first).map { Self.paperValue($0.text) }
        let sub = got != nil ? first.map { String(localized: "From \(Self.paperValue($0.text))") } : nil
        let head = [stamp == nil ? r.past.trimmingCharacters(in: CharacterSet(charactersIn: ",")) : pageTitle(verb),
                    doneAt.map { "\(FeedScreen.dayWord($0)), \($0.formatted(date: .omitted, time: .shortened))" }]
            .compactMap { $0 }.joined(separator: " · ")
        let rows = several ? [] : doneLines.filter { $0.opens != .amount }
        let said = r.lines.filter { l in rows.isEmpty && l.text != first?.text && l.text != got?.text }
        let status = doneStatus(r)
        let done = r.detail.components(separatedBy: " · ").filter { !$0.isEmpty }
        let from = rows.first { $0.opens == .with }
        let to = rows.first { $0.opens == toSideKind }
        MoveReceiptPaper(stamp: stamp, prints: true, stampTop: MoveReceiptPaperMetrics.inset + DS.Space.s6,
                         onPrinted: { withAnimation(DS.Motion.standard) { receiptPrinted = true } }) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: head)
                    .dsText(.label15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                // The two ends, and the room the stamp stands in.
                if from?.mark != nil || stamp != nil {
                    HStack(spacing: DS.Space.s2) {
                        if let m = from?.mark {
                            MoveRowMark(token: m.token, network: m.network, brand: m.brand, size: Self.paperEnd)
                            if let to, to.mark != nil || chipFace(to, paper: true) != nil {
                                Image(systemName: "arrow.right")
                                    .dsGlyph(.caption, weight: .semibold)
                                    .foregroundStyle(DS.textSecondary)
                                if let face = chipFace(to, paper: true) {
                                    face
                                } else if let m = to.mark {
                                    MoveRowMark(token: m.token, network: m.network, brand: m.brand, size: Self.paperEnd)
                                }
                            }
                        }
                    }
                    .frame(height: Self.paperEnd, alignment: .leading)
                    .padding(.top, DS.Space.s3)
                    .accessibilityHidden(true)
                }
                if let lead {
                    Text(verbatim: lead)
                        .dsText(.price40)
                        .foregroundStyle(DS.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.top, DS.Space.s3)
                }
                if let sub {
                    Text(verbatim: sub)
                        .dsText(.label15)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        MoveReceiptPaperLine(name: row.opens.map { $0 == .from ? Self.rowName(.from, verb: verb) : deckWord($0) } ?? row.name,
                                             value: row.value) {
                            if let m = row.mark {
                                MoveRowMark(token: m.token, network: m.network, brand: m.brand, size: 20)
                            }
                        }
                    }
                    ForEach(Array(said.enumerated()), id: \.offset) { _, l in
                        MoveReceiptPaperLine(name: Self.lineCase(l.glue ?? r.past), value: Self.paperValue(l.text))
                    }
                    // How it stands, where the stamp does not already say it.
                    if status.word != stamp {
                        MoveReceiptPaperLine(name: String(localized: "Status"), value: status.word, ink: status.ink)
                    }
                    ForEach(done, id: \.self) { fact in
                        MoveReceiptPaperLine(name: Self.lineCase(fact))
                    }
                    // The explorer's door, a line of the receipt (user: "the
                    // barcode is meaningless … it could be a link to the explorer").
                    if let link = r.link, let name = r.linkName {
                        Button { openURL(link) } label: {
                            HStack(spacing: DS.Space.s1) {
                                Text(verbatim: r.linkTitle ?? String(localized: "View on \(name)"))
                                    .dsText(.heading20)
                                Image(systemName: "arrow.up.right")
                                    .dsGlyph(.caption, weight: .semibold)
                                    .accessibilityHidden(true)
                            }
                            .foregroundStyle(DS.moveInk)
                            .frame(minHeight: DS.Hit.min, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(RowPress())
                    }
                }
                .padding(.top, DS.Space.s3)
            }
        }
        .id(r.id)
        .zIndex(1)
    }

    /// An end's mark on the paper: a circle standing on its own, the face
    /// ramp's `shelf` (was 40, off the ramp).
    private static let paperEnd: CGFloat = DS.Face.shelf

    /// A sentence's last word ends in its stop ("Base."); a line's does not.
    static func paperValue(_ text: String) -> String {
        text.hasSuffix(".") ? String(text.dropLast()) : text
    }

    /// **DONE FOLDS THE RECEIPT INTO ACTIVITY (prd §1935, user: "oh that is
    /// nice. do 7 too").** In the tray over Home the receipt shrinks down and
    /// away, Move closes, and Home lands on Activity, where the move now is,
    /// and brightens it once (the Feed's landing, §1208l). Elsewhere, and
    /// under Reduce Motion, Done starts a fresh move as before.
    private func foldIntoActivity() {
        guard inTray, PhoneHome.isOn else {
            withAnimation(DS.Motion.standard) { receipt = nil; orderShown = nil }
            return
        }
        DSHaptic.lift()
        withAnimation(reduceMotion ? nil : DS.Motion.swap) { folding = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 260))
            chrome.moveTray = false
            chrome.feedJump = FeedScreen.homeWalletName
            // The sheet is gone before the page underneath resets.
            try? await Task.sleep(for: .milliseconds(600))
            receipt = nil
            orderShown = nil
            folding = false
        }
    }

    /// **SHARE IN THE FOOT, BESIDE DONE (prd §1932).**
    private func shareWord(_ r: Receipt) -> some View {
        ShareLink(item: Self.receiptWords(r)) {
            Text("Share")
                .dsText(.heading20)
                .foregroundStyle(DS.textSecondary)
                .frame(minHeight: DS.Hit.min)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }


    /// "Sent 25 USDC to ana.eth on Base.": the receipt as one sentence.
    static func receiptWords(_ r: Receipt) -> String {
        let words = r.lines.map { line in [line.glue, line.text].compactMap { $0 }.joined(separator: " ") }
        let text = ([r.past] + words).joined(separator: " ")
        return text.hasSuffix(".") ? text : text + "."
    }

    /// Receive's places fill the deck (the same test `deckBody` draws them by).
    private var receivePlacesUp: Bool {
        receipt == nil && stage == nil && deckOpen == nil && focus != .amount
            && verb == .receive && receiveList
    }


    /// What the step on asks: its list, the keys, the verb's kinds, Receive's
    /// places, or at Ready, Add another.
    @ViewBuilder private func deckBody(room: CGFloat) -> some View {
        if let receipt {
            factsOver {
                donePaper(receipt)
                receiptRows(receipt)
            }
            .transition(.opacity)
        } else if let stage, stepRowsShown {
            // **READY, SENDING, DONE ON ONE PAGE (prd §2068):** the receipt
            // stays where Ready drew it; the steps tick in under it.
            factsOver {
                VStack(alignment: .leading, spacing: 0) {
                    if offersDetails {
                        sweepSides
                        readyReceipt
                    } else {
                        let facts = readyFacts(listed: false)
                        if !facts.isEmpty {
                            // Buy by card prints the name at the left and the
                            // answer at the right, as the paper's lines do
                            // (user, 2026-12-09: "flip").
                            MoveDeckFacts(title: readyTitle, facts: facts, lines: verb == .deposit, lineHeight: verb == .deposit ? MoveReceiptPaperMetrics.lineHeight : MoveSentence.factHeight)
                                // On the paper (a gift card) its facts stand `outset` in, as
                                // the paper's own lines (walked 2026-12-10: flush to the edge).
                                .padding(.horizontal, paperOn ? DSBubble.outset : 0)
                        }
                    }
                    MoveStageRows(stage: stage)
                }
                .padding(.top, DS.Space.s2)
            }
            .transition(.opacity)
        } else if stage != nil {
            // The receipt's lines and its Status line say it (prd §1931).
            factsOver { EmptyView() }
                .transition(.opacity)
        } else if deckOpen == .when {
            // **WHEN RAISES THE KEYS (prd §1989):** Now and the presets on
            // their top row; typing a price is the custom one.
            priceKeys
        } else if let o = deckOpen {
            // **NO SEARCH BAR OVER THE LIST (prd §1931):** the open chip is
            // the search; the list starts under the receipt.
            // `room` already runs to the foot's bottom (the GeometryReader
            // spans the foot), so the list is that tall and no taller: a
            // list a foot taller ran past the foot, spent its clearance
            // there, and its last row stayed under the fade (user,
            // 2026-11-21: "the last token in a list is partially covered by
            // the bottom and you can barely tap it").
            choices(room: room, inset: MoveDeck.listClearance,
                    searches: Self.searches(o) && !Self.searchesInChip(o), which: o, named: false) { list(for: o) }
                .id(o)
                .transition(.opacity)
                .onAppear { menuUp = true }
                .onDisappear { menuGone() }
        } else if focus == .amount {
            // **BIG KEYS, ONE PLACE ON EVERY VERB (prd §1931, user: "it
            // should feel the same"):** the keypad stands on the foot at
            // one height whatever the receipt above it holds.
            // **THE KEYS BELONG TO THE AMOUNT (prd §2019, the polish pass:
            // 64pt of nothing stood between "of 248.4 USDC" and the sums):**
            // the sums sit under the amount's line, the air goes above the
            // foot.
            VStack(spacing: MoveReceipt.gap) {
                // The pad's amount is its own row above (2026-12-06): the
                // keys come right under it, as on every other verb, and the
                // air goes over the foot (pushed down, the last row sat
                // under the foot's fade).
                let quick = quickKeys
                if !quick.isEmpty { MoveQuickKeys(keys: quick, disabled: stage != nil) }
                MoveKeypad(text: $amount,
                           places: amountInDollars ? 2 : min(with?.token.decimals ?? 18, 18),
                           disabled: stage != nil,
                           keyHeight: Self.bigKeyHeight, big: true)
                Spacer(minLength: 0)
            }
            .transition(.opacity)
        } else if receivePlacesUp {
            // What a copy said stands over the places: the demo's "This
            // works once you leave the demo." was said and never drawn, so
            // a tap on a copy did nothing at all (walked 2026-11-21).
            // The places scroll: four places and their lines run past the
            // foot on a phone, and a plain stack clipped them unreachable.
            // The last line clears the foot as every Move list does (§1939).
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let hint {
                    hintText(hint).transition(.opacity)
                }
                // An opened card comes into view in step with its own growth
                // (`ReceiveDeckScroll`).
                ReceiveDeckScroll(front: receiveFront) {
                    ReceivePlaces(account: account, networks: receiveNetworks, front: $receiveFront,
                                  payGas: { address, eth in payGas(address, eth) })
                }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                    .contentMargins(.bottom, MoveDeck.listClearance, for: .scrollContent)
            }
            .transition(.opacity)
        } else if deckReady {
            // **READY IS THE RECEIPT, LONGER (prd §1931):** its facts are
            // lines of the receipt's own shape, under its choices.
            ScrollView {
                // One explicit stack, as `factsOver`'s: two loose children
                // of a ScrollView drew a hint ("This works once you leave the
                // demo.") over Details' words (walked 2026-11-21).
                VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                // The facts stand at the receipt's one pitch: nothing above
                // them takes a gap when it draws nothing (prd §1932).
                deckFacts
                VStack(alignment: .leading, spacing: 0) {
                    if readyListed {
                        if let pair = lookalikePair {
                            pair.padding(.horizontal, DSRoomChassis.rowInset).padding(.bottom, DS.Space.s4)
                        }
                        sweepSides
                        readyReceipt
                    } else {
                        let facts = readyFacts(listed: false)
                        if !facts.isEmpty {
                            // Buy by card prints the name at the left and the
                            // answer at the right, as the paper's lines do
                            // (user, 2026-12-09: "flip").
                            MoveDeckFacts(title: readyTitle, facts: facts, lines: verb == .deposit, lineHeight: verb == .deposit ? MoveReceiptPaperMetrics.lineHeight : MoveSentence.factHeight)
                                // On the paper (a gift card) its facts stand `outset` in, as
                                // the paper's own lines (walked 2026-12-10: flush to the edge).
                                .padding(.horizontal, paperOn ? DSBubble.outset : 0)
                        }
                    }
                }
                .environment(\.moveHoldSlot, (holdLines - 1, holdLines))
                .frame(maxWidth: .infinity, alignment: .leading)
                // What the move says back stands a step off what you chose,
                // and off a warning over it (prd §2061).
                .padding(.top, DS.Space.s2)
                }
                // Where the paper ends: under its last line.
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.paperSpace)).maxY } action: { notePaperEnd($0) }
                // **THE TOKENS ARE A LIST, NOT THE RECEIPT (2026-12-07):**
                // they stand on the page under the paper's torn edge.
                // **THE SLIP STANDS ALONE (user, 2026-12-08: "maybe the list
                // isn't supposed to show when the slip is"; "it says
                // 'tokens' but i don't think we even use that as a section
                // title anywhere").** With the paper up the tokens are in
                // Under's list, one tap away; they stand here only when
                // there is no paper to read (nothing would be swept).
                if verb == .sweep, let plan = sweepPlan, !paperOn {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(plan.rows) { row in sweepRow(row) }
                    }
                    .padding(.top, paperOn ? MoveReceiptTornEdge.depth : 0)
                    .environment(\.movePaper, false)
                }
                }
                .padding(.bottom, MoveDeck.listClearance)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .transition(.opacity)
        } else if canAddAnother {
            factsOver { limitLedger }.transition(.opacity)
        } else {
            factsOver { limitLedger }.transition(.opacity)
        }
    }

    /// A limit order's facts (Through, its fee) under its line, at the
    /// receipt's full width, as Ready draws a swap's "Swaps".
    @ViewBuilder private var limitLedger: some View {
        if limiting, with != nil, receipt == nil, !limitReady {
            VStack(alignment: .leading, spacing: MoveReceipt.gap) {
                MoveReceiptFact(label: String(localized: "Through"),
                                value: "CoW Swap · " + String(localized: "\(YourAccountOrder.feeWords) fee"))
                ledger(door: false, inDeck: true)
            }
            .padding(.top, DS.Space.s2)
        }
    }

    /// **THE HOLD DIMS THE DECK (prd §1917):** while the act is held, all but
    /// the sentence filling and the held word step back.
    private var holdDim: Double { MoveHoldState.shared.held && stage == nil ? 0.35 : 1 }

    /// The move's stages on the steps' track once it is held (prd §1917):
    /// signed, sent, then its end in its own word. Nil before the hold.
    /// **ONE WORD THAT TURNS INTO THE NEXT (prd §1933):** where the move is
    /// once it is held; the receipt's Status says how it ended.
    private var stageWord: String? {
        guard let stage, receipt == nil, verb == .send || verb == .swap || verb == .sweep else { return nil }
        return switch stage {
        case .preparing: String(localized: "Preparing")
        case .signing, .cosigning: String(localized: "Signing")
        case .sending: String(localized: "Sending")
        case .landing: String(localized: "On its way")
        }
    }

    /// How many lines the hold reads (prd §1933): the choices, then the
    /// facts at Ready, Details' rows as one.
    private var holdLines: Int {
        choiceRowListAt(stageOK: true).count + 1
    }

    private var stageTrack: [MoveStageTrack.Segment]? {
        guard let stage, receipt == nil, verb == .send || verb == .swap || verb == .sweep else { return nil }
        let at = switch stage {
        case .preparing, .signing, .cosigning: 0
        case .sending: 1
        case .landing: 2
        }
        let last = switch verb {
        case .send: String(localized: "Arrived")
        case .sweep: String(localized: "Swept")
        default: String(localized: "Swapped")
        }
        let words = [String(localized: "Signed"), String(localized: "Sent"), last]
        return words.enumerated().map { n, w in
            MoveStageTrack.Segment(id: n, word: w, state: n < at ? .done : n == at ? .now : .next)
        }
    }

    /// **READY LEADS WITH WHAT CHANGES (prd §1917).** Home's rows for what
    /// you hold: the token that leaves, less, with what is left after; on a
    /// swap the token that comes back, more, in the confirm ink. Dollars
    /// where there is a price, the token's own figure where there is none.
    /// One line of a move only: a batch's lines are its facts.
    @ViewBuilder private var changeRows: some View {
        if verb == .send || verb == .swap, items.isEmpty, let with, let units, units != "0" {
            let minus = "\u{2212}"
            let sold = with.price.map { Self.money(Op.dollars(units, decimals: with.token.decimals, price: $0)) }
                ?? Self.figure(units, decimals: with.token.decimals) + " " + with.token.symbol
            let after = with.price.map { Self.money(Op.dollars(Op.difference(left(with), units), decimals: with.token.decimals, price: $0)) }
            TokenRowLabel(symbol: with.token.symbol,
                          line: [network.name, after.map { String(localized: "\($0) after") }].compactMap { $0 }.joined(separator: " · "),
                          figure: minus + sold)
                .accessibilityElement(children: .combine)
            if verb == .swap, let buy, let shown = shownBack {
                let back = shown.units
                let token = crossBuy ?? buy.token
                let held = heldBy[buyHome.chainId]?.first { $0.token == token }
                let got = held?.price.map { Self.money(Op.dollars(back, decimals: token.decimals, price: $0)) }
                    ?? Self.figure(back, decimals: token.decimals) + " " + token.symbol
                let then = held.flatMap { h in h.price.map { Self.money(Op.dollars(Op.sum(h.units, back), decimals: token.decimals, price: $0)) } }
                TokenRowLabel(symbol: token.symbol,
                              line: [buyHome.name, then.map { String(localized: "\($0) after") }].compactMap { $0 }.joined(separator: " · "),
                              figure: "+" + got, figureInk: shown.held ? DS.textTertiary : DS.confirmInk)
                    .accessibilityElement(children: .combine)
            }
        }
    }

    /// **EVERY STEP ANSWERED, NOTHING OPEN (prd §1914):** the deck's body
    /// is the receipt. Send, Swap and Sweep, never a limit order (its line
    /// stands under the sentence).
    /// The verbs whose receipt is the deck's (prd §1914): the ledger never
    /// stands under their sentence, ready or not.
    private var deckHoldsReceipt: Bool {
        receipt == nil && !limiting && (verb == .send || verb == .swap || verb == .sweep || verb == .buy || verb == .deposit)
    }

    private var deckReady: Bool {
        receipt == nil && stage == nil && deckOpen == nil && focus != .amount && !limiting
            && (verb == .send || verb == .swap || verb == .sweep || verb == .buy || verb == .deposit) && missingRow == nil
    }

    /// **THE WORD A ROW'S STEP TAKES (prd §1898 item 1, §1900 item 2).** A
    /// network and its token are one step: From, To, Pay with.
    private func deckWord(_ which: Blank) -> String {
        switch (verb, which) {
        // **SEND'S NETWORK AND TOKEN ARE ONE STEP, WITH (prd §1909, user,
        // 2026-11-19: "from shows up at two different times", "the token
        // can be With", "should we merge from and with so its always in
        // same list together … less taps"):** one list, every network's
        // tokens under its title (`lookIn`), one pick for both.
        // **TOKEN, NOT WITH (prd §1913, user, 2026-11-19: "Would 'Token' be
        // more clear?"):** the step names what is picked.
        case (.send, .from), (.send, .network), (.send, .with): String(localized: "From")
        // **TOKEN ⇄ TOKEN (prd §1914, user, 2026-11-19: "make token from and
        // for", "have the word twice"):** a swap's two sides are both a
        // token, the flip between them; the sentence says which is which
        // ("of ETH for USDC"). The steps fold by `deckKey`, not the word.
        // **FROM AND TO (prd §2073, user, 2026-12-05: "we can't have pay
        // and get that isn't how a user thinks about it need to make it
        // from and to"):** each side names where the money goes, as Send's
        // lines do; "Token" twice read as one row said again.
        case (.swap, .network), (.swap, .with): String(localized: "From")
        case (.swap, .destination), (.swap, .buy): String(localized: "To")
        case (.buy, .network), (.buy, .with): String(localized: "Pay with")
        // Each its own word on the receipt (walked 2026-11-21: both lines
        // said "Merchant"); `deckKey` still folds them into one step.
        case (.buy, .group): String(localized: "Category")
        case (.buy, .merchant): String(localized: "Merchant")
        case (.sweep, .under): String(localized: "Under")
        default: Self.rowName(which, verb: verb)
        }
    }

    /// What folds rows into one step: the word, but a swap's two sides keep
    /// their own step under one word (prd §1914).
    private func deckKey(_ which: Blank) -> String {
        switch (verb, which) {
        case (.swap, .network), (.swap, .with): "from"
        case (.swap, .destination), (.swap, .buy): "for"
        case (.buy, .group), (.buy, .merchant): "merchant"
        default: deckWord(which)
        }
    }

    /// **THE STEPS (prd §1897 item 2).** Read off the rows the sentence
    /// reports, folded by their step's word; a step opens its first row still
    /// to be picked, else its last. The verb's kinds lead where it has two.
    private var deckSteps: [MoveDeckStep] {
        guard receipt == nil else { return [] }
        let rows = choiceRowList
        let current: Blank? = focus == .amount ? .amount : deckOpen
        var order: [String] = []
        var members: [String: [LedgerRow]] = [:]
        for r in rows {
            guard let b = r.opens else { continue }
            let w = deckKey(b)
            if members[w] == nil { order.append(w) }
            members[w, default: []].append(r)
        }
        // **THE RULINGS' ORDER (prd §1897 item 2):** Buy's tokens read Token ·
        // Amount (its network folded into Token, prd §1910), its gift cards
        // Merchant · Amount · Pay with.
        let preferred: [String] = switch verb {
        case .deposit: [String(localized: "Token"), String(localized: "Amount")]
        case .buy: [String(localized: "Merchant"), String(localized: "Amount"), String(localized: "Pay with")]
        default: []
        }
        if !preferred.isEmpty {
            order.sort { (preferred.firstIndex(of: $0) ?? preferred.count) < (preferred.firstIndex(of: $1) ?? preferred.count) }
        }
        var steps: [MoveDeckStep] = []
        for w in order {
            let group = members[w] ?? []
            let target = group.first { $0.value == Self.unpicked }?.opens ?? group.last?.opens
            let on = group.contains { $0.opens != nil && $0.opens == current }
            let answered = !group.isEmpty && group.allSatisfy { $0.value != Self.unpicked }
            let word = group.first?.opens.map(deckWord) ?? w
            steps.append(MoveDeckStep(id: "step\(w)", word: word, on: on, answered: answered) {
                if on {
                    withAnimation(DS.Motion.standard) { open = nil }
                    focus = nil
                    return
                }
                guard var which = target else { return }
                if which == .destination, !networkPicked { which = .network }
                // **AMOUNT ALWAYS RAISES THE KEYS (user, 2026-11-19: "clicking
                // amount on send doesn't always pull up the keypad").** With
                // no token yet it opened From instead; dollars typed first
                // stay and become the token's units once one is picked.
                tapBlank(which)
            })
        }
        return steps
    }

    /// A kind's glyph: Gift cards wear a card ("they aren't always bought as
    /// gifts"), prd §1897 item 5.
    static func kindGlyph(_ v: Verb) -> String {
        switch v {
        case .buy: "creditcard"
        case .deposit: "circle.circle"
        case .sweep: "wind"
        default: "arrow.left.arrow.right"
        }
    }

    /// Add another can keep this line (prd §1900 item 7).
    private var canAddAnother: Bool {
        (verb == .send || verb == .swap) && !nothingToMove && !limiting && !tagConverts && !tagCrosses
            && crossTo == nil && stage == nil && receipt == nil && missingRow == nil && peerHandoff == nil
    }

    /// **ADD ANOTHER IS THE DECK'S FIRST ROW AT READY (prd §1900 item 7).**
    private var addAnotherRow: some View {
        Button { add() } label: {
            MoveDeckRowLabel(name: String(localized: "Add another"), nameInk: DS.textSecondary) {
                Image(systemName: "plus").dsGlyph(.body, weight: .medium).foregroundStyle(DS.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(RowPress())
        .padding(.top, DS.Space.s1)
        .accessibilityHint(Text("Keeps this in the transaction and starts the next one"))
    }

    /// The hero's figure: what is typed, in the unit it is typed in; "$0"
    /// before a digit, grey.
    private func heroFigure(_ with: Tokens.Held) -> String {
        if amount.isEmpty { return amountInDollars ? "$0" : "0 \(with.token.symbol)" }
        let shown = Self.grouped(amount)
        return amountInDollars ? "$" + shown : shown + " " + with.token.symbol
    }

    /// A typed figure with its thousands grouped, as typed otherwise: the
    /// point and every place after it kept ("20,999.5").
    static func grouped(_ typed: String) -> String {
        let parts = typed.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard let whole = Int(parts[0]) else { return typed }
        let head = whole.formatted(.number.grouping(.automatic))
        return parts.count > 1 ? head + "." + parts[1] : head
    }

    /// Every unit of the token, in its units: dollars round, and could land a
    /// cent over what is there (prd §1586). The keys go away and the next
    /// step opens, as a sum on the keys did.
    private func useAll(_ with: Tokens.Held) {
        withAnimation(DS.Motion.standard) {
            inDollars = false
            shareBinding(with).wrappedValue = 100
        }
        DSHaptic.snap()
        focus = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            advance()
        }
    }

    /// **THE FACTS (prd §1897 item 1).** On the page under the sentence: each
    /// line of a batch (prd §1899 item 3), the line under the move (the
    /// ledger, a warning, a receipt's facts), and who carries it.
    /// **THE FACTS ARE THE PLATE'S (prd §1929, amending §1897 item 1):** a
    /// warning, a ledger, who carries it, over what the deck shows, as the
    /// private sentences' receipts (§1927); never between the sentence and
    /// the plate, where the plate's edge cut "Paste an address" in half.
    private func factsOver<Body: View>(@ViewBuilder _ body: () -> Body) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                deckFacts.padding(.bottom, DS.Space.s2)
                body()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, MoveDeck.listClearance)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }

    private var deckFacts: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            // The unit line is the keys' own, in the deck (prd §1916); "That
            // is" said its figure again (user, 2026-11-19).
            keptFacts
            // A warning and a credit stand where the chips' words do, as
            // the receipt's other notes (prd §1932).
            // At the facts' own edge since the bubbles (4.0): the old words
            // column stood "This works once you leave the demo." a third of
            // the way into the receipt (walked 2026-12-10).
            Group {
                line
                credits
            }
            // On the paper its lines stand `outset` in; with no paper (Buy
            // by card) the facts stand at the edge, and so does this.
            .padding(.horizontal, paperOn ? DSBubble.outset : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// **EACH LINE OF A BATCH IS A FACT (prd §1899 item 3, §1900 item 7).** Who
    /// or what, and how much; a tap opens the line to change it, and a line
    /// after the first has its ×.
    @ViewBuilder private var keptFacts: some View {
        let order = lineOrder
        if order.count > 1 {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(order.enumerated()), id: \.element) { n, line in
                    keptFact(line, first: n == 0)
                }
            }
        }
    }

    @ViewBuilder private func keptFact(_ line: SellLine, first: Bool) -> some View {
        let parts: (name: String, value: String, open: () -> Void)? = {
            switch line {
            case .kept(let id):
                if let p = keptSends.first(where: { $0.id == id }) {
                    return (p.toName ?? AddressTail.short(p.to),
                            Self.figure(p.amount, decimals: p.token.decimals) + " " + p.token.symbol,
                            { reopen(id, .amount) })
                }
                if let s = keptSwaps.first(where: { $0.id == id }) {
                    return (s.sell.symbol, Self.figure(s.amount, decimals: s.sell.decimals) + " " + s.sell.symbol,
                            { reopen(id, .amount) })
                }
                return nil
            case .current:
                let name = verb == .send ? (resolved?.name ?? (to.isEmpty ? String(localized: "This one") : to))
                                         : (with?.token.symbol ?? String(localized: "This one"))
                let value = amount.isEmpty ? "" : (amountInDollars ? "$" + amount : amount + " " + (with?.token.symbol ?? ""))
                return (name, value, { tapBlank(.amount) })
            }
        }()
        if let parts {
            HStack(spacing: DS.Space.s2) {
                Button {
                    parts.open()
                    DSHaptic.selection()
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                        Text(verbatim: parts.name).dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
                        Spacer(minLength: DS.Space.s2)
                        Text(verbatim: parts.value).dsText(.body20).foregroundStyle(DS.textPrimary).monospacedDigit().lineLimit(1)
                    }
                    .frame(minHeight: Self.factHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                if !first {
                    Button {
                        switch line {
                        case .kept(let id): remove(id)
                        case .current: dropCurrentLine()
                        }
                        DSHaptic.selection()
                    } label: {
                        Image(systemName: "xmark").dsGlyph(.caption, weight: .semibold)
                            .foregroundStyle(DS.textSecondary)
                            .frame(width: DS.Hit.min, height: DS.Hit.min, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressSpring())
                    .disabled(stage != nil)
                    .accessibilityLabel(Text("Remove"))
                }
            }
        }
    }

    /// Who carries the move, as a fact (prd §1897 item 8: "Powered by
    /// Bitrefill" became "Sold by · Bitrefill").
    @ViewBuilder private var credits: some View {
        if receipt == nil, !nothingToMove {
            // A limit order's Through is a fact of its receipt (`limitLedger`):
            // in this indented column its word wrapped, "Throu / gh".
            if shownPreview?.signerSigns == true, !readyListed {
                MoveFactRow(name: String(localized: "Your co-signer signs this too"), indented: false)
            }
        }
        // An order still waiting can be withdrawn here (prd §1673 item 7).
        if receipt != nil, let order = orderShown, order.state == .open {
            Button { cancelOrder(order) } label: {
                Text(verbatim: stage == nil ? String(localized: "Cancel order") : footVerb)
                    .dsText(.body20)
                    .foregroundStyle(stage == nil ? DS.destructiveInk : DS.textSecondary)
                    .frame(minHeight: DS.Hit.min, alignment: .leading)
            }
            .buttonStyle(RowPress())
            .disabled(stage != nil)
        }
    }

    /// The chevron: a list or the keys close first, then Receive's page or
    /// the cost's list, then the menu.
    private func deckBack() {
        if costShown { details = false; return }
        // **BACK IS THE MENU (prd §1911, user, 2026-11-19: "when i tap the
        // chevron to go back, i think i am going back to the move menu,
        // instead it goes back through the titles on the tray. i don't think
        // it should"; retiring "back walks the steps").** The steps are
        // tapped by name; the chevron leaves the verb, whatever step is on.
        open = nil
        focus = nil
        backToMenu()
    }

    /// The act's words while it waits to be held (prd §1897 item 7).
    private var holdWords: String {
        if limiting { return String(localized: "Hold to place") }
        if verb == .deposit || verb == .buy { return String(localized: "Hold to buy") }
        let word = footVerb
        return String(localized: "Hold to \(word.prefix(1).lowercased() + word.dropFirst())")
    }

    /// **THE FOOT'S ONE WORD (prd §1897 item 7).** Held to act; Done while a
    /// figure is not yet a move; the step still to choose; the stage the act
    /// is in.
    @ViewBuilder private var footWord: some View {
        if receipt != nil {
            MoveFootWord(word: String(localized: "Done")) { foldIntoActivity() }
        } else if stage != nil {
            MoveFootWord(word: footVerb, ink: DS.textSecondary,
                         glyph: stage == .signing && !faceIDPassed ? "faceid" : nil)
                .animation(DS.Motion.standard, value: footVerb)
        } else if verb == .receive {
            if !receiveList {
                if !fresh && networkPicked {
                    MoveFootWord(word: footVerb) { copy() }
                } else {
                    MoveFootWord(word: String(localized: "Choose a network"), asks: true) {
                        withAnimation(DS.Motion.standard) { open = .elsewhere }
                    }
                }
            }
        } else if verb == .deposit, footAsk == nil {
            MoveHoldWord(word: holdWords, enabled: depositSeller != nil,
                         hint: depositSeller.map { Text("Opens \($0.name)'s page") } ?? Text("Choose a token first")) {
                deposit()
            }
        } else if nothingToMove {
            MoveFootWord(word: title(.receive)) { pickVerb(.receive) }
        } else if let words = overWords {
            // **THE FOOT NAMES WHAT IS MISSING (prd §1917):** never a dead
            // grey act; how much is over, in amber, and Use all on the row
            // over it.
            MoveFootWord(word: words, ink: DS.attentionInk)
        } else if typingNotReady, !amountAboveZero {
            // **NO NEXT AT NOTHING (2026-12-05 walk, §83's dead control):**
            // at $0 Next is grey and does nothing until a figure is typed.
            MoveFootWord(word: String(localized: "Next"), ink: DS.textTertiary)
        } else if typingNotReady {
            MoveFootWord(word: String(localized: "Next")) {
                focus = nil
                // The next step still to answer opens (prd §1782): Done never
                // leaves the deck blank.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(280))
                    advance()
                }
            }
        } else if let peer = peerHandoff {
            MoveFootWord(word: String(localized: "Next")) { pickPeer(peer.app, peer.handle, amount: peerDollars) }
        } else if let ask = footAsk {
            MoveFootWord(word: missingWords(ask), asks: true) {
                tapBlank(ask == .amount && with == nil && (verb == .send || verb == .swap) ? .with : ask)
            }
            .animation(DS.Motion.standard, value: ask)
        } else {
            // The act waits while a list is open (prd §1932): the choice
            // being made is the page's, and the act is the step after it.
            MoveHoldWord(word: holdWords,
                         ink: warned ? (leadWarning?.red == true ? DS.destructiveInk : DS.attentionInk) : DS.moveInk,
                         enabled: footOn && deckOpen == nil) {
                focus = nil
                sign()
            }
            // **THE HOLD IS THE SECOND STEP (prd §2058):** "Hold to swap
            // anyway" signs when held. A warning that lands mid-hold is a new
            // word, so the hold starts again and is never signed past unread.
            .id(holdWords + (leadWarning.map(warningLine) ?? ""))
        }
    }

    /// **THE SENTENCE STANDS OVER THE BUTTON (prd §1794, user, asked whether
    /// it should be on the bottom: "Yes, bottom").** It is what is read
    /// before the press, and it grows upward into empty space: the rows
    /// above never move as it gains words. A receipt and an arrival keep
    /// their sentence at the top, where there is nothing else to read.
    private var sentenceLow: Bool { receipt == nil && !fresh }

    /// A figure is being typed and the move is not whole yet (a row still
    /// asks, a quote is out, the figure is over what you have): the foot
    /// shows Done. Whole, the act itself stands there (prd §1896).
    /// A figure above zero is typed.
    private var amountAboveZero: Bool {
        (Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) ?? 0) > 0
    }

    private var typingNotReady: Bool { focus == .amount && (!footOn || missingRow != nil || limiting) }

    /// The act's card, and Add's square beside it (prd §1755).
    static let actHeight: CGFloat = 76

    /// **THE ACT IS A WORD, NOT A SLAB (prd §1897 item 7, retiring §1755's
    /// pink card).** The foot's one word at its trailing edge, in its ink (the
    /// pick's, Aztec's, or white for Done); grey when it cannot act. Every
    /// sentence Move mounts draws its foot through it.
    static func actCard(_ word: String, on: Bool, fill: Color = DS.moveInk, ink: Color = .white, faceID: Bool = false,
                        figure: String? = nil, done: Bool = false) -> some View {
        let wordInk: Color = !on ? DS.textTertiary : (fill == DS.fillStrong ? DS.textPrimary : fill)
        return HStack(spacing: DS.Space.s2) {
            Spacer(minLength: 0)
            if done {
                Image(systemName: "checkmark").dsGlyph(.title, weight: .bold)
                    .foregroundStyle(wordInk)
                    .symbolEffect(.bounce, options: .nonRepeating)
                    .accessibilityHidden(true)
            } else if faceID {
                Image(systemName: "faceid").dsGlyph(.title, weight: .semibold)
                    .foregroundStyle(wordInk)
                    .accessibilityHidden(true)
            }
            Text(verbatim: word)
                .dsText(MoveDeck.footRung)
                .contentTransition(.interpolate)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(wordInk)
        }
        .frame(maxWidth: .infinity, minHeight: DS.Hit.min)
        .contentShape(Rectangle())
    }

    private func actCard(_ word: String, on: Bool, fill: Color = DS.moveInk, faceID: Bool = false, figure: String? = nil) -> some View {
        Self.actCard(word, on: on, fill: fill, faceID: faceID, figure: figure)
    }

    /// How far above the foot its ground fades in.
    static let footFade: CGFloat = 32

    /// Read, nothing anywhere, and nothing under way: the foot has no act
    /// to draw (prd §1518). A move landing keeps its foot.
    private var nothingToMove: Bool {
        verb != .receive && verb != .deposit && emptyEverywhere && stage == nil && all.isEmpty
    }

    private var footOn: Bool {
        if limiting { return stage == nil && limitDraft != nil && !over }
        if verb == .buy { return stage == nil && buyReady }
        if verb == .sweep {
            return stage == nil && !sweepPricing && !sweepItems.isEmpty && failNote == nil && sweepFeeNote == nil
        }
        // A transaction the simulation refuses dims its verb (prd §1509).
        return verb == .receive || (stage == nil && !all.isEmpty && failNote == nil)
    }

    private var footVerb: String {
        switch stage {
        case .preparing: return String(localized: "Preparing…")
        // Passed at the tap (prd §1687), Face ID is not asked for again.
        case .signing: return faceIDPassed ? String(localized: "Preparing…") : String(localized: "Confirm with Face ID")
        case .cosigning: return String(localized: "Waiting for your co-signer…")
        case .sending: return String(localized: "Sending…")
        case .landing:
            if delivering { return String(localized: "Waiting for Bitrefill…") }
            return toppingUp ? String(localized: "Waiting for USDC on Base…") : String(localized: "Waiting for \(network.name)…")
        case nil: break
        }
        if verb == .receive { return String(localized: "Copy address") }
        if verb == .deposit {
            // The act opens the seller's page, and says so (prd §1799).
            return depositSeller.map { String(localized: "Continue with \($0.name)") } ?? String(localized: "Buy")
        }
        if verb == .buy { return String(localized: "Spend") }
        if verb == .sweep {
            return sweepItems.count < 2 ? String(localized: "Sweep") : String(localized: "Sweep all \(sweepItems.count)")
        }
        if limiting { return String(localized: "Place order") }
        // A warning makes it a second tap (prd §1509 item 2).
        if warned { return verb == .swap ? String(localized: "Swap anyway") : String(localized: "Send anyway") }
        // A tag paid from another token is one send to the person, whatever
        // it takes to make (prd §1768).
        if tagConverts || tagCrosses { return title(.send) }
        let batch = all
        let swaps = batch.filter { if case .swap = $0 { true } else { false } }.count
        let kind: Verb? = swaps == batch.count ? .swap : swaps == 0 ? .send : nil
        switch batch.count {
        case 0, 1: return title(verb)
        case 2:
            switch kind {
            case .swap: return String(localized: "Swap both")
            case .send: return String(localized: "Send both")
            default: return String(localized: "Sign both")
            }
        default:
            switch kind {
            case .swap: return String(localized: "Swap all \(batch.count)")
            case .send: return String(localized: "Send all \(batch.count)")
            default: return String(localized: "Sign all \(batch.count)")
            }
        }
    }

    private func shareBinding(_ h: Tokens.Held) -> Binding<Int> {
        Binding(
            get: {
                let have = left(h)
                guard let u = units, have != "0" else { return 0 }
                if Op.atMost(have, u) { return 100 }
                let a = Double(Op.display(u, decimals: h.token.decimals, places: min(h.token.decimals, 12))) ?? 0
                let b = Double(Op.display(have, decimals: h.token.decimals, places: min(h.token.decimals, 12))) ?? 1
                return b > 0 ? min(100, Int((a / b * 100).rounded())) : 0
            },
            set: { p in
                let part = Op.share(left(h), percent: p)
                if inDollars, let price = h.price {
                    amount = p == 0 ? "" : String(format: "%.2f", Op.dollars(part, decimals: h.token.decimals, price: price))
                } else {
                    // Every place at 100% (all of it, exactly); short of
                    // that, as many as the sentence can carry — a 20-digit
                    // figure is a clause wider than the line (§1466).
                    amount = p == 0 ? "" : Op.display(part, decimals: h.token.decimals,
                                                      places: p == 100 ? h.token.decimals : min(h.token.decimals, 8))
                }
            })
    }

    // MARK: - Acts

    /// What the sentence still needs before Add can keep it.
    private var missing: String? {
        if verb == .buy, let why = buyMissing { return why }
        if !networkPicked && with == nil { return String(localized: "Pick a token first") }
        if with == nil { return String(localized: "Pick a token to spend") }
        if amount.isEmpty || units == "0" { return String(localized: "Type an amount first") }
        if over { return String(localized: "More than you have") }
        switch verb {
        case .swap:
            if buy == nil { return String(localized: "Pick what you want") }
            if let quoteNote { return quoteNote }
            if quote == nil { return String(localized: "Waiting for the price") }
        case .send:
            if resolved == nil { return String(localized: "Pick an address") }
        case .receive, .buy, .sweep, .deposit, .lend:
            break
        }
        return nil
    }

    private func add() {
        if limiting {
            say(String(localized: "An order goes alone"))
            return
        }
        if tagConverts || tagCrosses {
            say(tagCrosses ? String(localized: "A tag paid from another network goes alone")
                           : String(localized: "A tag paid from another token goes alone"))
            return
        }
        guard let item = pendingItem else {
            #if DEBUG
            NSLog("moveAdd: missing=%@", missing ?? "-")
            #endif
            if let missing { say(missing) }
            // And opens the row it needs (prd §1872): Add before the line is
            // whole leads to what is missing.
            if let row = missingRow { tapBlank(row) }
            DSHaptic.selection()
            return
        }
        if let first = items.first, first.network != item.network {
            say(String(localized: "One transaction sends on one network"), failure: true)
            return
        }
        // A swap to another network is its transaction alone (prd §1555): the
        // Wallet shows that transaction as the one crossing.
        func crosses(_ i: Chain.Item) -> Bool { if case .swap(let s) = i { return s.crosses } else { return false } }
        if !items.isEmpty, crosses(item) || items.contains(where: crosses) {
            say(String(localized: "A swap to another network goes alone"), failure: true)
            return
        }
        withAnimation(DS.Motion.standard) {
            // **A LIKE SWAP IS ONE SWAP (prd §1494, user: "i made two swaps
            // both eth, which shouldn't show as two").** The same token for
            // the same token adds to the line already kept: one clause, one
            // swap signed. Its quote is the two summed for the sentence;
            // the pools are asked afresh for the whole at signing.
            if case .swap(let new) = item, let at = items.firstIndex(where: {
                if case .swap(let s) = $0 { return s.sell == new.sell && s.buy == new.buy }
                return false
            }), case .swap(let old) = items[at] {
                items[at] = .swap(Self.folded(old, new))
            } else {
                items.insert(item, at: min(slot, items.count))
            }
            slot = items.count
        }
        spendZkMoney([item])
        DSHaptic.tap()
        // **NOTHING IS PICKED FOR THE NEXT LINE (prd §1797, user: "oh my god
        // look what happened when i clicked add another").** It keeps what
        // every line shares (the network, a swap's To side) and starts
        // with no token, no amount and nobody to send to.
        amount = ""
        quote = nil
        with = nil
        if verb == .send {
            to = ""
            resolved = nil
        }
        focus = nil
    }

    /// Two swaps of one token for one token as one: the amounts summed,
    /// the quote's figures summed for the sentence, no calls (signing asks
    /// the pools for the whole amount, `Chain.transact`).
    static func folded(_ a: Chain.Swap, _ b: Chain.Swap) -> Chain.Swap {
        let q = YourAccountSwap.Quote(sellAmount: Op.sum(a.quote.sellAmount, b.quote.sellAmount),
                                      buyAmount: Op.sum(a.quote.buyAmount, b.quote.buyAmount),
                                      minimumBuy: Op.sum(a.quote.minimumBuy, b.quote.minimumBuy),
                                      route: a.quote.route ?? b.quote.route, calls: [], wrap: a.quote.wrap)
        return Chain.Swap(id: a.id, network: a.network, sell: a.sell, buy: a.buy,
                          amount: Op.sum(a.amount, b.amount), quote: q, to: a.to)
    }

    /// "8 requests, slowest 0.6s, 3.1s in all": a read's round trips, and
    /// their sum beside the wall clock says whether they ran one by one.
    static func tripWords(_ log: IngestSupport.TripLog) -> String {
        let trips = log.read.trips
        guard !trips.isEmpty else { return "no requests" }
        let slowest = trips.map(\.seconds).max() ?? 0
        let sum = trips.map(\.seconds).reduce(0, +)
        return String(format: "%d requests, slowest %.1fs, %.1fs in all", trips.count, slowest, sum)
    }

    /// Whether this send began the capsule's run, and whether it has gone
    /// behind its sheet (prd §2007).
    @MainActor private final class AwayMark {
        var began = false
        var went = false
        var wentAt: Date?

        /// The tray has finished closing. The co-signer's sheet rises over
        /// whatever is on screen (`SignerRequestSheet.present`), and UIKit
        /// presents nothing over a sheet still on its way down (prd §2057).
        func settled() async {
            guard let wentAt else { return }
            let left = 0.8 - Date().timeIntervalSince(wentAt)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
        }
    }

    /// What the slip says is moving, read off what is being signed. The
    /// page's own draft is empty while it signs, so every slip said only
    /// "Swap" or "Send" (2026-12-15).
    static func stepSubject(_ batch: [Chain.Item], sweeping: Bool, on net: Op.Network) -> StepSubject {
        func unique(_ words: [String]) -> String {
            var seen = Set<String>()
            return words.filter { seen.insert($0).inserted }.formatted(.list(type: .and))
        }
        var sold: [String] = [], bought: [String] = [], paid: [String] = [], to: [String] = []
        for item in batch {
            switch item {
            case .send(let p):
                paid.append(figure(p.amount, decimals: p.token.decimals) + " " + p.token.symbol)
                to.append(p.toName ?? YourAccount.short(p.to))
            case .swap(let s):
                sold.append(s.sell.symbol)
                bought.append(s.buy.symbol)
            }
        }
        var subject = StepSubject(name: String(localized: "Sweep"), network: networkMark(net), networkName: net.name)
        if sweeping { return subject }
        if !sold.isEmpty {
            subject.name = unique(sold) + " → " + unique(bought)
        } else {
            subject.name = unique(to)
            subject.amount = "−" + paid.formatted(.list(type: .and))
        }
        return subject
    }

    private func sign() {
        guard stage == nil else { return }
        // A price places a CoW order (prd §1673); Now swaps (prd §1683).
        if limiting { placeOrder(); return }
        // The demo's account signs nothing (§1475): it says so, as every demo act does.
        if YourAccountDemo.isDemo(account) { say(YourAccountDemo.actsLater); return }
        if verb == .buy { buyNow(); return }
        // Sweep signs its own swaps, and leaves the lines Add kept (prd §1537).
        let sweeping = verb == .sweep
        let batch = signing
        guard !batch.isEmpty else { return }
        let reason = sweeping ? sweepFaceIDWords(batch) : faceIDWords(batch)
        let net = network
        let roundUp = roundUpStep
        let carries = roundUpCarries
        let moveTarget = RoundUpsPot.targetWords
        // The dollars this takes from the account itself, beside which
        // Round-ups' move finds Across's fee.
        let dollar = Op.dollar(on: net)
        let dollarsLeaving = batch.reduce("0") { sum, item in
            switch item {
            case .send(let p): p.token == dollar ? Op.sum(sum, p.amount) : sum
            case .swap(let s): s.sell == dollar ? Op.sum(sum, s.amount) : sum
            }
        }
        // What leaves for somebody else, with the fee: Home's figure drops
        // by it as the send lands (`OwnSendPending`). A send to an address
        // of yours stays in the balance and is not counted.
        let yours = Set(WalletStore.shared.addresses.map { $0.address.lowercased() })
        let leavingUSD: Double = batch.reduce(0) { sum, item in
            guard case .send(let p) = item, !YourAccountDemo.isYours(p.to), !yours.contains(p.to.lowercased()),
                  let price = heldBy[p.network.chainId]?.first(where: { $0.token == p.token })?.price else { return sum }
            return sum + Op.dollars(p.amount, decimals: p.token.decimals, price: price)
        }
        let leavingFeeUSD = networkFeeUSD ?? 0
        // Home's balance at the tap, which the send is measured from (item 6).
        let homeAtTap = OwnSendPendingStore.shared.balanceAtTap
        stage = .preparing
        clock = MoveClock()
        let tripLog = IngestSupport.TripLog()
        trips = tripLog
        // **BEHIND ITS SHEET ONCE THE LAST SIGNATURE IS IN (prd §2007; user,
        // 2026-11-27, of Swap: "user has to wait on the sheet once they have
        // signed").** As Earn's and every private move's (§2003): from
        // Sending on, nobody is asked anything, so the tray closes and the
        // shell's capsule says the rest, the toast the end. A failure turns
        // the capsule amber, and its tap opens Move on this sentence again.
        let steps = PrivateSendSteps.shared
        let swaps = batch.contains { if case .swap = $0 { true } else { false } }
        let away = AwayMark()
        let tapped = Date()
        // The sentence as held, for the capsule's failure to open again: read
        // now, while this view stands.
        let heldDraft = keptDraft
        let awaySubject = Self.stepSubject(batch, sweeping: sweeping, on: net)
        let awayWords: (running: String, done: String) = sweeping
            ? (String(localized: "Sweeping on \(net.name)"), String(localized: "Swept on \(net.name)"))
            : swaps ? (String(localized: "Swapping on \(net.name)"), String(localized: "Swapped on \(net.name)"))
            : (String(localized: "Sending on \(net.name)"), String(localized: "Sent on \(net.name)"))
        if inTray, steps.run?.isRunning != true {
            steps.forget(.move)
            steps.begin(.move, plan: .init(steps: [.checking, .signing,
                                                   .init(key: .sent, running: awayWords.running, done: awayWords.done)]),
                        swap: swaps && !sweeping)
            away.began = true
        }
        // **FACE ID AT THE TAP (prd §1687, user: "the preparing stage is
        // where it lags").** Asked now, beside the reads; the operation's
        // signature takes what it passed. Turned down, the send stops at once.
        // The prompt names everything this one Face ID signs: Round-ups'
        // own move rides on it (security review 2026-12-18).
        let unlock = YourAccountKey.unlockAhead(reason: roundUp?.moves == true
            ? String(localized: "\(reason), and move Round-ups to Privacy Pools") : reason)
        let thisSend = UUID()
        faceIDSend = thisSend
        faceIDPassed = false
        // **BEHIND ITS SHEET ONCE FACE ID HAS PASSED (prd §2057, moving §2007's
        // close up from Sending; user, 2026-12-04, of "Preparing": "can we make
        // it so that happens in the background and user gets a toast").** Face
        // ID is asked at the tap (§1687), so past it the reads, the signature
        // and the send ask nobody: the tray closes there and the capsule says
        // Checking, Signing, Sent. A send your co-signer signs too raises
        // their sheet over wherever you are by then, once the tray is down
        // (`AwayMark.settled`).
        let goAway: @MainActor () -> Void = {
            guard away.began, !away.went, steps.sendAway(from: .move, landed: awayWords.done, subject: awaySubject) else { return }
            away.went = true
            away.wentAt = Date()
            chrome.moveTray = false
            PerfReadings.record("MoveClosed", ms: Date().timeIntervalSince(tapped) * 1000, note: net.name)
        }
        let work = Task {
            // Left mid-flight, it still lands and says so (`MoveKeepsGoing`).
            let keeps = MoveKeepsGoing("Move")
            defer { keeps.end() }
            // Done either way: a Face ID still up for a send that already
            // ended is taken down, and a passed one signs nothing more.
            defer {
                if faceIDSend == thisSend { faceIDPassed = false; faceIDSend = nil }
                unlock?.context.invalidate()
            }
            do {
                // The pool's minimum decides the move; unread this launch, it
                // is read before the send is written (prd §1690).
                var roundUp = roundUp
                if let r = roundUp, RoundUpsFirstMove.shared.crossing == nil, RoundUpsFirstMove.minimum == nil {
                    await Chain.deadline(RoundUpsPot.wait) { await PrivateMoneyStore.shared.readYield(including: .ethereum) } late: {}
                    roundUp = RoundUpsPot.step(change: r.change, owed: RoundUpsPot.owed, pot: RoundUpsPot.shownPot,
                                               moveAt: RoundUpsPot.moveAt(poolMinimum: RoundUpsFirstMove.minimum),
                                               joins: r.joins)
                }
                // **ROUND-UPS RIDE THIS OPERATION (prd §1690).** On Base, a
                // move that is due (Aave's withdrawal, then the Across deposit
                // into your private balance) and the change set aside; on
                // Ethereum or Robinhood, the change carried to Round-ups on
                // Base. One list, simulated with the send: one that does not
                // check out is dropped, never the send, and the change is
                // owed to the next one.
                var ride: RoundUpsPot.Calls = []
                var setAside = false
                var move: RoundUpsPot.Move?
                // A move that was said and did not happen says why.
                var stayed: String?
                if let roundUp {
                    if roundUp.moves, net.chainId == RoundUpsPot.home {
                        do {
                            let m = try await RoundUpsPot.moveInTime(account: account, adding: roundUp.joins ? roundUp.carry : "0",
                                                                     leaving: dollarsLeaving)
                            move = m
                            ride += m.calls
                            // The change went with it: nothing is left to set aside.
                            setAside = roundUp.joins
                        } catch {
                            stayed = RoundUpsPot.why(error)
                            NSLog("roundUps| move waits | %@", String(describing: error))
                        }
                    }
                    if carries, !setAside,
                       let calls = await Chain.deadline(RoundUpsPot.wait, { await RoundUpsPot.setAside(roundUp.carry, on: net, account: account) }, late: { nil }) {
                        ride += calls
                        setAside = true
                    }
                }
                // The operation is followed by its own id, so one still on its
                // way can be told landed or failed later (the review of
                // 2026-10-26, findings 2 and 3).
                let followed = Chain.Followed()
                let done = try await IngestSupport.$tripLog.withValue(tripLog) {
                    try await Chain.$following.withValue(followed) {
                        try await YourAccountKey.$ahead.withValue(unlock) {
                            try await Self.spend(batch, on: net, account: account, roundUp: nil, ride: ride, reason: reason,
                                                 said: { line in
                                                     // Behind its sheet, the shell's toast says it.
                                                     await MainActor.run { if away.went { chrome.flash(line) } else { say(line) } }
                                                 }) { s in
                                await MainActor.run {
                                    advance(to: s)
                                    guard away.began else { return }
                                    switch s {
                                    case .signing, .cosigning: steps.mark(.signing, from: away.went ? .move : nil)
                                    case .sending, .landing:
                                        steps.mark(.sent, from: away.went ? .move : nil)
                                        goAway()
                                    case .preparing: break
                                    }
                                }
                                if s == .cosigning { await away.settled() }
                            }
                        }
                    }
                }
                // **WHAT ROUND-UPS HOLDS, ONCE THE SEND HAS GONE.** Landed or
                // on its way, a ride counts as made (a pending one keeps its
                // note through `PrivatePending`); Round-ups is held to the
                // chain at its next read (`RoundUpsPot.healed`).
                var moved: String?
                // A first move's first half: on its way to Ethereum, not private yet.
                var crossed: String?
                var rodeAside = false
                if let roundUp {
                    let rode = done.rode && !ride.isEmpty
                    rodeAside = rode && setAside
                    switch done.sent.outcome {
                    case .landed, .pending:
                        let made = rode ? move : nil
                        let after = RoundUpsPot.after(roundUp, pot: RoundUpsPot.pot, setAside: rodeAside, moved: made?.moved)
                        RoundUpsPot.pot = after.pot
                        RoundUpsPot.owed = after.owed
                        // Where Round-ups came from (the Round-ups page): this
                        // send's change, less what a move took with it.
                        if move != nil, made == nil { stayed = String(localized: "It did not pass its check on Base") }
                        RoundUpsLedger.add(words: reason, change: RoundUpsPot.dollars(roundUp.change),
                                           to: roundUpsTo(batch).to, amount: roundUpsTo(batch).amount)
                        if let made, made.first == nil {
                            RoundUpsLedger.moved(leaving: RoundUpsPot.dollars(RoundUpsPot.sum(after.pot, after.owed)))
                        }
                        if rodeAside, net.chainId != RoundUpsPot.home { RoundUpsPot.carriedAt = Date() }
                        if let made {
                            if let first = made.first {
                                RoundUpsFirstMove.shared.began(first)
                                crossed = made.moved
                            } else {
                                moved = made.moved
                                RoundUpsPot.savedUnseen = made.moved
                            }
                            // The pool's minimum, read again for the next move's threshold.
                            Task { await PrivateMoneyStore.shared.readYield(including: .ethereum) }
                            Self.keepRoundUpsMove(made, outcome: done.sent.outcome, followed: followed, chainId: net.chainId,
                                                  account: account, context: context)
                        }
                    case .dryRun:
                        break
                    }
                    // **A SEND ON ANOTHER NETWORK MOVES IT TOO:** that same
                    // operation on Base, under this send's Face ID. Refused or
                    // unpaid for (no ETH on Base), Round-ups stays, earning,
                    // and the next send tries again.
                    if roundUp.moves, net.chainId != RoundUpsPot.home, case .landed = done.sent.outcome {
                        do {
                            // The tap's Face ID signs it too: one more hand on it (prd §1690).
                            let alone = try await YourAccountKey.$ahead.withValue(unlock?.again()) {
                                try await RoundUpsPot.moveAlone(account: account,
                                                                crossing: rodeAside ? roundUp.carry : "0",
                                                                reason: String(localized: "Move Round-ups to Privacy Pools"))
                            }
                            if case .dryRun = alone.sent.outcome {} else {
                                RoundUpsPot.pot = RoundUpsPot.after(RoundUpsPot.Step(change: "0", carry: "0", moves: true),
                                                                    pot: RoundUpsPot.pot, setAside: false, moved: alone.move.moved).pot
                                if let first = alone.move.first {
                                    RoundUpsFirstMove.shared.began(first)
                                    crossed = alone.move.moved
                                } else {
                                    RoundUpsLedger.moved(leaving: RoundUpsPot.dollars(RoundUpsPot.sum(RoundUpsPot.pot, RoundUpsPot.owed)))
                                    moved = alone.move.moved
                                    // The page stamps this one Saved too.
                                    RoundUpsPot.savedUnseen = alone.move.moved
                                }
                                Self.keepRoundUpsMove(alone.move, outcome: alone.sent.outcome, followed: alone.followed,
                                                      chainId: RoundUpsPot.home, account: account, context: context)
                            }
                        } catch {
                            stayed = RoundUpsPot.why(error)
                            NSLog("roundUps| move waits | %@", String(describing: error))
                        }
                    }
                    if moved != nil || crossed != nil { RoundUpsPot.stayed = nil } else if let stayed { RoundUpsPot.stayed = stayed }
                    SpendingReading.shared.rereadRoundUps()
                }
                let sent = done.sent
                stage = nil
                // The balance follows the move, not the next pass (2026-12-08).
                if case .landed = sent.outcome, !YourAccountDemo.isDemo(account) {
                    WalletIngest.readAgainAfterOwnMove(account: account)
                    // A swap or a sweep leaves only its fee (spec G, 2026-12-09).
                    OwnSendPendingStore.shared.sent(usd: leavingUSD + leavingFeeUSD, feeOnly: leavingUSD <= 0, before: homeAtTap)
                    // Said only if you left while it was on its way.
                    let kind: NotifyKind = verb == .swap ? .moveSwappedPublic : .moveSentPublic
                    let id = "public:" + thisSend.uuidString
                    let body = String(localized: "On \(net.name)")
                    Task { await Notifications.outcome(kind, id: id, place: String(localized: "Your account"), body: body) }
                }
                // **TAKEN, NOT YET SEEN (improve spec 2026-12-10, item 1):** kept
                // and followed by `PublicPending`, not by this view, and told
                // landed or failed when the chain says; never stamped Sent.
                if case .pending = sent.outcome, let id = followed.id, !YourAccountDemo.isDemo(account) {
                    let unseenStart = away.went ? steps.away?.started : steps.run?.started
                    PublicPending.shared.add(.init(id: id, chainId: net.chainId, account: account,
                                                   nonceKey: SafeABI.hex(followed.nonceKey), nonce: followed.nonce, at: Date(),
                                                   swap: verb == .swap || sweeping, usd: leavingUSD + leavingFeeUSD,
                                                   feeOnly: leavingUSD <= 0, before: homeAtTap,
                                                   started: away.began ? unseenStart : nil))
                }
                // The capsule's end, behind the sheet or in it.
                if away.began {
                    switch sent.outcome {
                    case .dryRun: if away.went { steps.clearAway() } else { steps.clear() }
                    case .pending: steps.unseen(String(localized: "Not seen yet · checking"), from: .move)
                    case .landed: steps.finish(from: .move)
                    }
                }
                let took = timed(sent.outcome)
                chrome.refreshRooms()
                // Landed or still on its way, the transaction is gone from the
                // page, so a second tap cannot pay it twice. The sentence
                // turns past tense in its place (§1438b): no toast.
                var made = Self.receipt(for: batch, done: done, on: net)
                if sweeping { made = Self.swept(made, count: batch.count) }
                // What Round-ups did, said on the receipt it rode (prd §1586, §1690).
                if case .landed = sent.outcome, let roundUp,
                   let said = Self.roundUpWords(roundUp, setAside: rodeAside, pot: RoundUpsPot.pot, target: moveTarget, moved: moved, crossed: crossed, stayed: stayed) {
                    made.detail = [made.detail, said].filter { !$0.isEmpty }.joined(separator: " · ")
                }
                // A first send to an address with no name offers one (prd §1586).
                if case .landed = sent.outcome, !sweeping { made.names = Self.unnamed(batch); made.tags = Self.unsavedTags(batch) }
                // TAC just bought can go private (prd §2069): the receipt's row,
                // or the toast where the tray has closed.
                if case .landed = sent.outcome, !sweeping, let tac = TacitAfterSwap.bought(batch, on: net) {
                    made.tac = tac
                    if away.went { TacitAfterSwap.offer(tac, after: MoveStepCapsule.lands + 0.4, in: chrome) }
                }
                // The swap Make private sent you on: its token can go private now.
                if let symbol = privateAfterSwap {
                    privateAfterSwap = nil
                    if case .landed = sent.outcome, !sweeping, made.tac == nil,
                       batch.contains(where: { if case .swap(let x) = $0 { x.buy.symbol.caseInsensitiveCompare(symbol) == .orderedSame } else { false } }) {
                        if let crossing = done.crossing, crossing.tx != nil {
                            // Still crossing: offered once it arrives (`watchCrossing`).
                            privateOnArrival = symbol
                        } else {
                            made.makePrivate = symbol
                            if away.went { Self.offerPrivate(symbol, after: MoveStepCapsule.lands + 0.4, account: account, in: chrome) }
                        }
                    }
                }
                if let took { made.detail = [made.detail, took].filter { !$0.isEmpty }.joined(separator: " · ") }
                // A token a swap just bought is spendable now, not when the
                // Wallet next reads the account (§1442l).
                // One still on its way is asked after too: it may land unseen.
                if sent.outcome != .dryRun {
                    for item in batch { if case .swap(let x) = item { Tokens.remember(x.buy, on: net) } }
                }
                if case .landed = sent.outcome { landedPulse &+= 1 }
                settleRequest(batch, outcome: sent.outcome)
                // Who Send sent to leads To next time (prd §1752): a send taken,
                // never a dry run, a sweep or the demo's.
                if verb == .send, !sweeping, sent.outcome != .dryRun, !YourAccountDemo.isDemo(account) {
                    RecentTo.remember(batch, account: account)
                    Again.remember(batch, account: account)
                    readRecentTo()
                    // Who each one-time address was for, so Activity names
                    // the person and not "zk.money" (prd §1767).
                    ZkMoney.notePaid(Self.paidTags(batch))
                }
                spendZkMoney(batch)
                withAnimation(DS.Motion.standard) {
                    if sweeping {
                        sweepItems = []
                        sweepPlan = nil
                        sweepLeftOut = []
                    } else {
                        items = []
                        slot = 0
                        amount = ""
                        quote = nil
                        whenPick = nil
                    }
                    receipt = made
                }
                if case .landed = sent.outcome {
                    DSHaptic.success()
                    chrome.rain(sources: ["Wallet"])
                }
                // A swap to another network: its arrival is read (prd §1555).
                if let crossing = done.crossing, crossing.tx != nil {
                    crossingSeconds = batch.lazy.compactMap { item -> Int? in
                        if case .swap(let x) = item { return x.quote.across?.seconds } else { return nil }
                    }.first
                    crossingReceipt = made.id
                    crossingWatch = crossing
                }
                // Not seen yet is followed for two minutes more, and the
                // receipt turns past tense by itself (prd §1586).
                if case .pending = sent.outcome, let id = followed.id {
                    let key = followed.nonceKey, nonce = followed.nonce, account = account
                    Task { @MainActor in
                        for _ in 0..<24 {
                            try? await Task.sleep(for: .seconds(5))
                            guard receipt?.id == made.id else { return }
                            let f = await Chain.followup(id: id, nonceKey: key, nonce: nonce, account: account, on: net)
                            // The store acts on what the chain said, once,
                            // whichever follow hears it first.
                            if f.receipt != nil {
                                PublicPending.shared.conclude(id: id, f.receipt == true ? .landed(tx: f.tx) : .failed, network: net.name)
                            }
                            if f.receipt == false {
                                withAnimation(DS.Motion.standard) {
                                    receipt?.detail = String(localized: "It reached \(net.name) and failed: nothing moved but the fee")
                                }
                                DSHaptic.failure()
                                return
                            }
                            // The nonce moving alone could be a revert: said as
                            // "can't tell", never as landed (§83).
                            if f.receipt == nil, f.nonceMoved == true {
                                withAnimation(DS.Motion.standard) {
                                    receipt?.detail = String(localized: "Went through · check your activity before sending again")
                                }
                                return
                            }
                            guard f.receipt == true else { continue }
                            var landed = Self.receipt(for: batch, done: Chain.Transacted(sent: .init(outcome: .landed(transaction: f.tx, rotated: false), network: net)), on: net)
                            if sweeping { landed = Self.swept(landed, count: batch.count) }
                            if !sweeping { landed.names = Self.unnamed(batch); landed.tags = Self.unsavedTags(batch) }
                            withAnimation(DS.Motion.standard) { receipt = landed }
                            // A swap to another network that landed late is watched to its arrival.
                            if var c = done.crossing, let tx = f.tx {
                                c.tx = tx
                                crossingSeconds = batch.lazy.compactMap { item -> Int? in
                                    if case .swap(let x) = item { return x.quote.across?.seconds } else { return nil }
                                }.first
                                crossingReceipt = landed.id
                                crossingWatch = c
                            }
                            DSHaptic.success()
                            chrome.rain(sources: ["Wallet"])
                            chrome.refreshRooms()
                            return
                        }
                    }
                }
                await readNetwork()
            } catch let failure as Chain.Failure {
                stage = nil
                _ = timed(nil)
                // Face ID turned down at the tap stopped the reads (prd §1687):
                // whatever they threw, nothing was signed.
                if unlock?.refused == true, away.began { steps.clear() }
                if unlock?.refused == true { say(String(localized: "Not sent"), failure: true); return }
                // Thrown after the operation went to a bundler, nothing can
                // say it did not move (improve spec 2026-12-10, item 3).
                let moved: MoveFailure.Moved = failure.afterSending ? .maybe : .nothing
                // Behind its sheet, the capsule says it and keeps the sentence.
                if away.began {
                    if away.went { chrome.moveDraft = keptDraft ?? heldDraft }
                    steps.fail(failure.message, from: .move, nothingMoved: moved == .nothing)
                    if !away.went { steps.clear() }
                }
                // Told while you are away, as a landed one is (item 2).
                if away.went {
                    let words = MoveFailure.words(failure.message, moved: moved, swap: swaps && !sweeping)
                    let id = "public:" + thisSend.uuidString
                    Task { await Notifications.outcome(.moveFailed, id: id, place: String(localized: "Your account"), body: words) }
                }
                // A stale fact could explain it (prd §1602): read afresh.
                Task { await Chain.forgetFacts(net, account); await Chain.readAhead(account, on: net) }
                #if DEBUG
                NSLog("moveSign: failed %@", failure.message)
                #endif
                say(MoveFailure.words(failure.message, moved: moved, next: failure.next), failure: true, seconds: 6, from: failure.from)
            } catch {
                stage = nil
                _ = timed(nil)
                #if DEBUG
                NSLog("moveSign: not sent %@", String(describing: error))
                #endif
                // Face ID cancelled or the Enclave refused, while you were away (item 2).
                if away.went {
                    let id = "public:" + thisSend.uuidString
                    Task { await Notifications.outcome(.moveFailed, id: id, place: String(localized: "Your account"),
                                                       body: String(localized: "Not sent")) }
                }
                // Face ID cancelled, or the Enclave refused: nothing left the phone.
                if away.began {
                    if away.went { chrome.moveDraft = keptDraft ?? heldDraft; steps.fail(String(localized: "Not sent"), from: .move) }
                    else { steps.clear() }
                }
                say(String(localized: "Not sent"), failure: true)
            }
        }
        // Face ID's answer, as it comes: passed is felt and changes the foot's
        // words; turned down ends the send where it is.
        if let unlock {
            Task { @MainActor in
                if await unlock.passed() {
                    if faceIDSend == thisSend, stage != nil { faceIDPassed = true; DSHaptic.tap(); goAway() }
                } else {
                    work.cancel()
                }
            }
        }
    }

    /// **FACE ID PASSING IS FELT (prd §1586).** One light tap as the foot's
    /// words turn from "Confirm with Face ID" to "Sending…"; Face ID asked at
    /// the tap is felt as it passes instead (prd §1687).
    private func advance(to s: Chain.Stage) {
        if stage == .signing, s == .sending || s == .cosigning, !faceIDPassed { DSHaptic.tap() }
        stage = s
        clock?.enter(Self.clockMark(s))
    }

    static func clockMark(_ s: Chain.Stage) -> MoveClock.Mark {
        switch s {
        case .preparing: .preparing
        case .signing: .faceID
        case .cosigning: .signer
        case .sending: .sending
        case .landing: .landing
        }
    }

    /// **THE PHONE'S OWN NUMBER (prd §1602).** The send's stages, kept in
    /// `PerfReadings` and logged however it ended; on a landed or pending
    /// receipt in a pre-release build, "Took 12s: preparing 2.1s, …".
    private func timed(_ outcome: Chain.Sent.Outcome?) -> String? {
        defer { clock = nil; trips = nil }
        let counted = trips?.read ?? (trips: [], retries: [])
        let ended: String = switch outcome {
        case .landed?: "landed"
        case .pending?: "pending"
        case .dryRun?: "dry run"
        case nil: "not sent"
        }
        guard let words = clock?.words(until: .now, trips: counted.trips, retries: counted.retries),
              let total = clock?.total(until: .now) else { return nil }
        NSLog("moveClock| %@ | %@ | %@", network.name, ended, words)
        PerfReadings.record("MoveSend", ms: total * 1000, note: "\(ended) on \(network.name) · \(words)")
        if BuildChannel.isPreRelease, outcome != nil {
            return String(localized: "Took \(words)")
        }
        return nil
    }

    /// Signs the batch with Face ID; where the account needs both keys,
    /// `operate` asks the co-signer itself (prd §1570). The spend limit's
    /// session key is deleted (prd §2074).
    static func spend(_ batch: [Chain.Item], on net: Op.Network, account: String, roundUp: Chain.RoundUpBuy?,
                      ride: [(to: String, data: String, value: String)] = [],
                      reason: String, said: @escaping @Sendable (String) async -> Void,
                      stage: @escaping @Sendable (Chain.Stage) async -> Void) async throws -> Chain.Transacted {
        try await Chain.transact(batch, reason: reason, roundUp: roundUp, ride: ride, stage: stage)
    }

    /// What this operation's own sends and swaps take of `token`, so a
    /// round-up's ride knows what is left of it (prd §1578).
    static func leaving(_ batch: [Chain.Item], _ token: Op.Token) -> String {
        batch.reduce("0") { sum, item in
            switch item {
            case .send(let p) where p.token == token: Op.sum(sum, p.amount)
            case .swap(let s) where s.sell == token: Op.sum(sum, s.amount)
            default: sum
            }
        }
    }

    /// Round-ups that rode a landed operation (prd §1567): the note kept
    /// waiting for approval, its Activity row with no verb.
    /// Kept whether or not the transaction is named (finding 2): a ride that
    /// landed with only the nonce moved, or one still on its way, is kept by
    /// its commitment; the row lands once a hash is known (`PrivatePending`).
    @MainActor
    static func landPrivateRoundUps(_ ride: PrivateOnEthereum.Ride, tx: String?, context: ModelContext?) {
        let n = ride.keep
        PrivateMoneyStore.shared.add(.init(commitment: n.commitment, label: n.label, labelHash: n.labelHash, symbol: n.symbol,
                                           amount: n.amount, decimals: n.decimals, chainId: n.chainId, tx: tx ?? "", at: Date(),
                                           status: .waiting, root: n.root, share: n.share))
        if let tx, let context {
            PrivateActivity.land(hash: tx, title: PrivateMoney.roundUpsTitle(figure: ride.figure), chainId: n.chainId, context: context)
        }
        #if DEBUG
        NSLog("roundUpsPrivate| moved | %@ | %@", tx ?? "not yet seen", ride.figure)
        #endif
    }

    /// A Round-ups move that went (prd §1690): its note kept waiting for
    /// approval and its Activity row, as round-ups always landed (§1567);
    /// one still on its way is followed by its operation's id, and its note
    /// kept by its commitment until the pool shows it (finding 2).
    @MainActor
    static func keepRoundUpsMove(_ move: RoundUpsPot.Move, outcome: Chain.Sent.Outcome, followed: Chain.Followed, chainId: Int,
                                 account: String, context: ModelContext?) {
        // A first move has no note yet: its second half makes it.
        guard let ride = move.ride else { return }
        switch outcome {
        case .landed(let tx, _):
            landPrivateRoundUps(ride, tx: tx, context: context)
        case .pending:
            landPrivateRoundUps(ride, tx: nil, context: nil)
            guard let id = followed.id else { return }
            PrivatePending.shared.add(.init(id: id, chainId: chainId, account: account, nonceKey: SafeABI.hex(followed.nonceKey),
                                            nonce: followed.nonce, at: Date(), commitment: ride.keep.commitment,
                                            title: PrivateMoney.roundUpsTitle(figure: ride.figure),
                                            reserved: nil, toPrivate: true))
        case .dryRun:
            break
        }
    }

    /// Whether Face ID was reached, read across the send's tasks.
    actor SignedFlag {
        private(set) var value = false
        func mark() { value = true }
    }

    /// The sentence in the past tense: what was sent or swapped, what a filled
    /// order actually paid out, and how it went.
    static func receipt(for batch: [Chain.Item], done: Chain.Transacted, on net: Op.Network) -> Receipt {
        typealias Line = Receipt.Line
        let sent = done.sent
        let tx: String? = { if case .landed(let t, _) = sent.outcome { return t } else { return nil } }()
        let link = tx.flatMap { explorer($0, on: net) }
        let linkName: String? = net.chainId == 1 ? "Etherscan" : net.chainId == 4663 ? "Blockscout" : "Basescan"
        let on = Line(glue: String(localized: "on"), text: net.name + ".")
        func made(_ past: String, _ lines: [Line], _ detail: [String] = []) -> Receipt {
            Receipt(past: past, lines: lines, detail: detail.joined(separator: " · "),
                    link: link, linkName: link == nil ? nil : linkName)
        }
        if case .pending = sent.outcome {
            return Receipt(past: String(localized: "Sent,"),
                           lines: [Line(glue: nil, text: String(localized: "not yet seen")), on],
                           detail: String(localized: "Check before sending again"))
        }
        let swaps = batch.compactMap { if case .swap(let x) = $0 { x } else { nil } }
        let sends = batch.compactMap { if case .send(let p) = $0 { p } else { nil } }
        func amount(_ units: String, _ token: Op.Token) -> String { Self.figure(units, decimals: token.decimals) + " " + token.symbol }

        // **TO ANOTHER NETWORK (prd §1555):** "Swapped 0.01 ETH on Ethereum
        // for 24.87 USDC on Base." Exactly that arrives — a relayer pays the
        // deposit's own amount — and the line says it is on its way until the
        // fill is read.
        if swaps.count == 1, batch.count == 1, let x = swaps.first, x.crosses, let dest = x.to {
            // **A PAYMENT THAT CROSSES IS A SEND (prd §1988):** a tag paid
            // from another network goes to the tag's address, not back to
            // you; the receipt said "Swapped".
            if x.payee != nil {
                let lines = [Line(glue: nil, text: amount(x.quote.buyAmount, x.buy)),
                             Line(glue: String(localized: "to"), text: x.payeeName ?? AddressTail.short(x.payee ?? "")),
                             Line(glue: String(localized: "on"), text: dest.name + ".")]
                let waiting = [String(localized: "Moving to \(dest.name)"), YourAccountAcross.about(x.quote.across?.seconds)]
                return made(String(localized: "Sent"), lines, waiting.compactMap { $0 })
            }
            let lines = [Line(glue: nil, text: amount(x.amount, x.sell)), Line(glue: String(localized: "on"), text: net.name),
                         Line(glue: String(localized: "for"), text: amount(x.quote.buyAmount, x.buy)),
                         Line(glue: String(localized: "on"), text: dest.name + ".")]
            let waiting = [String(localized: "Moving to \(dest.name)"), YourAccountAcross.about(x.quote.across?.seconds)]
            return made(String(localized: "Swapped"), lines, waiting.compactMap { $0 })
        }

        // What each swap paid the account: `bought` is in the batch's order,
        // nil for a send.
        var bought: [String?] = done.bought
        if done.bought.count == batch.count {
            bought = zip(batch, done.bought).compactMap { item, paid -> String?? in
                if case .swap = item { return .some(paid) }
                return nil
            }
        }
        var paidBy: [UUID: String] = [:]
        if bought.count == swaps.count {
            for (x, paid) in zip(swaps, bought) { if let paid { paidBy[x.id] = paid } }
        }
        let measured = !swaps.isEmpty && swaps.allSatisfy { paidBy[$0.id] != nil }

        // **SWAPS (§1442g, prd §1494).** By what they bought; under each,
        // what they sold, one token once with its amounts summed ("two swaps
        // both eth … should have just done it as one"), joined as a list
        // reads; then "for" what came back — measured when every swap was,
        // else the quotes, ≈.
        var swapLines: [Line] = []
        var detail: [String] = []
        let buys = swaps.reduce(into: [Op.Token]()) { if !$0.contains($1.buy) { $0.append($1.buy) } }
        for (b, buyToken) in buys.enumerated() {
            let group = swaps.filter { $0.buy == buyToken }
            let sells = group.reduce(into: [Op.Token]()) { if !$0.contains($1.sell) { $0.append($1.sell) } }
            for (n, sell) in sells.enumerated() {
                let units = group.filter { $0.sell == sell }.reduce("0") { Op.sum($0, $1.amount) }
                let join = Self.joiner(n, of: sells.count)
                swapLines.append(Line(glue: n == 0 ? (b == 0 ? nil : String(localized: "and")) : join.glue,
                                      text: amount(units, sell) + (join.trail ?? "")))
            }
            let quoted = group.map(\.quote.buyAmount).reduce("0") { Op.sum($0, $1) }
            let back = measured ? group.compactMap { paidBy[$0.id] }.reduce("0") { Op.sum($0, $1) } : quoted
            swapLines.append(Line(glue: String(localized: "for"), text: (measured ? "" : "≈ ") + amount(back, buyToken)))
            // More than quoted is the honest surprise: the route paid more.
            if buys.count == 1, measured, Op.atMost(quoted, back), back != quoted {
                detail.append(String(localized: "\(Self.figure(Op.difference(back, quoted), decimals: buyToken.decimals)) \(buyToken.symbol) more than quoted"))
            }
        }
        // Sends (§1442h): each person's tokens, then "to <them>".
        var sendLines: [Line] = []
        var at = 0
        while at < sends.count {
            let to = sends[at].to
            var end = at
            while end < sends.count, WalletWatch.sameAddress(sends[end].to, to) {
                sendLines.append(Line(glue: nil, text: amount(sends[end].amount, sends[end].token)))
                end += 1
            }
            sendLines.append(Line(glue: String(localized: "to"), text: sends[at].toName ?? YourAccount.short(to)))
            at = end
        }
        let swapped = measured ? String(localized: "Swapped") : String(localized: "Swapping")
        if sends.isEmpty, !swaps.isEmpty { return made(swapped, swapLines + [on], detail) }
        if swaps.isEmpty, !sends.isEmpty { return made(String(localized: "Sent"), sendLines + [on]) }
        guard !swaps.isEmpty else {
            return made(String(localized: "Signed"), [Line(glue: nil, text: String(localized: "\(batch.count) in one transaction")), on])
        }
        // **BOTH: TWO SENTENCES (prd §1494).** The one signed first leads and
        // says the network; the other starts a line with "Then".
        let swapFirst: Bool = { if case .swap = batch.first { return true } else { return false } }()
        var second = swapFirst ? sendLines : swapLines
        second[0].glue = swapFirst ? String(localized: "Then sent")
                                   : (measured ? String(localized: "Then swapped") : String(localized: "Then swapping"))
        second[0].starts = true
        second[second.count - 1].text += "."
        return made(swapFirst ? swapped : String(localized: "Sent"),
                    (swapFirst ? swapLines : sendLines) + [on] + second, swapFirst ? detail : [])
    }

    /// What Face ID says: the whole sentence, the least a swap returns.
    /// A single send's recipient, or a swap's token, and the amount, for
    /// Round-ups' row; nil for a batch.
    private func roundUpsTo(_ batch: [Chain.Item]) -> (to: String?, amount: String?) {
        guard batch.count == 1 else { return (nil, nil) }
        // The pair, as Activity names a swap: the whole sentence was cut mid-word.
        if case .swap(let x)? = batch.first {
            return ("\(x.sell.symbol) → \(x.buy.symbol)", "\(Op.spoken(x.amount, decimals: x.sell.decimals)) \(x.sell.symbol)")
        }
        guard case .send(let p)? = batch.first else { return (nil, nil) }
        return (p.toName ?? YourAccount.short(p.to),
                "\(Op.spoken(p.amount, decimals: p.token.decimals)) \(p.token.symbol)")
    }

    private func faceIDWords(_ batch: [Chain.Item]) -> String {
        guard batch.count == 1, let item = batch.first else {
            return String(localized: "Sign \(batch.count) in one transaction")
        }
        switch item {
        case .send(let p):
            let who = p.toName ?? YourAccount.short(p.to)
            return String(localized: "Send \(Op.spoken(p.amount, decimals: p.token.decimals)) \(p.token.symbol) to \(who)")
        case .swap(let s) where s.crosses:
            return String(localized: "Swap \(Op.spoken(s.amount, decimals: s.sell.decimals)) \(s.sell.symbol) on \(s.network.name) for \(Op.spoken(s.quote.minimumBuy, decimals: s.buy.decimals)) \(s.buy.symbol) on \(s.to?.name ?? "")")
        case .swap(let s):
            return String(localized: "Swap \(Op.spoken(s.amount, decimals: s.sell.decimals)) \(s.sell.symbol) for at least \(Op.spoken(s.quote.minimumBuy, decimals: s.buy.decimals)) \(s.buy.symbol)")
        }
    }

    private static func explorer(_ transaction: String, on network: Op.Network) -> URL? {
        let host: String
        switch network.chainId {
        case 8453: host = "basescan.org"
        case 1: host = "etherscan.io"
        case 4663: host = "robinhoodchain.blockscout.com"
        case 84532: host = "sepolia.basescan.org"
        default: return nil
        }
        return URL(string: "https://\(host)/tx/\(transaction)")
    }

    /// The address Receive shows: your own.
    private var receiveAddress: String { account }

    private func copy() {
        // The demo's address holds no key: money sent there is lost, so it
        // is never copied (§1475).
        if YourAccountDemo.isDemo(account) { say(YourAccountDemo.actsLater); return }
        DSPasteboard.copy(receiveAddress)
        DSHaptic.tap()
        // Never an address without its networks (prd §1486, §1803).
        if receiveList {
            say(String(localized: "Copied · only on \(receiveNetworks.map(\.name).formatted(.list(type: .or)))"))
        } else {
            say(String(localized: "Address copied"))
        }
    }

    /// **ARRIVED, READ (prd §1555).** A swap to another network that landed
    /// is followed until the receiving SpokePool says it was filled — read,
    /// never assumed — every four seconds for fifteen minutes; then the
    /// Wallet's Activity row keeps following it.
    private func watchCrossing() async {
        guard let c = crossingWatch else { return }
        // Left mid-crossing, it is still seen arriving (`MoveKeepsGoing`).
        let keeps = MoveKeepsGoing("Across")
        defer { keeps.end() }
        let name = YourAccountAcross.networkName(c.to)
        let start = Date()
        let until = start.addingTimeInterval(15 * 60)
        var tick = 0
        while !Task.isCancelled, Date() < until {
            // The receipt counts while it moves (prd §1586): "Moving to
            // Ethereum · 6 of about 10 seconds", then the seconds alone.
            let elapsed = Int(Date().timeIntervalSince(start))
            if receipt?.id == crossingReceipt, elapsed > 0 {
                let counted = crossingSeconds.map { about in
                    elapsed <= about ? String(localized: "\(elapsed) of about \(about) seconds") : String(localized: "\(elapsed) seconds")
                } ?? String(localized: "\(elapsed) seconds")
                receipt?.detail = String(localized: "Moving to \(name)") + " · " + counted
            }
            tick += 1
            // Asked every four seconds; the count moves every one.
            guard tick % 4 == 1 else { try? await Task.sleep(for: .seconds(1)); continue }
            if await Chain.acrossFill(c) == .filled {
                YourAccountAcross.update(c.id) { x in
                    if x.state == .waiting { x.state = .filled; x.settledAt = .now }
                }
                #if DEBUG
                NSLog("moveAcross| filled %@ → %@", YourAccountAcross.networkName(c.from), name)
                #endif
                let took = Int(Date().timeIntervalSince(start))
                if receipt?.id == crossingReceipt {
                    withAnimation(DS.Motion.standard) {
                        receipt?.detail = String(localized: "Arrived on \(name)") + " · " + String(localized: "\(took) seconds")
                    }
                } else {
                    // Done was tapped while it moved: said in place all the same.
                    say(String(localized: "Arrived on \(name)"))
                }
                DSHaptic.success()
                chrome.rain(sources: ["Wallet"])
                chrome.refreshRooms()
                // The token Make private crossed for is on Ethereum now: the
                // receipt offers it, or a toast where the receipt has gone.
                if let symbol = privateOnArrival {
                    privateOnArrival = nil
                    if receipt?.id == crossingReceipt {
                        withAnimation(DS.Motion.standard) { receipt?.makePrivate = symbol }
                    } else {
                        Self.offerPrivate(symbol, after: 0.4, account: account, in: chrome)
                    }
                }
                // Said only if you left while it crossed (`Notifications.outcome`).
                let arrived = String(localized: "Arrived on \(name)")
                Task { await Notifications.outcome(.moveArrived, id: "across:" + c.id, place: "Across", body: arrived) }
                crossingWatch = nil
                return
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    // MARK: - Reads

    /// What the account holds, everywhere, read again whenever money may
    /// have arrived since (user: "i have money in my account but casberi
    /// says i can't receive or swap"): the app coming back and leaving
    /// Receive (another tab unmounts Move, so its return reads anew). A
    /// token being spent keeps up.
    /// `shared`: Move's opening read joins the Wallet's warm-up or takes
    /// its reading (`MoveWarm`, prd §1610); every later read is its own.
    private func readHoldings(shared: Bool = false) async {
        if !olderNetworks.isEmpty { olderReading = true }
        // **A WARM OPEN IS ONE WRITE (user, 2026-12-01: "its jittery").**
        // With the Wallet's reading in hand, Move's opening read lands
        // whole and at once, with no hop between the tokens, the read's
        // end and the list that opens on them: the page is redrawn once at
        // the start of the sheet's rise, where it was redrawn through it.
        // What the phone can use follows on its own; nothing here waits on it.
        if shared, let warm = Tokens.warmHoldings(account) {
            landHoldings(warm, failed: [])
            Task { reach = await YourAccountReach.usable(account) }
            return
        }
        // An older reading draws now, whole, and the read below replaces it
        // network by network (`Tokens.shownLife`).
        // Any age (spec 2026-12-10 item 33), dated while it stands.
        if shared, heldBy.isEmpty, let last = Tokens.warmReading(account, within: Tokens.shownLife) {
            landHoldings(last.held, failed: [])
            olderReadingAt = last.at
            olderNetworks = Set(last.held.keys)
        }
        // Every network at once: one slow node holds none of the others.
        var found: [Int: [Tokens.Held]] = [:]
        var failed: Set<Int> = []
        await withTaskGroup(of: (Int, [Tokens.Held]?).self) { group in
            for net in Op.networks {
                group.addTask { @MainActor in
                    (net.chainId, shared ? await Tokens.readShared(account, on: net) : await Tokens.read(account, on: net))
                }
            }
            for await (id, held) in group {
                found[id] = held ?? []
                if held == nil { failed.insert(id) }
                // Each network's tokens show as it answers (prd §1586): the
                // fast ones never wait on the slowest.
                if let held, heldBy[id] != held { heldBy[id] = held }
                if held != nil, olderNetworks.contains(id) { olderNetworks.remove(id) }
            }
        }
        // **A FAILED NETWORK IS ASKED ONCE MORE, ON ITS OWN (prd §1532, user:
        // "also get this error can't read networks").** Every node answered
        // from a desk minutes later, so a read that came back empty on all
        // three networks at once was the phone's connection in the instant
        // the tab opened, not the nodes. One more ask two seconds on, before
        // the error is said, and only for what failed.
        if !failed.isEmpty {
            try? await Task.sleep(for: .seconds(2))
            await withTaskGroup(of: (Int, [Tokens.Held]?).self) { group in
                for net in Op.networks where failed.contains(net.chainId) {
                    group.addTask { @MainActor in (net.chainId, await Tokens.read(account, on: net)) }
                }
                for await (id, held) in group where held != nil {
                    found[id] = held
                    failed.remove(id)
                    olderNetworks.remove(id)
                }
            }
        }
        // **A NETWORK THAT DIDN'T ANSWER KEEPS WHAT IT LAST SHOWED (user,
        // 2026-12-08: "half the time when i open swap ethereum in public
        // doesn't show, even tho it is in my balance").** A failed read
        // landed as nothing, and Public dropped the network without a word;
        // the last reading (this page's, or the warm-up's under ten
        // minutes) stands, still counted unread, and a send reads its own
        // balance at the tap.
        for id in failed {
            guard let net = Op.networks.first(where: { $0.chainId == id }) else { continue }
            if let prior = heldBy[id], !prior.isEmpty { found[id] = prior; continue }
            if let prior = Tokens.warmHeld(account, on: net), !prior.isEmpty { found[id] = prior; continue }
            let wallet = await Tokens.walletHeld(account, on: net)
            if !wallet.isEmpty { found[id] = wallet }
        }
        landHoldings(found, failed: failed)
        // The read is over: a network that didn't answer still stands on
        // the older reading, dated, no longer "reading now".
        olderReading = false
        reach = await YourAccountReach.usable(account)
    }

    /// Once more after your own move has settled, for what Ethereum's
    /// checked reading did not show yet (`Tokens.settles`).
    private func readSettled() async {
        try? await Task.sleep(for: .seconds(Tokens.settles))
        guard !Task.isCancelled, stage == nil, receipt == nil else { return }
        await readHoldings()
    }

    /// A whole reading, written. Only what changed: each write redraws the
    /// page, and a read that found what the networks already showed wrote
    /// all three again.
    private func landHoldings(_ found: [Int: [Tokens.Held]], failed: Set<Int>) {
        if heldBy != found { heldBy = found }
        if unread != failed { unread = failed }
        if !readWhole { readWhole = true }
        takeOnlyChoices()
        if let w = with, !failed.contains(network.chainId) {
            let now = found[network.chainId]?.first { $0.id == w.id }
            if now != w { with = now }
        }
    }

    private func readLists() async {
        // Nothing is picked for you (§1438c): the lists lead with where you
        // hold the most, and the sentence waits for your picks.
        var lists: [Int: [Tokens.Listed]] = [:]
        await withTaskGroup(of: (Int, [Tokens.Listed]).self) { group in
            for net in Op.networks {
                group.addTask { @MainActor in (net.chainId, await Tokens.list(net)) }
            }
            for await (id, list) in group { lists[id] = list }
        }
        listedBy = lists
        buyAvailable = BitrefillX402.available
    }

    private func readNetwork() async {
        // The send forgot what the account is; read again for the next one.
        Task { [account, network] in await Chain.readAhead(account, on: network) }
        let read = await Tokens.read(account, on: network)
        // A read no node answered keeps what the page showed, else the
        // Wallet's reading (2026-12-08): never "you have nothing".
        var now = read ?? []
        if read == nil {
            if let prior = heldBy[network.chainId], !prior.isEmpty { now = prior }
            else { now = await Tokens.walletHeld(account, on: network) }
        }
        heldBy[network.chainId] = now
        if read == nil { unread.insert(network.chainId) } else { unread.remove(network.chainId); olderNetworks.remove(network.chainId) }
        if let w = with { with = now.first { $0.id == w.id } }
        listedBy[network.chainId] = await Tokens.list(network)
    }

    /// The quote is asked again whenever what would be swapped changes.
    private var quoteKey: String {
        guard verb == .swap, let with, let buy else { return "" }
        return "\(network.chainId)|\(with.id)|\(buy.id)|\(units ?? "")|\(crossTo?.chainId ?? 0)"
    }

    private func requote() async {
        if let total = buyTotal, let buy { staleBack = (buy.id, total) }
        quote = nil
        quoteNote = nil
        quoteFrom = nil
        guard verb == .swap, let with, let buy, YourAccountSwap.supported(network), let units, !over else { staleBack = nil; return }
        let key = quoteKey
        // 0.3 s after the last key, down from 0.5 (prd §2007).
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        do {
            let q: YourAccountSwap.Quote
            let log = IngestSupport.TripLog()
            let began = Date()
            if let on = crossTo, let arrives = crossBuy {
                // To another network: Across's fee asked, the calls written
                // here (prd §1555).
                q = try await IngestSupport.$tripLog.withValue(log) {
                    try await Chain.crossQuote(network, to: on, sell: with.token, buy: arrives, amount: units, account: account)
                }
            } else {
                q = try await IngestSupport.$tripLog.withValue(log) {
                    try await Chain.swapQuote(network, sell: with.token, buy: buy.token, amount: units, account: account)
                }
            }
            guard !Task.isCancelled else { return }
            if !YourAccountDemo.isDemo(account) {
                PerfReadings.record("MoveQuote", ms: Date().timeIntervalSince(began) * 1000,
                                    note: "\(network.name) · \(Self.tripWords(log))")
            }
            withAnimation(DS.Motion.standard) { quote = q; quotedFor = key; staleBack = nil }
            // A pair's first price lands with one tick; a re-price is silent.
            let pair = "\(network.chainId)|\(with.id)|\(buy.id)"
            if !pricedPairs.contains(pair) {
                pricedPairs.insert(pair)
                DSHaptic.selection()
            }
            #if DEBUG || TESTS
            // `moveSwapQuote|` (prd §1542): which pools won, in words and as a route.
            let hops = q.route?.hops.map { "\($0.from.suffix(6))>\($0.step)>\($0.to.suffix(6))" }.joined(separator: " ") ?? "-"
            NSLog("moveSwapQuote| %@ %@ %@→%@ | %@ | out=%@ min=%@ | %@ calls=%d", network.name, units, with.token.symbol, buy.token.symbol,
                  q.route.map(YourAccountSwap.words) ?? "-", q.buyAmount, q.minimumBuy, hops, q.calls.count)
            draftAddsTheSwap()
            #endif
        } catch let failure as Chain.Failure {
            guard !Task.isCancelled else { return }
            staleBack = nil
            quoteNote = failure.message
            quoteFrom = failure.from
        } catch {
            if !Task.isCancelled { staleBack = nil }
        }
    }

    /// **THE SHOWN QUOTE IS NEVER OLDER THAN A QUOTE LIVES (prd §1966).**
    /// The same question `requote` asks, quietly: the figure stays drawn
    /// while it is asked, a new answer replaces it with no tick, and a
    /// failed ask keeps the last figure (signing asks the pools again and
    /// simulates whatever it signs). Never while preparing or signing, never
    /// in the background.
    private func reprice() async {
        guard quote != nil, stage == nil, receipt == nil, scenePhase == .active,
              verb == .swap, let with, let buy, let units else { return }
        let key = quoteKey
        let q: YourAccountSwap.Quote
        do {
            if let on = crossTo, let arrives = crossBuy {
                q = try await Chain.crossQuote(network, to: on, sell: with.token, buy: arrives, amount: units, account: account)
            } else {
                q = try await Chain.swapQuote(network, sell: with.token, buy: buy.token, amount: units, account: account)
            }
        } catch { return }
        guard !Task.isCancelled, key == quoteKey, stage == nil, quote != nil else { return }
        withAnimation(DS.Motion.standard) { quote = q }
        #if DEBUG
        NSLog("moveSwapReprice| %@ %@ %@→%@ | out=%@ min=%@", network.name, units, with.token.symbol, buy.token.symbol,
              q.buyAmount, q.minimumBuy)
        #endif
    }

    /// The list's matches as you type, after a pause, on every network the
    /// list looks in; a pasted contract is read off each.
    private func lookUpPasted() async {
        if open == .merchant { await searchMerchants(); return }
        pasted = [:]
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard open == .buy, !text.isEmpty else { found = [:]; return }
        try? await Task.sleep(for: .milliseconds(ENS.isHexAddress(text) ? 300 : 250))
        guard !Task.isCancelled else { return }
        // What you receive (§1470) is searched on the one network it lands on.
        let searched = open
        let nets = searchedIn
        let isAddress = ENS.isHexAddress(text)
        var matches: [Int: [Tokens.Listed]] = [:]
        var looked: [Int: Tokens.Listed] = [:]
        await withTaskGroup(of: (Int, [Tokens.Listed], Tokens.Listed?).self) { group in
            for net in nets {
                group.addTask { @MainActor in
                    isAddress ? (net.chainId, [], await Tokens.lookUp(text, on: net))
                              : (net.chainId, await Tokens.list(net, term: text), nil)
                }
            }
            for await (id, list, one) in group {
                matches[id] = list
                if let one { looked[id] = one }
            }
        }
        guard !Task.isCancelled, open == searched, nets == (searchedIn) else { return }
        found = matches
        pasted = looked
    }

    private func resolve() async {
        let text = to.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = resolved, r.name?.caseInsensitiveCompare(text) == .orderedSame,
           !zkMoneyUsed.contains(r.address.lowercased()) { lookup = nil; return }
        resolved = nil
        malformed = false
        lookup = nil
        guard !text.isEmpty else { return }
        // A zk.money request link writes the whole sentence (prd §1748).
        if await takeRequestLink(text) { return }
        // An address copied off a picture (prd §1823): its gaps out, its
        // O's zeros, then read again as typed.
        if let mended = AddressSafety.pasted(text) {
            to = mended
            return
        }
        // **A NETWORK IN THE ADDRESS (2026-12-06, ERC-7828 / ERC-7831):**
        // `alice.eth@base`, `0x…@eip155:1#…`, `(alice.eth:optimism)` picks
        // that network and leaves the address or name, read as typed.
        if let chain = ChainAddress.parse(text) {
            guard let id = chain.chainId, let net = Op.networks.first(where: { $0.chainId == id }) else {
                withAnimation(DS.Motion.standard) {
                    lookup = .refused(String(localized: "Casberi doesn't send on \(chain.chain)"))
                }
                return
            }
            guard chain.checksumOK != false else {
                withAnimation(DS.Motion.standard) {
                    lookup = .refused(String(localized: "This address's check doesn't match \(net.name)"))
                }
                return
            }
            switchNetwork(net)
            networkFromAddress = chain.recipient.lowercased()
            to = chain.recipient
            return
        }
        if TronAddress.isAddress(text) {
            withAnimation(DS.Motion.standard) {
                lookup = .refused(String(localized: "Casberi doesn't send on \("Tron")"))
            }
            return
        }
        if text.lowercased().hasPrefix("0x") {
            // An Aztec address is 0x and longer than Ethereum's: Aztec's own
            // row pays it, so it is never "Check the address" (2026-12-11).
            if AztecAddressText.isAztec(text) { return }
            guard ENS.isHexAddress(text), AddressSafety.checksum(text) != .failed else {
                // Said once the typing pauses, so it never flickers mid-word.
                try? await Task.sleep(for: .milliseconds(600))
                if !Task.isCancelled { malformed = true }
                return
            }
            let address = EIP55.checksum(text)
            // Your own address says so, never a fragment of itself (§1442l).
            if WalletWatch.sameAddress(address, account) {
                withAnimation(DS.Motion.standard) {
                    resolved = Recipient(address: address, name: String(localized: "yourself"), imitates: nil)
                }
                return
            }
            let book = AddressBook.shared
            let imitates = book.name(for: address) == nil ? book.lookalikes(of: address).first?.name : nil
            withAnimation(DS.Motion.standard) {
                resolved = Recipient(address: address, name: book.name(for: address), imitates: imitates)
            }
            // A pasted address you know becomes its name with a snap; one that
            // imitates a name you know shakes once (§1438b).
            if imitates != nil {
                shake += 1
                DSHaptic.failure()
            } else if book.name(for: address) != nil {
                DSHaptic.snap()
            }
            return
        }
        // `@bob` is zk.money's own spelling of a tag (prd §1767): To reads
        // it as bob.zk.money, unless a name in your book is spelled so.
        // Since prd §2034 an @name is also a Venmo, Revolut or Wise handle:
        // the field keeps what was typed and To's list offers the zk.money
        // tag as a row beside the apps that know the name.
        if ZkMoneyWire.atTag(text) != nil,
           !AddressBook.shared.all.contains(where: { $0.name.caseInsensitiveCompare(text) == .orderedSame }) {
            return
        }
        // A zk.money tag is paid at a fresh deposit address its resolver
        // proves on chain, never at the account the tag names (prd §1692),
        // and is read before your book: a name there may hold a deposit
        // address already paid.
        if let tag = ZkMoneyWire.tag(text) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            withAnimation(DS.Motion.standard) { lookup = .looking(text) }
            let paid = YourAccountDemo.isDemo(account) ? ZkMoney.PayAnswer.address(ZkMoney.demoDeposit)
                : await ZkMoney.depositAddress(tag: tag)
            guard !Task.isCancelled, text == to.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
            withAnimation(DS.Motion.standard) {
                switch paid {
                case .address(let address):
                    zkMoneyDeposits.insert(address.lowercased())
                    // An address proven for the request's own tag pays it (prd §1745).
                    if text.lowercased() == payingRequest?.to { requestDeposits.insert(address.lowercased()) }
                    lookup = nil
                    resolved = Recipient(address: EIP55.checksum(address), name: text, imitates: nil)
                    setUpTagPayment()
                case .notOnV6:
                    lookup = .refused(String(localized: "\(ZkMoneyWire.display(tag)) hasn't moved to Aztec's new network yet"))
                case .unclaimed:
                    lookup = .missing(text)
                case .unreachable:
                    lookup = .refused(String(localized: "zk.money's resolver didn't answer. Try again in a minute."))
                }
            }
            return
        }
        // A name in your book, then a name a resolver knows.
        if let entry = AddressBook.shared.all.first(where: { $0.name.caseInsensitiveCompare(text) == .orderedSame }),
           ENS.isHexAddress(entry.address) {
            resolved = Recipient(address: EIP55.checksum(entry.address), name: entry.name, imitates: nil)
            return
        }
        guard text.contains(".") else { return }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        withAnimation(DS.Motion.standard) { lookup = .looking(text) }
        // A .wei name may also carry a Tacit address (prd §2031), read beside it.
        async let tacitAnswer = WeiNamesSource.tacitAddress(text)
        // A name written with its network (`alice.eth@base`) reads that
        // network's record, never its Ethereum address (ERC-7828).
        let onNetwork = networkFromAddress == text.lowercased() && network.chainId != 1
        let answer = onNetwork ? await NameResolve.resolve(text, chainId: network.chainId)
                               : await NameResolve.resolve(text)
        let tacit = await tacitAnswer
        // The field may have changed while the resolver answered: an old
        // name's address must never stand for what the field says now.
        guard !Task.isCancelled, text == to.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        if let tacit { tacitByName[text.lowercased()] = tacit }
        guard let address = answer, ENS.isHexAddress(address) else {
            withAnimation(DS.Motion.standard) {
                lookup = onNetwork ? .refused(String(localized: "\(text) has no address on \(network.name)"))
                                   : tacit == nil ? .missing(text) : nil
            }
            return
        }
        withAnimation(DS.Motion.standard) {
            lookup = nil
            resolved = Recipient(address: EIP55.checksum(address), name: text, imitates: nil)
        }
    }



    // MARK: - Buy (prd §1473)

    /// The holding Spend pays with as it is: USDC on Base. Anything else
    /// that pays is turned into it first (prd §1666, `SpendTopUp`).
    static func paysBuy(_ h: Tokens.Held, on net: Op.Network) -> Bool {
        SpendTopUp.direct(h.token, on: net)
    }

    private var buyAccount: String? {
        if YourAccountDemo.isOn { return account }
        return YourAccountKey.address ?? (BitrefillX402.sample ? account : nil)
    }

    /// Buy's sentence: "$50 gift card for Travel at Delta with USDC on Base."
    /// — the amount is the card's value, the category and the merchant are
    /// words that open their lists, and the payment is a fact, not a choice.
    // MARK: - Buy with a card (prd §1599)

    /// **BUY IS A SENTENCE (prd §1599):** "$50 of USDC on Ethereum." A
    /// card buys it on the network's one seller's page (`CardOnramp`): Stripe
    /// on Ethereum, Ramp on Base. Only networks a card can buy on are
    /// offered, so the act never opens a page that cannot sell.
    @ViewBuilder private var depositClauses: some View {
        if !amount.isEmpty {
            MoveClause { amountFigure(dollars: true).background { amountBlank(dollars: true) } }
        }
        MoveClause(glue: amount.isEmpty ? nil : String(localized: "of")) {
            blank(depositCoin.symbol + (depositSeller == nil ? "." : ""), ink: MoveSentence.settledInk, .depositCoin,
                  label: Text("\(depositCoin.symbol), change"))
        }
        if depositSeller != nil {
            MoveClause(glue: String(localized: "on")) {
                blank(network.name + ".", ink: MoveSentence.settledInk, .depositNetwork, label: Text("On \(network.name), change"))
            }
        }
    }

    /// The seller for the picked network; nil until one a card can buy on is picked.
    private var depositSeller: CardOnramp.Seller? {
        // Only where this phone can use the account (§1442k): a network
        // carried over from another verb may not be one.
        networkPicked && depositNetworks.contains(network) ? CardOnramp.seller(chainId: network.chainId) : nil
    }

    /// Your networks a card can buy on, most held first.
    private var depositNetworks: [Op.Network] {
        networksByWorth.filter { !$0.isTest && CardOnramp.seller(chainId: $0.chainId) != nil }
    }

    /// What a card buys, on each network a card buys on (prd §1910): the
    /// token and the network in one pick, the seller under each.
    private var depositCoinList: some View {
        let choices = depositNetworks.flatMap { n in
            CardOnramp.Coin.allCases.map { coin in
                MoveTokenChoice(id: "\(n.chainId)|\(coin.rawValue)", symbol: coin.symbol, network: n.name, badge: Self.networkMark(n),
                                sub: CardOnramp.seller(chainId: n.chainId)?.name,
                                picked: depositSeller != nil && n == network && coin == depositCoin) {
                    // One transaction is one network, as the network blank says.
                    if n != network, !items.isEmpty {
                        say(String(localized: "One transaction is one network. Sign this one first"))
                    } else {
                        pick {
                            switchNetwork(n)
                            depositCoin = coin
                        }
                    }
                }
            }
        }
        return MoveTokenGrid(places: [MoveTokenPlace(id: "card", choices: choices)])
    }

    /// Under the sentence: the whole address, to check against the seller's
    /// page, and the one line saying what that page does.
    /// Buy's lines under its rows: where it arrives and who takes the card
    /// (`ledgerRows`). The address is copied for a seller whose page cannot
    /// take it, said when the button is tapped.
    @ViewBuilder private var depositLine: some View {
        if depositSeller != nil { ledger(door: false) }
    }

    /// Dollars, and the one network a card can buy on picked when there is
    /// only one.
    private func enterDeposit() {
        if !inDollars { amount = "" }
        inDollars = true
        if depositSeller == nil, items.isEmpty, depositNetworks.count == 1, let only = depositNetworks.first { switchNetwork(only) }
    }

    /// The seller's page (prd §1599). Stripe's cannot take the address, so it
    /// is copied first and the hint says where it goes; Ramp's is handed it.
    private func deposit() {
        guard let seller = depositSeller else {
            say(String(localized: "Pick a network first"))
            withAnimation(DS.Motion.standard) { open = .depositNetwork }
            return
        }
        // The demo's address holds no key (§1475), so nothing is bought into it.
        if YourAccountDemo.isDemo(account) { say(YourAccountDemo.actsLater); return }
        guard let url = CardOnramp.url(depositCoin, chainId: network.chainId, address: account, dollars: amount) else { return }
        focus = nil
        DSHaptic.tap()
        if !seller.takesAddress {
            DSPasteboard.copy(account)
            say(String(localized: "Address copied. Paste it on \(seller.name)'s page."), seconds: 6)
        }
        #if DEBUG
        NSLog("moveDeposit| %@ | %@ on %@ | %@", seller.name, depositCoin.symbol, network.name, url.absoluteString)
        #endif
        // The page covers Move, so the hint is read first.
        Task { @MainActor in
            if !seller.takesAddress { try? await Task.sleep(for: .milliseconds(1200)) }
            CardOnrampDoor.open(url)
        }
    }

    @ViewBuilder private var buyClauses: some View {
        // **"SPEND $25 ON A GIFT CARD AT AMAZON WITH USDC ON BASE." (prd
        // §1791).** Only what is picked is said; the figure is typed in its
        // row. The category is a way to the merchant and leaves the
        // sentence once one is picked; its row keeps it.
        // **"BUY A $50 AMAZON CARD WITH USDC ON BASE." (prd §1897 item 8,
        // retiring §1599's "Spend … on a gift card at …" on Buy's page).**
        // Only what is picked is said; the category is a way to the
        // merchant and leaves the sentence once one is picked.
        if !buyBare {
            MoveClause { word(buyArticle, ink: DS.textPrimary) }
            if !amount.isEmpty {
                MoveClause { amountFigure(dollars: true).background { amountBlank(dollars: true) } }
            }
            if let product = buyProduct {
                MoveClause {
                    blank(BitrefillBuy.shortName(product.name), ink: MoveSentence.settledInk, .merchant, label: Text("Pick a merchant"))
                }
            } else if let group = buyGroup {
                // The category is a way to the merchant (prd §1897 item 6): its
                // step reports it, the sentence never says it.
                blank(group.title, ink: MoveSentence.settledInk, .group, label: Text("Pick a category"))
                    .frame(width: 0, height: 0)
                    .hidden()
            }
            MoveClause { word(buyThing + (with == nil && !networkPicked ? "." : ""), ink: DS.textPrimary) }
            // What pays is a choice (prd §1666): USDC on Base as it is, ETH or
            // USDC on Base or Ethereum swapped into it first.
            if let with {
                MoveClause(glue: String(localized: "with")) {
                    blank(with.token.symbol + (networkPicked ? "" : "."), ink: MoveSentence.settledInk, .with, label: Text("Pick what pays"))
                }
            }
            if networkPicked {
                MoveClause(glue: String(localized: "on")) {
                    blank(network.name + ".", ink: MoveSentence.settledInk, .network, label: Text("On \(network.name), change"))
                }
            }
        }
    }

    /// "a" or "an" before what the card is (an Amazon card, a $50 card).
    private var buyArticle: String {
        // A figure is said as its number: "an $8", "an $11", "an $80" card.
        if !amount.isEmpty {
            let whole = amount.split(separator: ".").first.map(String.init) ?? amount
            let spoken = whole.hasPrefix("8") || whole == "11" || whole == "18" || (whole.count == 5 && whole.hasPrefix("11"))
                || (whole.count == 5 && whole.hasPrefix("18"))
            return spoken ? String(localized: "an") : String(localized: "a")
        }
        let next: String = buyProduct.map { BitrefillBuy.shortName($0.name) } ?? buyThing
        let vowel = next.first.map { "aeiouAEIOU".contains($0) } ?? false
        return vowel ? String(localized: "an") : String(localized: "a")
    }

    /// "card", "top-up", "eSIM": what Buy's gift card is.
    private var buyThing: String {
        switch buyProduct?.type {
        case "refills": String(localized: "top-up")
        case "esims": String(localized: "eSIM")
        default: String(localized: "card")
        }
    }

    /// "a gift card", "a top-up", "an eSIM": what Spend buys, with its article.
    private var buyNoun: String {
        switch buyProduct?.type {
        case "refills": String(localized: "a top-up")
        case "esims": String(localized: "an eSIM")
        default: String(localized: "a gift card")
        }
    }

    /// Bitrefill's categories folded to seven, each with the cards people
    /// know it by; a pick keeps a merchant only if it stands in the group.
    private var groupList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(BitrefillBuy.Group.allCases, id: \.self) { g in
                // One line a row (review item 15): the merchants are the
                // next step's list, never a subtext here.
                listRow(g.title, symbol: g.glyph, picked: buyGroup == g) {
                    pick {
                        buyGroup = g
                        if let p = buyProduct, BitrefillBuy.group(of: p) != g { buyProduct = nil }
                    }
                    Task { await seedGroup(g) }
                }
            }
        }
    }

    /// What you already pay, then Bitrefill's popular cards in the group (or
    /// every group), then what a typed word finds. Popularity is Bitrefill's
    /// own order (measured: the search answers its top 25, no paging).
    private var merchantList: some View {
        let q = search.trimmingCharacters(in: .whitespaces)
        let everything = Self.dedupe(popular + foundProducts)
        let pool = buyGroup.map { BitrefillBuy.products(in: $0, of: everything) } ?? everything.filter(\.buyable)
        let spend = q.isEmpty ? BitrefillBuy.whereYouSpend(spendNames, in: pool) : []
        let rows = (q.isEmpty ? pool : BitrefillBuy.search(q, in: everything.filter(\.buyable)))
            .filter { p in !spend.contains { $0.id == p.id } }
        return VStack(alignment: .leading, spacing: 0) {
            if !spend.isEmpty {
                listHeader(String(localized: "Where you spend"), first: true)
                MoveDeckGrid { ForEach(spend) { merchantTile($0) } }
                listHeader(buyGroup.map { String(localized: "\($0.title) · popular") } ?? String(localized: "Popular"))
            }
            // Merchants at Home's app-icon size (prd §1904 item 11).
            MoveDeckGrid { ForEach(rows.prefix(60)) { merchantTile($0) } }
            if rows.isEmpty, spend.isEmpty, needsBitrefillSignIn {
                // Face ID only on this press, never on picking Spend (user,
                // 2026-11-02: "Face id happening before I press anything").
                // No Bitrefill account exists or is made: the account signs
                // once and Bitrefill answers for two hours (user, 2026-11-02:
                // "people don't create a bitrefill account").
                listRow(String(localized: "Show gift cards"),
                        sub: String(localized: "Face ID once, good for two hours"), symbol: "faceid") {
                    Task { await readCatalogue(retry: true) }
                }
            } else if rows.isEmpty, spend.isEmpty {
                HStack(spacing: DS.Space.s2) {
                    if buyReading { DSSpinner() }
                    Text(verbatim: buyReading ? String(localized: "Asking Bitrefill")
                         : buyFailure ?? (q.isEmpty ? String(localized: "Nothing here yet") : String(localized: "Nothing named \(q)")))
                        .dsText(.body20).foregroundStyle(buyFailure != nil && !buyReading ? DS.attentionInk : DS.textSecondary)
                }
                .frame(minHeight: DSFeed.headHeight)
                if buyFailure != nil, !buyReading {
                    listRow(String(localized: "Try again"), symbol: "arrow.clockwise") {
                        Task { await readCatalogue(retry: true) }
                    }
                }
            }
        }
    }

    /// A place over its networks (prd §1904 item 8): your public account,
    /// your private balance, white at the row's size.
    private func placeHeader(_ text: String, ink: Color = DS.textPrimary) -> some View {
        Text(verbatim: text)
            .dsText(.heading20)
            .foregroundStyle(ink)
            .frame(minHeight: 36, alignment: .bottomLeading)
            .accessibilityAddTraits(.isHeader)
    }

    /// A section's title in a deck list (prd §1916): 17 semibold, white,
    /// 24 above it.
    private func listHeader(_ text: String, first: Bool = false, quiet: Bool = false) -> some View {
        // One head for every Move list: the token list's (prd §1985).
        // **ONE AIR OVER EVERY SECTION, ONE GAP UNDER ITS NAME (prd §2019,
        // the polish pass: 66pt over the first, 39pt between, and 18pt or
        // 12pt to the first row):** `MoveDeck.sectionAir` and `headGap`.
        MoveListHeader(text: text, first: first, quiet: quiet)
    }

    private func merchantTile(_ p: BitrefillBuy.Product) -> some View {
        let name = Self.merchantName(BitrefillBuy.shortName(p.name))
        return MoveDeckTile(title: name, picked: buyProduct?.id == p.id) {
            pick {}
            Task { await chooseProduct(p) }
        } face: {
            if let brand = Self.merchantMark(name) {
                BridgeIcon(name: brand, size: DS.Face.seat, circular: true)
            } else {
                MoveRowMark(token: name, size: DSHomeCircleMetrics.face)
            }
        }
    }

    /// The mark a merchant wears: its name as Bitrefill writes it (less the
    /// country), else its first word, the company ("Delta Air Lines",
    /// "Target Canada"); a name with neither keeps its letters (prd §1481).
    /// "Amazon.com" is Amazon when the bare name has a mark: the mark and a
    /// label that fits (spec item 47, 2026-12-09). Hotels.com, with no
    /// mark of its own, keeps its name.
    static func merchantName(_ name: String) -> String {
        for web in [".com", ".co.uk", ".ca"] where name.lowercased().hasSuffix(web) {
            let bare = String(name.dropLast(web.count))
            if merchantMark(bare) != nil { return bare }
        }
        return name
    }

    static func merchantMark(_ name: String) -> String? {
        if let hit = SubscriptionFace.mark(for: name) { return hit }
        guard let first = name.split(separator: " ").first.map(String.init),
              first.count >= 3, first != name else { return nil }
        return SubscriptionFace.mark(for: first)
    }

    static func dedupe(_ products: [BitrefillBuy.Product]) -> [BitrefillBuy.Product] {
        var seen = Set<String>()
        return products.filter { seen.insert($0.id).inserted }
    }

    /// Spend picked: USDC on Base pays when there is any, else what pays and
    /// is worth most (prd §1666); the popular list is read, and the names
    /// Casberi knows you pay are matched against it.
    private func enterBuy() {
        inDollars = true
        if with.map({ SpendTopUp.pays($0.token, on: network) }) != true {
            let payers = networksByWorth.flatMap { n in
                (heldBy[n.chainId] ?? []).filter { SpendTopUp.pays($0.token, on: n) }.map { (net: n, held: $0) }
            }
            if let pick = payers.first(where: { SpendTopUp.direct($0.held.token, on: $0.net) })
                ?? payers.max(by: { ($0.held.usd ?? 0) < ($1.held.usd ?? 0) }) {
                switchNetwork(pick.net)
                with = pick.held
            } else {
                switchNetwork(BitrefillX402.network)
            }
        }
        networkPicked = true
        spendNames = Self.spendNames()
        if bitrefillOpen { Task { await readCatalogue() } }
    }

    /// Bitrefill answers without a Face ID: the demo's catalogue, the DEBUG
    /// sample, or a sign-in still inside its two hours. Otherwise nothing
    /// asks it until the merchant list's Show gift cards row is pressed.
    private var bitrefillOpen: Bool {
        YourAccountDemo.isOn || BitrefillX402.sample || BitrefillX402.signedIn
    }

    /// The merchant list leads with Show gift cards: nothing read, nothing reading,
    /// nothing refused.
    private var needsBitrefillSignIn: Bool {
        !bitrefillOpen && popular.isEmpty && !buyReading && buyFailure == nil
    }

    /// Bitrefill's popular cards, read once per visit; the first read signs
    /// in. A refusal stays in the merchant list (`buyFailure`) with Try
    /// again: flashed and then dropped, it left every category reading
    /// "Nothing here yet" (user, 2026-11-02: "no matter which category i
    /// choose").
    private func readCatalogue(retry: Bool = false) async {
        if let running = catalogueRead { await running.value; return }
        guard popular.isEmpty, let account = buyAccount else { return }
        let read = Task { @MainActor in
            buyReading = true
            defer { buyReading = false }
            do {
                popular = try await BitrefillX402.search("", account: account)
                buyFailure = nil
                // A place not among the popular is searched by name, a few.
                let unmatched = spendNames.filter { BitrefillBuy.whereYouSpend([$0], in: popular).isEmpty }.prefix(4)
                for name in unmatched {
                    let key = BitrefillBuy.stem(name)
                    guard key.count >= 3, let hits = try? await BitrefillX402.search(key, account: account) else { continue }
                    foundProducts = Self.dedupe(foundProducts + hits)
                }
            } catch {
                let failure = error as? Chain.Failure
                buyFailure = failure?.message ?? error.localizedDescription
                if !retry { say(buyFailure ?? "", failure: true, seconds: 6, from: failure?.from) }
            }
        }
        catalogueRead = read
        await read.value
        catalogueRead = nil
        // A category tap seeds after the read; Try again seeds the one picked.
        if retry, buyFailure == nil, let group = buyGroup { await seedGroup(group) }
    }

    /// Spending's places, the subscriptions, and what was bought here before.
    static func spendNames() -> [String] {
        var names = SpendingReading.shared.reading.places.map(\.name)
        names += SubscriptionsReading.shared.items.map(\.name)
        if let context = SharedStore.live?.mainContext {
            names += IngestSupport.thingsByRef(context, source: "Bitrefill").values
                .filter { $0.isLive && BitrefillFetch.isOrderRef($0.sourceRef) }
                .sorted { $0.capturedAt > $1.capturedAt }
                .compactMap(\.transferCounterparty)
        }
        var seen = Set<String>()
        return names.filter { seen.insert(BitrefillBuy.stem($0)).inserted }
    }

    /// A group's seed searches, once, so the list is more than the popular
    /// cards that happen to fall in it.
    private func seedGroup(_ g: BitrefillBuy.Group) async {
        // The popular read signs in; a seed search started beside it would
        // ask for a second Face ID, and one after its refusal would fail the
        // same way, silently.
        if let running = catalogueRead { await running.value }
        guard buyFailure == nil, bitrefillOpen, let account = buyAccount else { return }
        for word in g.searches {
            guard let hits = try? await BitrefillX402.search(word, account: account) else { continue }
            foundProducts = Self.dedupe(foundProducts + hits)
        }
    }

    /// Typing in the merchant list asks Bitrefill after a pause.
    private func searchMerchants() async {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2, bitrefillOpen, let account = buyAccount else { return }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        buyReading = true
        defer { buyReading = false }
        do {
            let hits = try await BitrefillX402.search(text, account: account)
            guard !Task.isCancelled else { return }
            buyFailure = nil
            foundProducts = Self.dedupe(foundProducts + hits)
        } catch {
            // With no catalogue the refusal is the sign-in's, and it is the
            // list's to say; past it, a word that failed is "Nothing named".
            guard !Task.isCancelled, popular.isEmpty else { return }
            buyFailure = (error as? Chain.Failure)?.message ?? error.localizedDescription
        }
    }

    /// A merchant picked: its group follows, its packages are read, and the
    /// amount opens on a value it sells.
    private func chooseProduct(_ p: BitrefillBuy.Product) async {
        withAnimation(DS.Motion.standard) {
            buyProduct = p
            buyGroup = BitrefillBuy.group(of: p)
        }
        guard let account = buyAccount else { return }
        if let full = try? await BitrefillX402.detail(p, account: account) {
            withAnimation(DS.Motion.standard) { buyProduct = full }
            foundProducts = foundProducts.map { $0.id == full.id ? full : $0 }
            popular = popular.map { $0.id == full.id ? full : $0 }
            let typed = buyValue
            if typed.map({ full.package(for: $0) == nil }) ?? true, let v = full.suggestedValue {
                amount = BitrefillBuy.Product.valueText(v)
            }
        }
    }

    private var buyValue: Double? { Double(amount.replacingOccurrences(of: ",", with: ".")) }

    /// The USDC the card costs, in base units, once the detail priced it.
    private var buyPackage: BitrefillBuy.Product.Package? {
        guard let p = buyProduct, let v = buyValue else { return nil }
        return p.package(for: v)
    }

    /// What the card costs in USDC base units, once the detail priced it.
    private var buyCost: String? {
        buyPackage.flatMap { Op.baseUnits(BitrefillBuy.Product.valueText($0.price), decimals: 6) }
    }

    /// What Spend sells first when it does not pay in USDC on Base (prd
    /// §1666), at the token's last price with the room the swap keeps.
    private var buySells: String? {
        guard let with, let cost = buyCost, !Self.paysBuy(with, on: network) else { return nil }
        return SpendTopUp.estimate(cost: cost, held: with, on: network)
    }

    private var buyReady: Bool {
        guard verb == .buy, buyProduct?.needsPhoneNumber != true, let with, SpendTopUp.pays(with.token, on: network),
              let cost = buyCost else { return false }
        if Self.paysBuy(with, on: network) { return Op.atMost(cost, left(with)) }
        return buySells.map { Op.atMost($0, left(with)) } ?? false
    }

    /// Why Buy is grey, in a sentence.
    private var buyMissing: String? {
        guard verb == .buy else { return nil }
        if !buyAvailable { return String(localized: "Make your account first") }
        if with == nil {
            if heldBy[network.chainId] == nil { return String(localized: "Reading…") }
            return unread.contains(Op.base.chainId) ? readFailedWords([Op.base.chainId])
                : String(localized: "You have no ETH or USDC on Base or Ethereum")
        }
        if buyProduct == nil { return String(localized: "Pick a merchant") }
        // Said before the tap, not refused at it (prd §1586).
        if buyProduct?.needsPhoneNumber == true { return String(localized: "Top-ups need a phone number, which Buy can't send yet") }
        if let p = buyProduct, let v = buyValue, let why = p.refusal(v) { return why }
        if amount.isEmpty { return String(localized: "Type an amount first") }
        if let with, !Self.paysBuy(with, on: network), buyCost != nil, buySells == nil {
            return String(localized: "No price for \(with.token.symbol) yet")
        }
        if !buyReady { return String(localized: "More than you have") }
        return nil
    }

    /// The grey line in sentence case: whichever part leads ("you have …"
    /// alone, before a card is picked) starts with a capital (prd §1616
    /// item 10).
    static func lineCase(_ line: String) -> String {
        guard let first = line.first else { return line }
        return first.uppercased() + line.dropFirst()
    }

    /// "Costs $52.50 · you have 312.40 USDC": what the card costs, and what
    /// is there to pay it.
    private var buyPrint: [String] {
        var parts: [String] = []
        if let package = buyPackage, let p = buyProduct {
            // A card that costs its face value says it once: the amount
            // above already reads "$25" (prd §2076 item 11).
            if package.price != buyValue || package.currency != p.currency {
                parts.append(String(localized: "Costs \(BitrefillBuy.money(package.price, currency: package.currency))"))
            }
            if p.needsPhoneNumber { parts.append(String(localized: "needs a phone number")) }
        }
        // Anything but USDC on Base is swapped into it first (prd §1666).
        if let with, let sells = buySells {
            parts.append(String(localized: "swaps about \(Op.spoken(sells, decimals: with.token.decimals)) \(with.token.symbol) to USDC on Base first"))
        }
        // Once ready, the From side says what leaves; what is left is the
        // keys' line while typing, not a stray row under the sides.
        if let with, !(sidesShown && (deckReady || stage != nil)) { parts.append(String(localized: "you have \(Op.spoken(left(with), decimals: with.token.decimals)) \(with.token.symbol)")) }
        return parts
    }

    /// **BUY (prd §1473).** The invoice is created only now, never while
    /// browsing; the account signs the USDC authorization at Face ID; then
    /// Bitrefill delivers and the card lands in Wallet.
    private func buyNow() {
        guard stage == nil, let product = buyProduct, let value = buyValue, let package = buyPackage,
              let account = buyAccount, buyReady else {
            if let buyMissing { say(buyMissing) }
            return
        }
        guard !product.needsPhoneNumber else {
            say(String(localized: "Top-ups need a phone number, which Buy can't send yet"), failure: true)
            return
        }
        let spoken = Op.spoken(Op.baseUnits(BitrefillBuy.Product.valueText(package.price), decimals: 6) ?? "0", decimals: 6)
        let reason = BitrefillBuy.faceWords(spoken: spoken, value: product.money(value), product: product)
        let net = network
        // Anything but USDC on Base is swapped into it first (prd §1666); a
        // card paid that way rounds nothing up: its dollars land on Base.
        let topUp = with.flatMap { Self.paysBuy($0, on: net) ? nil : $0 }
        // The demo's address holds no key (§1475): nothing is swapped from it.
        if topUp != nil, YourAccountDemo.isDemo(account) { say(YourAccountDemo.actsLater); return }
        let cost = buyCost
        let roundUp = topUp == nil ? roundUpStep : nil
        stage = .preparing
        delivering = false
        Task { @MainActor in
            // What was swapped before Bitrefill was asked: a failure after it
            // says the USDC is on Base and nothing was paid (prd §1988).
            var swapped: String?
            // Face ID reached for the payment: past it, "nothing was paid" is
            // not ours to say (prd §1988).
            let paySigned = SignedFlag()
            do {
                if let topUp, let cost {
                    toppingUp = true
                    let swap = try await SpendTopUp.swap(cost: cost, held: topUp, on: net, account: account)
                    let sold = Op.spoken(swap.amount, decimals: topUp.token.decimals) + " " + topUp.token.symbol
                    let why = String(localized: "Swap \(sold) for USDC on Base, to pay for a \(product.money(value)) \(BitrefillBuy.shortName(product.name)) \(product.noun)")
                    _ = try await Self.spend([.swap(swap)], on: net, account: account, roundUp: nil, reason: why,
                                             said: { line in await MainActor.run { say(line) } }) { s in
                        await MainActor.run { advance(to: s) }
                    }
                    stage = .landing
                    // The dollars read on Base before Bitrefill is asked: from
                    // Ethereum, Across fills in seconds to minutes.
                    guard await SpendTopUp.arrived(cost: cost, account: account) else {
                        throw Chain.Failure(message: String(localized: "Your USDC has not reached Base yet. Spend again once it has"))
                    }
                    toppingUp = false
                    Tokens.remember(Op.dollar(on: Op.base), on: Op.base)
                    swapped = String(localized: "Swapped \(sold) on \(net.name) first")
                }
                // Never more than the price shown (prd §1988): a dollar price
                // only (a euro card's price is in euros), with 1% for rounding.
                let ceiling: String? = package.currency.uppercased() == "USD"
                    ? Op.baseUnits(BitrefillBuy.Product.valueText((package.price * 1.01 * 100).rounded(.up) / 100), decimals: 6) : nil
                let invoice = try await BitrefillX402.buy(product: product, value: value, account: account, reason: reason,
                                                          expectedUnits: ceiling) { s in
                    if s == .signing || s == .sending { await paySigned.mark() }
                    await MainActor.run { advance(to: s) }
                }
                stage = .landing
                delivering = true
                // Paid: its change is counted, bought by a later send (prd §1561).
                // A Buy carries no call of ours: its change is owed to the next send (prd §1690).
                if let roundUp {
                    RoundUpsPot.owed = roundUp.carry
                    RoundUpsLedger.add(words: reason, change: RoundUpsPot.dollars(roundUp.change),
                                       to: BitrefillBuy.shortName(product.name), amount: spoken + " USDC")
                }
                chrome.refreshRooms()
                let standing = await BitrefillX402.awaitDelivery(invoiceID: invoice.id, account: account)
                let landed = BitrefillX402.land(invoice: invoice, product: product, value: value, delivered: standing?.delivered == true,
                                                failed: standing?.failed == true)
                stage = nil
                delivering = false
                var made = Self.buyReceipt(product: product, value: value, invoice: invoice, net: Op.base,
                                           delivered: standing?.delivered == true, failed: standing?.failed == true, landed: landed)
                if let swapped { made.detail = swapped + " · " + made.detail }
                withAnimation(DS.Motion.standard) {
                    amount = ""
                    buyProduct = nil
                    receipt = made
                }
                // **SUCCESS ONLY FOR A CARD THAT ARRIVED (prd §1586, §83).** A
                // card Bitrefill could not deliver is felt as a refusal and
                // rains nothing; one still on its way is a plain tap.
                if standing?.delivered == true {
                    DSHaptic.success()
                    chrome.rain(sources: ["Wallet"])
                } else if standing?.failed == true {
                    DSHaptic.failure()
                } else {
                    DSHaptic.tap()
                }
                await readNetwork()
            } catch let failure as Chain.Failure {
                stage = nil
                delivering = false
                toppingUp = false
                #if DEBUG
                NSLog("moveBuy: failed %@", failure.message)
                #endif
                if await paySigned.value {
                    say(String(localized: "The payment may have gone. Check your Activity before buying again") + " · " + failure.message,
                        failure: true, seconds: 8, from: failure.from)
                } else if let swapped {
                    say(swapped + ". " + String(localized: "Your USDC is on Base; nothing was paid") + " · " + failure.message,
                        failure: true, seconds: 8, from: failure.from)
                } else {
                    say(MoveFailure.words(failure.message, moved: .nothing, next: failure.next), failure: true, seconds: 6, from: failure.from)
                }
            } catch {
                stage = nil
                delivering = false
                toppingUp = false
                #if DEBUG
                NSLog("moveBuy: not paid %@", String(describing: error))
                #endif
                if await paySigned.value {
                    say(String(localized: "The payment may have gone. Check your Activity before buying again"), failure: true, seconds: 8)
                } else if let swapped {
                    say(swapped + ". " + String(localized: "Your USDC is on Base; nothing was paid"), failure: true, seconds: 8)
                } else {
                    say(String(localized: "Not paid"), failure: true)
                }
            }
        }
    }

    /// "Bought a $50 Delta gift card with 52.50 USDC on Base." and where it is.
    static func buyReceipt(product: BitrefillBuy.Product, value: Double, invoice: BitrefillBuy.Invoice, net: Op.Network,
                           delivered: Bool, failed: Bool, landed: Thing?) -> Receipt {
        typealias Line = Receipt.Line
        let name = BitrefillBuy.shortName(product.name)
        let lines = [Line(glue: nil, text: String(localized: "a \(product.money(value)) \(name) \(product.noun)")),
                     Line(glue: String(localized: "with"), text: Op.spoken(invoice.priceUnits, decimals: 6) + " USDC"),
                     Line(glue: String(localized: "on"), text: net.name + ".")]
        let detail = failed ? String(localized: "Bitrefill could not deliver it · it will refund the wallet that paid")
            : delivered ? String(localized: "Delivered · in Wallet")
            : String(localized: "Paid · Bitrefill is still delivering · it lands in Wallet")
        return Receipt(past: String(localized: "Bought"), lines: lines, detail: detail,
                       link: landed.map { URL(string: "casberi://thing/\($0.id.uuidString)") } ?? nil,
                       linkName: landed == nil ? nil : "Wallet",
                       linkTitle: landed == nil ? nil : String(localized: "Open the \(product.noun)"))
    }

    // MARK: - DEBUG drafts

    /// A swap filled in from "<amount>|<SELL>|<BUY>[@<Network>]": the
    /// "Get ETH" door's, and DEBUG's `-moveSwapDraft`. Outside `#if DEBUG`,
    /// since Release reaches it through the door.
    private func swapDraft(_ swap: String) {
        let parts = swap.split(separator: "|").map(String.init)
        verb = .swap
        networkPicked = true
        if parts.count > 1, let h = held.first(where: { $0.token.symbol == parts[1] }) { with = h }
        // "<BUY>@<Network>": the token arrives on another network (prd §1555).
        let target = parts.count > 2 ? parts[2].split(separator: "@", maxSplits: 1).map(String.init) : []
        let buyName = target.first ?? (with?.token.symbol == "ETH" ? "USDC" : "ETH")
        buyOn = target.count > 1 ? Op.networks.first { $0.name.lowercased() == target[1].lowercased() } : nil
        // The list's own entry first; one it does not carry only by name.
        buy = listed.first { $0.token.symbol == buyName && $0.onList }
            ?? listed.first { $0.token.symbol == buyName }
            ?? held.first { $0.token.symbol == buyName }.map { Tokens.Listed(token: $0.token, name: $0.token.symbol, onList: true) }
        // On another network the token is that network's (prd §1566), read off its list.
        if let on = buyOn, on != network {
            let from = network
            let mine = buy
            buy = mine.flatMap { equivalent($0.token, from: from, to: on) }
            Task { @MainActor in
                if listedBy[on.chainId] == nil { listedBy[on.chainId] = await Tokens.list(on) }
                let list = listedBy[on.chainId] ?? []
                if buy == nil || buy?.token.symbol != buyName {
                    buy = mine.flatMap { equivalent($0.token, from: from, to: on) }.flatMap { $0.token.symbol == buyName ? $0 : nil }
                        ?? list.first { $0.token.symbol == buyName && $0.onList } ?? list.first { $0.token.symbol == buyName }
                }
                NSLog("moveSwapDraft: %@ arrives as %@ (%@)", on.name, buy?.token.symbol ?? "-", buy?.token.contract ?? "ETH")
            }
        }
        amount = parts.first ?? ""
        inDollars = false
        NSLog("moveSwapDraft: %@ %@ for %@ on %@", amount, with?.token.symbol ?? "-", buy?.token.symbol ?? "-", buyOn?.name ?? network.name)
    }

    #if DEBUG || TESTS
    /// A launch hook, or a row of the Tests page, fills the sentence, so the lists are read before it.
    static var drafting: Bool {
        ["phoneTestTacit", "tacitReelSample", "peerSendTo", "moveWarnProbe", "moveWhenDraft", "moveSwapDraft", "moveSendDraft", "moveBuyDraft", "moveSweepDraft", "moveDepositDraft"]
            .contains { UserDefaults.standard.string(forKey: $0)?.isEmpty == false }
    }

    /// `-moveSwapDraft "<amount>|<SELL>[|<BUY>]"` and `-moveSendDraft
    /// "<amount>|<to>"`: the sentence filled, because a `simctl`-booted
    /// simulator drops typed characters (prd §1424, §1438). Both given: the
    /// swap is Added once the pools price it, and the send fills the next sentence.
    private func draft() {
        let d = UserDefaults.standard
        // The phone tests' two Tacit pages with no door on the chrome
        // (`PhoneTests`): the swap into TAC and a farm deposit.
        if let tacit = d.string(forKey: "phoneTestTacit"), !tacit.isEmpty {
            open = nil
            if tacit == "swap" { verb = .swap; tacitSwapTo = "TAC" } else if let lp = TacitAccount.shared.reading?.farmed?.first?.lpAsset {
                verb = .lend; tacitFarmJoin = [lp, "TAC/ETH"]
            }
            return
        }
        #if DEBUG
        // `-tacitReelSample back|pay|out|payto|to|shield|swap|join|receive|earn` (prd §1983): back to public or a
        // private send, finished, or Send's To with a saved Tacit address
        // and Again; for recording, where no co-signer opens the account.
        if let reel = d.string(forKey: "tacitReelSample"), !reel.isEmpty {
            let maya = TacitOut.reelAddress
            switch reel {
            case "back":
                TacitOut.shared.sample(tac: 5, payTo: nil)
                tacitOutOpen = true
            case "pay":
                AddressBook.shared.remove(maya)
                TacitOut.shared.sample(tac: 25, payTo: maya)
                tacitPayTo = maya
                tacitOutOpen = true
            case "shield":
                tacitOpen = true
            // The pages before they are sent (2026-12-15): back to public, to
            // another Tacit account, a swap into TAC and a farm deposit.
            case "out", "payto":
                tacitAgainAmount = "5"
                tacitPayTo = reel == "payto" ? maya : nil
                tacitOutOpen = true
            case "swap":
                verb = .swap
                tacitSwapTo = "TAC"
            case "join":
                verb = .lend
                if let lp = TacitAccount.shared.reading?.farmed?.first?.lpAsset { tacitFarmJoin = [lp, "TAC/ETH"] }
            case "receive":
                verb = .receive
            case "earn":
                verb = .lend
            default:
                _ = AddressBook.shared.setName("Maya", for: maya, networks: ["tacit"])
                TacitOut.sampleAgain(to: maya, tac: 25)
                verb = .send
                open = .to
            }
            NSLog("tacitReelSample: %@", reel)
            return
        }
        // `-moveWarnProbe first|lookalike|scam|sanctioned|newContract|fails`
        // (prd §1513): a sentence that draws that warning, off the demo's
        // table (or OFAC's first address); logs `moveWarn|` once checked.
        if let probe = d.string(forKey: "moveWarnProbe"), !probe.isEmpty {
            if probe == "newContract" {
                swapDraft("50|USDC|PEPE2")
            } else {
                let to: String = switch probe {
                case "lookalike": YourAccountDemo.imitator
                case "scam": YourAccountDemo.reported
                case "fails": YourAccountDemo.refusing
                case "sanctioned": MoveChecks.sanctions()?.addresses.sorted().first ?? YourAccountDemo.stranger
                default: YourAccountDemo.stranger
                }
                verb = .send
                sendDraft("5|\(to)|USDC")
            }
            NSLog("moveWarnProbe: %@", probe)
        }
        #endif
        if let swap = d.string(forKey: "moveSwapDraft"), !swap.isEmpty {
            swapDraft(swap)
            // The menu's pick opens the first list; a filled draft closes it.
            if !swap.hasPrefix("none") { Task { @MainActor in try? await Task.sleep(for: .seconds(2)); open = nil } }
            openBlankDraft()
            // `-moveWhenDraft open|now|<price>|<n>%` (prd §1673): answered once
            // the pair is there to answer it for.
            if let w = d.string(forKey: "moveWhenDraft"), !w.isEmpty { whenDraftPending = w }
        } else if d.string(forKey: "moveSendDraft")?.isEmpty == false {
            verb = .send
            sendDraft()
            openBlankDraft()
        } else if let peer = d.string(forKey: "peerSendTo"), !peer.isEmpty {
            // `-peerSendTo "<typed>" | "app:<id>[:<handle>[|<amount>]]" | "pick:<id>:<handle>[|<amount>]"`
            // (prd §2034): Send's To open with a handle typed, an app picked
            // first, or Peer's own Send raised on a handle.
            verb = .send
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                let parts = peer.split(separator: ":", maxSplits: 2).map(String.init)
                if parts.first == "app", parts.count > 1, let app = PeerApp(rawValue: parts[1]) {
                    // `app:<id>:<handle>|<amount>`: the handle left unpicked
                    // and a USDC amount typed, so Send's own page stands
                    // with the app as its To side.
                    let rest = (parts.count > 2 ? parts[2] : "").split(separator: "|", maxSplits: 1).map(String.init)
                    peerApp = app
                    if rest.count > 1 { sendDraft("\(rest[1])|\(rest[0])|USDC") } else { to = rest.first ?? ""; open = .to }
                } else if parts.first == "pick", parts.count > 2, let app = PeerApp(rawValue: parts[1]) {
                    let rest = parts[2].split(separator: "|", maxSplits: 1).map(String.init)
                    peerPick = PeerPick(app: app, handle: rest.first ?? "", amount: rest.count > 1 ? rest[1] : nil)
                } else {
                    to = peer == "open" ? "" : peer; open = .to
                }
                NSLog("peerSendTo: %@", peer)
            }
        } else if let buyDraft = d.string(forKey: "moveBuyDraft"), !buyDraft.isEmpty {
            verb = .buy
            self.buyDraft(buyDraft)
        } else if let deposit = d.string(forKey: "moveDepositDraft"), !deposit.isEmpty {
            // `-moveDepositDraft "<dollars>|<USDC|ETH>[@<network>]"` (prd §1599):
            // Buy filled; logs `moveDeposit|` with the page it would open.
            verb = .deposit
            let parts = deposit.split(separator: "@", maxSplits: 1).map(String.init)
            let fields = parts[0].split(separator: "|").map(String.init)
            inDollars = true
            amount = fields.first ?? ""
            if fields.count > 1, let coin = CardOnramp.Coin(rawValue: fields[1].lowercased()) { depositCoin = coin }
            let named = parts.count > 1 ? Op.networks.first { $0.name.lowercased() == parts[1].lowercased() } : nil
            if let n = named ?? depositNetworks.first { switchNetwork(n) }
            open = nil
            if let seller = depositSeller,
               let url = CardOnramp.url(depositCoin, chainId: network.chainId, address: account, dollars: amount) {
                NSLog("moveDeposit| %@ | %@ on %@ | %@", seller.name, depositCoin.symbol, network.name, url.absoluteString)
            } else {
                NSLog("moveDeposit| none | %@ on %@", depositCoin.symbol, network.name)
            }
        } else if let sweep = d.string(forKey: "moveSweepDraft"), !sweep.isEmpty {
            // `-moveSweepDraft YES|1|5[@<network>]` (prd §1537): Sweep on
            // Base, or the named network, at that line; logs `moveSweep|`
            // once the pools have priced it.
            verb = .sweep
            let parts = sweep.split(separator: "@", maxSplits: 1).map(String.init)
            if let under = Int(parts[0]), DustSweep.choices.contains(under) { sweepUnder = under }
            let named = parts.count > 1 ? Op.networks.first { $0.name.lowercased() == parts[1].lowercased() } : nil
            switchNetwork(named ?? Op.base)
            open = nil
            NSLog("moveSweepDraft: under=%d", sweepUnder)
        }
        // `-moveDetails YES|raw` (prd §1509): Details open, or Raw
        // transaction, once the draft has settled its verb.
        if let shown = d.string(forKey: "moveDetails"), !shown.isEmpty {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                details = true
                receiptDetails = true
                if shown == "raw" { rawOpen = true }
                NSLog("moveDetails: %@ preview=%@", shown, shownPreview == nil ? "reading" : "ready")
            }
        }
    }

    /// `-moveRawProbe YES`: what Raw transaction shows, line by line.
    static func logRaw(_ p: Chain.Preview?) {
        guard let p else { NSLog("moveRaw| none"); return }
        let checked: String = switch p.checked {
        case .lands: "lands"
        case .returnsAtLeast(let u, let t): "atLeast \(u) \(t.symbol)"
        case .fails(let call, let token, let reason): "fails call=\(call.map(String.init) ?? "-") token=\(token ?? "-") \(reason ?? "-")"
        case .notChecked: "notChecked"
        }
        NSLog("moveRaw| route=%@ nonce=%@ fee=%@ checked=%@", String(describing: p.route), p.nonce.map { String($0) } ?? "-",
              p.feeWei ?? "-", checked)
        NSLog("moveRaw| %@=%@ bytes=%d digest=%@ refusal=%@", p.hashKind.label, p.hash.map(YourAccountPreview.hex) ?? "-",
              p.callData.count, YourAccountPreview.hex(YourAccountPreview.calldataDigest(p.callData)), p.refusal ?? "-")
        for (n, step) in p.words.enumerated() {
            NSLog("moveRaw| %d %@%@", n + 1, step.words, step.detail.map { " — " + $0 } ?? "")
        }
    }

    /// `-moveBuyDraft "<merchant>[|<amount>]"`: Buy filled, because no
    /// headless run can make the taps (prd §1473). Logs `moveBuyDraft:`.
    private func buyDraft(_ draft: String) {
        let parts = draft.split(separator: "|").map(String.init)
        Task { @MainActor in
            for _ in 0..<60 where popular.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
            let name = parts.first ?? ""
            var pool = popular + foundProducts
            if BitrefillBuy.search(name, in: pool).isEmpty, let account = YourAccountKey.address ?? (BitrefillX402.sample ? "0x0" : nil) {
                pool += (try? await BitrefillX402.search(name, account: account)) ?? []
            }
            guard let product = BitrefillBuy.search(name, in: pool).first else {
                NSLog("moveBuyDraft: nothing named %@ among %d", name, pool.count); return
            }
            await chooseProduct(product)
            if parts.count > 1, !parts[1].isEmpty { amount = parts[1] }
            // A third part opens a list: `group` or `merchant`.
            // Otherwise none: Buy opens on Tokens' list, and left open it
            // stood under the card and held the hold grey (walked 2026-12-10).
            open = parts.count > 2 ? (parts[2] == "group" ? .group : .merchant) : nil
            NSLog("moveBuyDraft: %@ %@ for %@ at %@ ready=%d missing=%@", amount, buyProduct?.noun ?? "-",
                  buyGroup?.title ?? "-", buyProduct?.name ?? "-", buyReady ? 1 : 0, buyMissing ?? "-")
        }
    }


    /// `-moveOpenBlank with|buy|to|amount`: once a draft has landed, open
    /// that row's list, as a tap would (the deck sweep's open lists).
    private func openBlankDraft() {
        guard let raw = UserDefaults.standard.string(forKey: "moveOpenBlank"), !raw.isEmpty else { return }
        let blank: Blank? = switch raw { case "with": .with; case "buy": .buy; case "to": .to; case "amount": .amount; default: nil }
        guard let blank else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            withAnimation(DS.Motion.standard) { open = blank }
            NSLog("moveOpenBlank: %@", raw)
        }
    }

    /// Lines are `;`-separated, each `<amount>|<to>[|<SYM>]` (`none` for one not yet picked); every line but
    /// the last is Added once its recipient resolves. A trailing
    /// `@<network>` sends on that network (`20|zac.zk.money|USDC@Ethereum`).
    private func sendDraft(_ given: String? = nil) {
        guard let given = given ?? UserDefaults.standard.string(forKey: "moveSendDraft"), !given.isEmpty else { return }
        // The suffix is the LAST "@", and only when a network answers to it:
        // a recipient may be written "@zac.zk.money".
        var draft = given
        if let at = given.lastIndex(of: "@"),
           let named = Op.networks.first(where: { $0.name.lowercased() == given[given.index(after: at)...].lowercased() }) {
            draft = String(given[..<at])
            switchNetwork(named)
        }
        let lines = draft.split(separator: ";").map { $0.split(separator: "|").map(String.init) }
        networkPicked = true
        Task { @MainActor in
            for _ in 0..<50 where held.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
            for (n, parts) in lines.enumerated() {
                // A token of "none" leaves From unpicked.
                if parts.count > 2, parts[2] == "none" {
                } else {
                    if parts.count > 2, let h = held.first(where: { $0.token.symbol == parts[2] }) { with = h }
                    if with == nil { with = held.first }
                }
                // "none" leaves that word unpicked, to show the sentence's gap.
                amount = parts.first == "none" ? "" : parts.first ?? ""
                inDollars = false
                to = parts.count > 1 && parts[1] != "none" ? parts[1] : ""
                // Filled, so the list the first open raised steps aside.
                open = nil
                NSLog("moveSendDraft: amount=%@ %@ to=%@", amount, with?.token.symbol ?? "-", to)
                guard n < lines.count - 1 else { break }
                for _ in 0..<50 where pendingItem == nil { try? await Task.sleep(for: .milliseconds(100)) }
                add()
                NSLog("moveSendDraft: added, %d in the transaction, to %@", items.count, resolved?.name ?? "-")
            }
        }
    }

    private func draftAddsTheSwap() {
        guard !drafted, UserDefaults.standard.string(forKey: "moveSwapDraft")?.isEmpty == false,
              UserDefaults.standard.string(forKey: "moveSendDraft")?.isEmpty == false else { return }
        drafted = true
        add()
        verb = .send
        sendDraft()
        NSLog("moveSwapDraft: added, %d in the transaction", items.count)
    }
    #endif
}

// MARK: - The running sentence's parts (prd §1466)

/// **ONE SIZE, ALWAYS (prd §1501, retiring §1479's pick-by-fit; user: "it
/// can go on more than one row"; "same for move it should be same size
/// regardless").** Every Move sentence and every screen of the create flow
/// is `MoveSentence.rung` (`heading34` since §1679). A clause that fits the line it would start keeps to it;
/// one that does not hops to the next line whole, as §1466 ruled; and a
/// clause wider than a whole line — "in iCloud Keychain.", "Round up each
/// move" — wraps inside itself (`MoveClauseLayout`), so nothing steps the
/// sentence down to make it fit. A single word wider than a line shrinks,
/// that word alone (measured: the widest Move draws, "1,234,567.89", is
/// 304pt of the phone's 348).
struct MoveFlow<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        // **ONE QUIET PARAGRAPH (prd §1888, user: "i don't like the way it
        // breaks up and looks like errors").** Every word is its own piece
        // (`moveFlat`), so the sentence fills each line as prose does
        // instead of hopping whole clauses to the next.
        FlowLayout(spacing: MoveSentence.rung.size * MoveSentence.wordSpace, lineSpacing: 0, breakGap: DS.Space.s4, fitsWide: true,
                   balances: true) { content() }
            .environment(\.moveRung, MoveSentence.rung)
            .environment(\.moveFlat, true)
    }
}

/// Inside `MoveFlow`: a clause hands the flow its words one by one.
private struct MoveFlatKey: EnvironmentKey {
    static let defaultValue = false
}

/// The rung the sentence is drawn at, set by `MoveFlow`; the floor outside one.
private struct MoveRungKey: EnvironmentKey {
    static let defaultValue: DSTextStyle = .heading34
}

extension EnvironmentValues {
    var moveRung: DSTextStyle {
        get { self[MoveRungKey.self] }
        set { self[MoveRungKey.self] = newValue }
    }
    var moveFlat: Bool {
        get { self[MoveFlatKey.self] }
        set { self[MoveFlatKey.self] = newValue }
    }
}

/// A field or a glyph that must wear the sentence's size reads it here.
struct MoveRungReader<Content: View>: View {
    @Environment(\.moveRung) private var rung
    @ViewBuilder let content: (DSTextStyle) -> Content
    var body: some View { content(rung) }
}

/// A clause's pieces in one line when they fit the width offered, wrapped
/// inside it when they do not (prd §1501). Asked for its size with no width,
/// it answers with its one-line width, so the outer flow sees a clause as one
/// piece until the clause is wider than a whole line.
struct MoveClauseLayout: Layout {
    var spacing: CGFloat
    /// Less than a pixel: a piece measured to fit exactly still fits when
    /// a parent hands back its width rounded.
    static let slack: CGFloat = 0.5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        rows(proposal.width, subviews).size
    }

    /// Placed against the PROPOSAL it was measured for, never `bounds.width`:
    /// the bounds come back rounded to the pixel grid, a hair narrower, and
    /// a clause measured as one line then wrapped its last word under itself
    /// onto the next clause's line ("ETH" over "on Base.", prd §1511).
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in rows(proposal.width, subviews).frames {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func rows(_ width: CGFloat?, _ subviews: Subviews) -> (size: CGSize, frames: [(LayoutSubview, CGRect)]) {
        let limit = width ?? .infinity
        var pieces: [(LayoutSubview, CGSize)] = []
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            // A piece wider than the whole line is offered the line: a word
            // shrinks, a phrase wraps.
            if size.width > limit + Self.slack { size = view.sizeThatFits(ProposedViewSize(width: limit, height: nil)) }
            pieces.append((view, size))
        }
        let lines = Self.lines(pieces.map(\.1.width), limit: limit + Self.slack, spacing: spacing)
        var frames: [(LayoutSubview, CGRect)] = []
        var y: CGFloat = 0, widest: CGFloat = 0
        for line in lines {
            var x: CGFloat = 0, rowH: CGFloat = 0
            for i in line {
                let (view, size) = pieces[i]
                frames.append((view, CGRect(x: x, y: y, width: size.width, height: size.height)))
                widest = max(widest, x + size.width)
                x += size.width + spacing
                rowH = max(rowH, size.height)
            }
            y += rowH
        }
        return (CGSize(width: widest, height: y), frames)
    }

    /// **NO WORD ALONE ON A CLAUSE'S LAST LINE (prd §1872, user: "balance"
    /// alone under "from your private").** Pieces fill each line in turn;
    /// when that leaves one piece by itself on the last line, the line
    /// before gives it its last piece, if the two fit together and the line
    /// before keeps one of its own: "from your / private balance".
    static func lines(_ widths: [CGFloat], limit: CGFloat, spacing: CGFloat) -> [[Int]] {
        var lines: [[Int]] = []
        var x: CGFloat = 0
        for (i, w) in widths.enumerated() {
            if x > 0, x + w > limit, !lines.isEmpty { lines.append([]); x = 0 }
            if lines.isEmpty { lines.append([]) }
            lines[lines.count - 1].append(i)
            x += w + spacing
        }
        let n = lines.count
        if n >= 2, lines[n - 1].count == 1, lines[n - 2].count >= 2, let moved = lines[n - 2].last {
            let last = lines[n - 1][0]
            if widths[moved] + spacing + widths[last] <= limit {
                lines[n - 2].removeLast()
                lines[n - 1].insert(moved, at: 0)
            }
        }
        return lines
    }
}

/// **EVERY MOVE FOOT CLEARS THE TAB BAR (prd §1731).** The phone's bar
/// floats over the page's bottom edge and reserves nothing, so a foot clears
/// it by the bar's own geometry; a keyboard covers the bar (prd §865), and
/// the foot rides on the keys. One modifier for the sentence's foot, Create's
/// and the keys walk's: the last two had a plain `s2` and stood under the bar.
struct MoveFootClearance: ViewModifier {
    let inTray: Bool
    /// **THE DECK TAKES THE BAR'S BAND (user, of 1050's Send: "why can't the
    /// area at the bottom w/ choose an address be shorter?", "so the scrolling
    /// part of the window is longer").** No Move button stands under the
    /// Deck, so the band §1731 kept for it goes to the list: the Deck pads
    /// by `DS.Space.s2` and adds `bar` to its body, its top where it was.
    var intoBody = false
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content.padding(.bottom, intoBody ? Self.flush(inTray: inTray) : Self.bar(inTray: inTray, sizeClass: sizeClass, chrome: chrome) + DS.Space.s2)
    }

    /// Under the Deck in Move's tray: nothing, the foot on the home
    /// indicator's line (`DSTray.flushBottom`); on a page, the 8pt it had.
    static func flush(inTray: Bool) -> CGFloat { inTray ? 0 : DS.Space.s2 }

    /// What the Deck gains by standing flush: the tray's 24pt and the 8pt it
    /// padded, given to the list so the panel's top stays where it was.
    static func gained(inTray: Bool) -> CGFloat { inTray ? DSTray<EmptyView>.bottomPadding + DS.Space.s2 : 0 }

    /// The tab bar's band on a phone: what a foot over the bar must clear.
    @MainActor static func bar(inTray: Bool, sizeClass: UserInterfaceSizeClass?, chrome: ShellChrome) -> CGFloat {
        guard !inTray, sizeClass == .compact, !chrome.keyboardUp else { return 0 }
        return DSDock.agentSize(fold: chrome.fold) + DSDock.agentBottomInset(fold: chrome.fold)
    }
}

/// One word or phrase of the sentence, at the sentence's size; digits roll.
/// A phrase is its words, so a phrase wider than a line can wrap between
/// them (prd §1501); VoiceOver reads it as one phrase.
struct MoveWord: View {
    let text: String
    var ink: Color = DS.textPrimary
    /// A small word joining the picks ("of", "for", "on"): regular weight,
    /// never bold (prd §1917).
    var glue = false
    @Environment(\.moveRung) private var rung
    @Environment(\.moveFlat) private var flat
    init(_ text: String, ink: Color = DS.textPrimary, glue: Bool = false) { self.text = text; self.ink = ink; self.glue = glue }
    var body: some View {
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        if words.count > 1 {
            MoveClauseLayout(spacing: rung.size * MoveSentence.wordSpace) {
                ForEach(Array(words.enumerated()), id: \.offset) { _, word in piece(word) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: text))
        } else {
            piece(text)
        }
    }

    /// **TWO INKS (prd §1917, amending §1888's one):** a pick white and
    /// bold, a small word grey; the blank being asked keeps the pick's pink
    /// and Aztec's words Aztec's colour (prd §1700).
    private var bold: Bool { !glue && ink == DS.textPrimary }

    private func piece(_ word: String) -> some View {
        Text(verbatim: word)
            .dsText(rung)
            .fontWeight(bold ? .semibold : .regular)
            .foregroundStyle(ink)
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

/// One clause: its small word (white, the sentence's), then its value, and
/// a comma when a list needs one — one piece that keeps to one line, and
/// wraps inside itself only when it is wider than a whole line (§1501).
struct MoveClause<Value: View>: View {
    var glue: String? = nil
    var glueInk: Color = MoveSentence.glueInk
    var trail: String? = nil
    @ViewBuilder let value: () -> Value
    @Environment(\.moveFlat) private var flat
    var body: some View {
        if flat {
            // Its words straight into the sentence's flow (prd §1888).
            if let glue { MoveWord(glue, ink: glueInk, glue: true) }
            if let trail {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    value()
                    MoveWord(trail)
                }
            } else {
                value()
            }
        } else {
            clause
        }
    }

    private var clause: some View {
        MoveClauseLayout(spacing: MoveSentence.clauseGap) {
            if let glue { MoveWord(glue, ink: glueInk, glue: true) }
            if let trail {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    value()
                    MoveWord(trail)
                }
            } else {
                value()
            }
        }
    }
}

/// A clause whose value is words, laid out WORD BY WORD beside its glue:
/// one wider than the line wraps at the margin, never under its own first
/// word (user, on "to your private / ␣balance": "if it wraps it should be
/// smart enough to know a space isn't needed"). A nested phrase wrapped
/// inside itself, so its second line kept the glue's indent. With `action`,
/// every word is the one control, VoiceOver reading it once.
struct MoveWordsClause: View {
    var glue: String? = nil
    var glueInk: Color = MoveSentence.glueInk
    let words: String
    var ink: Color = DS.textPrimary
    var action: (() -> Void)? = nil
    var hint: Text? = nil
    /// Starts a new line (a second sentence, prd §1494): set on its first word only.
    var breaks = false
    @Environment(\.moveRung) private var rung
    @Environment(\.moveFlat) private var flat
    var body: some View {
        let list = words.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        if flat {
            // Its words straight into the sentence's flow (prd §1888).
            if let glue { MoveWord(glue, ink: glueInk, glue: true).layoutValue(key: FlowBreak.self, value: breaks) }
            ForEach(Array(list.enumerated()), id: \.offset) { i, word in
                wordView(i, word, list: list)
                    .layoutValue(key: FlowBreak.self, value: breaks && glue == nil && i == 0)
            }
        } else {
            clause(list)
        }
    }

    @ViewBuilder private func wordView(_ i: Int, _ word: String, list: [String]) -> some View {
        if let action {
            Button(action: action) { MoveWord(word, ink: ink) }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text(verbatim: words))
                .accessibilityHint(hint ?? Text(verbatim: ""))
                .accessibilityHidden(i > 0)
        } else {
            MoveWord(word, ink: ink).accessibilityHidden(i > 0)
                .accessibilityLabel(Text(verbatim: words))
        }
    }

    private func clause(_ list: [String]) -> some View {
        MoveClauseLayout(spacing: rung.size * MoveSentence.wordSpace) {
            if let glue { MoveWord(glue, ink: glueInk, glue: true) }
            ForEach(Array(list.enumerated()), id: \.offset) { i, word in
                if let action {
                    Button(action: action) { MoveWord(word, ink: ink) }
                        .buttonStyle(RowPress())
                        .accessibilityLabel(Text(verbatim: words))
                        .accessibilityHint(hint ?? Text(verbatim: ""))
                        .accessibilityHidden(i > 0)
                } else {
                    MoveWord(word, ink: ink).accessibilityHidden(i > 0)
                        .accessibilityLabel(Text(verbatim: words))
                }
            }
        }
    }
}

/// A phrase as clauses: split at its commas (each kept on its piece), an
/// "and" or "or" riding the piece after it, so a line never ends on one.
struct MovePhrase: View {
    let text: String
    var glue: String? = nil
    var glueInk: Color = MoveSentence.glueInk
    var ink: Color = DS.textPrimary
    /// Starts a new line: a second sentence's first piece (prd §1494).
    var breaks = false
    init(_ text: String, glue: String? = nil, glueInk: Color = MoveSentence.glueInk, ink: Color = DS.textPrimary,
         breaks: Bool = false) {
        self.text = text; self.glue = glue; self.glueInk = glueInk; self.ink = ink; self.breaks = breaks
    }
    @Environment(\.moveFlat) private var flat
    var body: some View {
        let pieces = Self.pieces(text)
        ForEach(Array(pieces.enumerated()), id: \.offset) { i, piece in
            if flat {
                MoveWordsClause(glue: i == 0 ? (glue ?? piece.glue) : piece.glue, glueInk: i == 0 ? glueInk : MoveSentence.glueInk,
                                words: piece.words, ink: ink, breaks: breaks && i == 0)
            } else {
                MoveWordsClause(glue: i == 0 ? (glue ?? piece.glue) : piece.glue, glueInk: i == 0 ? glueInk : MoveSentence.glueInk,
                                words: piece.words, ink: ink)
                .layoutValue(key: FlowBreak.self, value: breaks && i == 0)
            }
        }
    }

    static func pieces(_ text: String) -> [(glue: String?, words: String)] {
        let raw = text.components(separatedBy: ", ")
        return raw.enumerated().map { i, part in
            let piece = i < raw.count - 1 ? part + "," : part
            for word in [String(localized: "and"), String(localized: "or")] where piece.hasPrefix(word + " ") {
                return (word, String(piece.dropFirst(word.count + 1)))
            }
            return (nil, piece)
        }
    }
}

/// **THE WHOLE ADDRESS, ONE QUIET LINE (prd §1884, amending §1586):** in
/// the secondary ink, no groups, no bright first and last: the groups read
/// busy (user, 2026-11-18). An EVM address shrinks to stay on one line; a
/// longer one (Aztec's 64 digits) takes two. Every Receive and Your
/// account's box draw it.
/// **AN ADDRESS IN GROUPS OF FOUR (prd §1928):** the plate's one subject,
/// read against the sender's screen. "0x5267 d1e4 9e85 …"
struct AddressGroups: View {
    let address: String
    var ink: Color = DS.textPrimary

    static func words(_ address: String) -> String {
        let hex = address.hasPrefix("0x")
        let body = hex ? address.dropFirst(2) : Substring(address)
        var groups: [String] = hex ? ["0x" + body.prefix(4)] : []
        var rest = hex ? body.dropFirst(4) : body
        while !rest.isEmpty { groups.append(String(rest.prefix(4))); rest = rest.dropFirst(4) }
        return groups.joined(separator: " ")
    }

    var body: some View {
        Text(verbatim: Self.words(address)).dsText(.mono24).foregroundStyle(ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Share, as a disc beside the foot's Copy address (prd §1928).
struct MoveShareDisc: View {
    let item: String

    var body: some View {
        ShareLink(item: item) {
            Circle().fill(DS.fillFaint)
                .overlay(Image(systemName: "square.and.arrow.up").dsGlyph(.body, weight: .semibold).foregroundStyle(DS.textPrimary))
                .frame(width: DS.Hit.min, height: DS.Hit.min)
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(Text("Share"))
    }
}

struct AddressLine: View {
    let address: String

    var body: some View {
        let long = address.count > 42
        Text(verbatim: address).dsText(.mono20).foregroundStyle(DS.textSecondary)
            .lineLimit(long ? 2 : 1)
            .minimumScaleFactor(long ? 0.7 : 0.6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A word of Move's sentence that can change (prd §1781): which list it
/// opens, which word names its row, what it reads now, and whether it is
/// still to be filled.
struct MoveSentenceBlank: Equatable {
    let opens: MoveSentence.Blank
    let names: MoveSentence.Blank
    let text: String
    let empty: Bool
}

/// Every changing word of the sentence on screen, in the order it is read.
struct MoveSentenceBlanksKey: PreferenceKey {
    static let defaultValue: [MoveSentenceBlank] = []
    static func reduce(value: inout [MoveSentenceBlank], nextValue: () -> [MoveSentenceBlank]) {
        value += nextValue()
    }
}
