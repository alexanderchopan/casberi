import SwiftUI

/// **LEND.** Move's verb for Aave, in Move's anatomy: the verbs
/// on their own line (`head`, Move's own, Lend bright), then
///
///     500 USDC
///     on Aave
///     on Base.
///
/// The amount and the network are pink words whose choices open under the
/// sentence; one grey line says what there is and Aave's rate today (never a
/// promise of what it pays); the act at the foot's trailing edge says each
/// stage. Taking back is the same sentence, "Take back 150 USDC from Aave on
/// Base.", reached from the line or from a lent row in Holdings.
struct MoveLendSentence<Head: View>: View {
    let move: LendMove
    let account: String
    var inTray = false
    /// The page's name over it; the verb word leads the sentence.
    var title: String = String(localized: "Earn")
    /// **TACIT EARNS:** its row opens Make private on Deposit and
    /// back to public on Withdraw, Tacit's own sheets.
    var tacit: ((LendMove.Mode) -> Void)? = nil
    /// **WITHDRAW FROM A FARM:** a farm you are in opens its
    /// Withdraw, by the pool's LP-share id.
    var farm: ((String) -> Void)? = nil
    /// **INTO A FARM (2026-12-08):** an ETH farm's Deposit, by LP-share id
    /// and name, raised in Move's tray as Withdraw's is.
    var farmJoin: ((String, String) -> Void)? = nil
    /// Aave, privately: Privacy Pools' move in (Deposit) or its Send back to
    /// your account (Withdraw), raised by Move (2026-11-27).
    var privately: ((LendMove.Mode) -> Void)? = nil
    /// **A DOOR, NOT A DEAD ROW:** a place you hold nothing for
    /// opens Swap to buy its token on its network.
    var swapFor: ((YourAccountOp.Token, Int) -> Void)? = nil
    @ViewBuilder let head: () -> Head

    @State private var open: Blank?
    /// What this page has asked, for Back (`MoveStepTrail`).
    @State private var trail = MoveStepTrail<Blank>()
    /// Deposit or Withdraw from the title asks where: To (From, withdrawing)
    /// reads "Choose" until a place is picked.
    @State private var placeAsked = false
    /// $ | token on the amount (2026-11-27, user: "on withdraw in earn there
    /// isn't a toggle same in deposit"), a dollar token aside.
    @State private var inDollars = false
    @State private var dollars = ""
    /// Tacit's farm page, raised from a farm row.
    @State private var farmPage = false
    /// Every farm, past the first two.
    /// Deposit or Withdraw, asked on Earn's own page: its key stays down and
    /// the rows answer for it.
    @State private var asking: LendMove.Mode?
    /// The side whose table is open; nil with the two cards up.
    @State private var side: EarnSide?
    /// The one place it was opened for, by its rows' ids: its table alone, to
    /// deposit into, and Back leaves as it came.
    @State private var only: String?
    /// A key went down over that table, so Back lets go of the key first.
    @State private var askedInside = false
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The cost's list stands in the rows' place.
    @Environment(\.openURL) private var openURL
    @Environment(ShellChrome.self) private var chrome
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// `place` is To's list on Deposit (Aave, Olla, Tacit, the farms);
    /// `network` is From's.
    enum Blank { case amount, network, place }

    var body: some View {
        // **EARN IS A RECEIPT:** its name, Type · From · Amount,
        // what the open line asks, the foot. No sentence, no panel.
        // **EARN OPENS ON YOUR MONEY:** what is earning, then
        // where more could; a row opens the deck on it.
        Group {
            if move.home { homeDeck.typeSeam().transition(.opacity) } else { deck.typeSeam().transition(.opacity) }
        }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // A word's choices make the sheet whole, and it stays whole.
        .onChange(of: open) { _, now in if now != nil { chrome.moveTall = true } }
        .onChange(of: open, initial: true) { _, now in trail.opened(now) }
        // The deck opens on the keys once Aave is read: never an empty panel
        // under a sentence that asks how much.
        .onChange(of: live, initial: true) { _, on in
            guard on, !move.home, open == nil, move.units == nil else { return }
            // Withdraw not opened on one position asks where first, as
            // Deposit does (owner, 2026-12-10).
            // The table asks it, with Withdraw down.
            if move.mode == .takeBack, !move.onRow { return toTable() }
            if placeAsked { return toTable() }
            withAnimation(DS.Motion.standard) { open = .amount }
        }
        .onChange(of: move.wanted, initial: true) { _, token in
            // Held for a token on Home: Deposit is down, the token in From.
            if token != nil, move.home { asking = .lend }
        }
        .onChange(of: chrome.moveTall) { _, tall in
            if !tall, open != nil { withAnimation(DS.Motion.standard) { open = nil } }
        }
        .task(id: account) {
            // Tacit's farms, beside the markets' read.
            if tacit != nil, TacitAccount.shared.connected {
                Task { await TacitAccount.shared.readFarmsIfStale() }
                // Tacit's rate, the last 30 days off its contract.
                Task { await TacitAccount.shared.readChainYield() }
                // Your public TAC, so Tacit's row never offers "Swap for it"
                // over TAC an unread reading missed (user, 2026-11-27).
                Task { await TacitAccount.shared.readPublic() }
            }
            if move.home, privately != nil, PrivateMove.available { Task { await readPoolsRates() } }
            await move.read(account: account)
            #if DEBUG
            NSLog("[Casberi] moveLend| %@ | %@ | %@ | %@", move.mode == .lend ? "lend" : "takeBack", move.figure,
                  move.network?.name ?? "-", rateLine ?? "no rate")
            #endif
            #if DEBUG || TESTS
            // `-moveLendAmount <n>`: the amount answered, so the receipt shows.
            if let n = UserDefaults.standard.string(forKey: "moveLendAmount"), !n.isEmpty { move.amount = n; open = nil }
            #endif
        }
        .onChange(of: doneHash) { _, hash in
            if let hash, !hash.isEmpty { DSHaptic.success() }
        }
        // In the tray, a move goes behind it once Face ID has answered.
        .onAppear { move.onAway = inTray ? { chrome.moveTray = false } : nil }
        // Drawn: Move's held screen lets go.
        .onAppear {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                MoveStage.shared.release()
            }
        }
        .sheet(isPresented: $farmPage) {
            DSWebSheet(url: TacitFarms.page) { farmPage = false }
        }
    }

    private var market: AaveLend.Market? { move.market }
    /// "4,583 stAZTEC": what a deposit to Olla mints at today's price.
    private var ollaYouGet: String? {
        guard market?.place == .olla, move.mode == .lend, let units = move.units, let rate = move.ollaRate,
              let shares = OllaStake.shares(forAssets: units, rate: rate).flatMap({ Decimal(string: $0) }) else { return nil }
        // Whole stAZTEC: a quote, never six places of false precision.
        var whole = shares / pow(10, 18), rounded = Decimal()
        NSDecimalRound(&rounded, &whole, 0, .plain)
        return "\(rounded.formatted(.number.precision(.fractionLength(0)))) stAZTEC"
    }
    /// Whether this market has anything to move: the empty line, else the facts.
    private var hasAny: Bool { (move.market.flatMap { move.available($0) }.flatMap { Decimal(string: $0) } ?? 0) > 0 }
    private var live: Bool { move.stage == .ready }
    private var doneHash: String? { if case .done(let h) = move.stage { h } else { nil } }
    private var rateLine: String? { market.flatMap { AaveLend.rateLine(move.rates[LendMove.key($0)]) } }

    // MARK: - The sentence

    @ViewBuilder private var sentence: some View {
        if move.stage == .reading {
            MovePhrase(String(localized: "Reading…"), ink: DS.textSecondary)
        } else {
            let done = doneHash != nil
            let glue: String = switch (move.mode, done) {
            // Deposit and Withdraw, the page's two keys' own words.
            case (.lend, false): String(localized: "Deposit")
            case (.lend, true): String(localized: "Deposited")
            case (.takeBack, false): String(localized: "Withdraw")
            case (.takeBack, true): String(localized: "Withdrew")
            }
            // "Deposit" and "Withdraw" are Move's verb word (`head`),
            // which opens the verbs; done, the past tense stands in its place.
            if !done { head() }
            MoveClause(glue: done ? glue : nil) {
                // **NEVER "0 USDC" BEFORE A FIGURE:** the amount
                // still to type is a grey "an amount of USDC", as Send's is.
                let unset = move.units == nil && !move.all && !done
                Button { toggle(.amount) } label: {
                    MoveWord(unset ? String(localized: "an amount of \(move.market?.symbol ?? "")") : move.figure,
                             ink: unset ? DS.textTertiary : MoveSentence.settledInk)
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text("Amount, \(move.figure)"))
                .accessibilityHint(Text("Picks how much"))
            }
            // One "on": "Deposit 100 USDC on Base." Aave is a
            // fact, "Through".
            MoveClause(glue: String(localized: "on")) {
                Button { toggle(.network) } label: {
                    MoveWord((move.network?.name ?? "") + ".", ink: MoveSentence.settledInk)
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text("On \(move.network?.name ?? ""), change"))
            }
        }
    }

    // MARK: - The line

    /// What there is and the rate today; or what went wrong; or where it went.
    @ViewBuilder private var line: some View {
        switch move.stage {
        case .ready, .working:
            // The sentence stands alone while the steps run in the foot.
            if stepsRun == nil {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if let market {
                    // What you have and Half · All are the amount's own
                    // menu; Aave's rate is the cost line's.
                    if !hasAny {
                        Text(move.mode == .lend ? String(localized: "No \(market.symbol) on \(market.network) to earn with")
                             : String(localized: "Nothing earning on \(market.network)"))
                            .dsText(.body20).foregroundStyle(DS.textTertiary)
                    } else if move.mode == .lend {
                        // **THE AUDIT GAP, SAID ONCE:** Olla's own docs
                        // say its live StakingManager carries an unaudited change;
                        // its day to take back is a fact now. Aave
                        // says where its rate comes from, and that it moves.
                        DSFootnote(prose: market.place == .olla ? String(localized: "Olla's latest contract change isn't covered by its audit.")
                                   : String(localized: "Aave lends it out; that sets the rate, which moves."))
                    }
                }
            }
            }
        case .failed(let words):
            // A failure the rows carry is said once, on its step.
            if stepsRun == nil {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text(verbatim: words).dsText(.body20).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        case .done(let hash):
            if hash.isEmpty {
                Text("On its way to \(move.network?.name ?? "")").dsText(.body20).foregroundStyle(DS.textSecondary)
            } else if let link = explorer(hash) {
                Button { openURL(link.url) } label: {
                    Text("View on \(link.name)").dsText(.body20).foregroundStyle(DS.moveInk).frame(minHeight: 44)
                }
                .buttonStyle(RowPress())
            }
        case .reading:
            EmptyView()
        }
    }

    /// What lending earns today, or where taking back lands: a fact.
    private var rateFact: (name: String, value: String)? {
        let olla = market?.place == .olla
        switch move.mode {
        // **OLLA'S RATE IS WHAT IT EARNED:** the share price over
        // the last 30 days, a year's worth, never a promise.
        case .lend where olla:
            return market.flatMap { AaveLend.rateOnly(move.rates[LendMove.key($0)]) }
                .map { (String(localized: "Last \(30) days"), String(localized: "\($0) a year")) }
        // Aave's rate today stands under the slip's amount.
        case .lend: return nil
        case .takeBack where olla && move.claims: return (String(localized: "Status"), String(localized: "Ready to claim"))
        case .takeBack where olla: return (String(localized: "Arrives"), String(localized: "in about a day"))
        case .takeBack: return (String(localized: "Arrives"), String(localized: "in your account at once"))
        }
    }

    /// The transaction on its own network's explorer, the hosts Move's own
    /// receipt links (`MoveSentence.explorer`); a network with none draws no
    /// link, never another network's explorer (anything not
    /// Ethereum was sent to Basescan).
    private func explorer(_ hash: String) -> (name: String, url: URL)? {
        let name: String, host: String
        switch move.chainId {
        case 1: (name, host) = ("Etherscan", "etherscan.io")
        case 8453: (name, host) = ("Basescan", "basescan.org")
        case 4663: (name, host) = ("Blockscout", "robinhoodchain.blockscout.com")
        case 84532: (name, host) = ("Basescan", "sepolia.basescan.org")
        default: return nil
        }
        return URL(string: "https://\(host)/tx/\(hash)").map { (name, $0) }
    }

    // MARK: - The blanks' choices

    private func toggle(_ blank: Blank) {
        guard live, !(blank == .amount && move.claims) else { return }
        // The place is chosen on Earn's table, where every pool stands with
        // its rate: a second list of places here said the same thing again.
        if blank == askBlank || placeAsked { return toTable() }
        withAnimation(DS.Motion.standard) { open = open == blank ? nil : blank }
        DSHaptic.selection()
    }

    /// Back to Earn's table with this page's key down, to choose a place.
    private func toTable() {
        withAnimation(DS.Motion.standard) {
            open = nil
            placeAsked = false
            asking = move.mode
            // Opened to deposit in one place; withdrawing is from any.
            if move.mode == .takeBack { only = nil }
            move.home = true
        }
        DSHaptic.selection()
    }

    /// Where it goes, or where it comes from: Home's cards, on their points.
    private var cardsOpen: Bool { open == .place || open == .network }

    /// The blank that holds the place: To depositing, From withdrawing.
    private var askBlank: Blank { move.mode == .lend ? .place : .network }

    // MARK: - The foot

    /// This sentence's own send, while it works, failed or done.
    private var stepsRun: PrivateSendSteps.Run? {
        guard let run = PrivateSendSteps.shared.run, run.kind == .move, run.plan == move.plan else { return nil }
        switch move.stage {
        case .working: return run
        case .failed: return run.ok == false ? run : nil
        case .done: return run.ok == true ? run : nil
        default: return nil
        }
    }

    @Environment(\.moveBack) private var back

    /// **EARN'S DECK:** Earn · Take back as
    /// chips over From · Amount on Home's panel, the foot's word held to act.
    private var deck: some View {
        // **THE RECEIPT'S PAGE, EVERY VERB'S:** Earn drew its own
        // copy of `MoveReceiptDeck` for its title; the title is now the
        // deck's `header`.
        MoveReceiptDeck(title: move.mode == .lend ? String(localized: "Deposit") : String(localized: "Withdraw"), inTray: inTray, backDisabled: move.acting,
                        // Answered and still yours to change, it is the paper, as Send's is.
                        paper: paper,
                        // Taken and not seen yet, it is on its way and wears no stamp.
                        stamp: (doneHash ?? "").isEmpty ? nil : move.claims ? String(localized: "Claimed") : move.mode == .lend ? String(localized: "Deposited") : String(localized: "Withdrawn"), back: {
            withAnimation(DS.Motion.standard) {
                // The question before, then Earn's home; opened on one position, there is none: Home.
                if live, let step = trail.before(open) { open = step } else if move.onRow { open = nil; back?() } else { goHome() }
            }
        }, header: doneHash == nil ? AnyView(kindTitle) : nil,
                        bleed: cardsOpen ? MovePlaceCards.out : 0, lift: cardsOpen ? MoveDeck.cardsLift : 0,
                        head: cardsOpen ? MoveDeck.cardsHead : nil, lines: {
            if move.stage == .reading {
                // **READING DRAWS THE PAGE, EMPTY:** the
                // lines it will fill, their chips unfilled, no act.
                VStack(alignment: .leading, spacing: MoveReceipt.gap) {
                    ForEach(Array([(String(localized: "To"), 96.0), (String(localized: "From"), 148.0), (String(localized: "Amount"), 84.0)].enumerated()), id: \.offset) { _, line in
                        MoveReceiptLine(label: line.0) {
                            Capsule().fill(DS.fillFaint).frame(width: line.1, height: MoveReceipt.chipHeight)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Reading your balances and today's rates"))
            } else if paper {
                slip
            } else {
                receiptLines
            }
        }, content: {
            Group {
                if open == .amount {
                    // **BIG KEYS, AT THE SAME HEIGHT AS SEND'S.**
                    MoveDeckKeys {
                        // The quick shares are the keys' top row.
                        if canUseAll {
                            MoveQuickKeys(keys: MoveQuickKeys.shares.map { p in
                                MoveQuickKeys.Key.share(p, on: p == 100 && move.all) { pickShare(p) }
                            }, disabled: !live)
                        }
                        MoveKeypad(text: inDollars
                                       ? Binding(get: { dollars }, set: {
                                           dollars = $0
                                           let t = MoveDollars.units(fromUSD: $0, price: earnPrice, places: min(move.market?.decimals ?? 6, 6))
                                           move.pick(t.isEmpty ? nil : t, all: false)
                                       })
                                       : typed,
                                   places: inDollars ? 2 : min(move.market?.decimals ?? 6, 6), disabled: !live,
                                   keyHeight: MoveSentence.bigKeyHeight, big: true)
                    }
                } else if open == .network {
                    MoveDeckScroll { fromRows.padding(.horizontal, MovePlaceCards.out) }
                } else {
                    // **THE RECEIPT IS THE DECK'S:** the
                    // facts under the steps, never between the sentence
                    // and the plate.
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { footWord })
        .animation(DS.Motion.standard, value: open)
        // Ready, working, done and failed cross over as public Send's do:
        // set bare in the model, they cut (2026-12-08).
        .animation(DS.Motion.standard, value: move.acting)
        .animation(DS.Motion.standard, value: isDone)
        .animation(DS.Motion.standard, value: failedNow)
        // A move that fails is felt, as Aztec's and Railgun's are.
        .onChange(of: failedNow) { _, now in if now { DSHaptic.failure() } }
    }

    /// **TO · FROM · AMOUNT.** Deposit and Withdraw in the
    /// title (user: "instead of an earn pill it could be deposit and instead of
    /// take back it could be withdraw"), the place on To (From, withdrawing),
    /// the token on From, the figure and its quick shares on Amount.
    /// Answered, and on through the end: the page is the slip.
    private var paper: Bool {
        open == nil && (live || move.acting || isDone || failedNow) && !placeAsked && market != nil && move.units != nil
    }

    /// The slip's head: the amount, what it earns, and the two sides.
    @ViewBuilder private var slip: some View {
        if let m = market {
            let lends = move.mode == .lend
            let token = MoveSlipMark(mark: MoveRowMark(token: m.symbol, network: MoveSentence.networkMark(chainId: m.chainId)))
            let place = MoveSlipMark(mark: MoveRowMark(token: m.placeName))
            let you = MoveSlipMark(face: MoveReceiptSteps.face(YourAccountDemo.shownAddress, slip: true))
            let network = YourAccountOp.networks.first { $0.chainId == m.chainId }?.name ?? m.network
            let earns = m.place == .olla ? nil : AaveLend.rateOnly(move.rates[LendMove.key(m)]).map { String(localized: "Earns \($0) today") }
            let worth = move.units.flatMap { move.dollars($0, in: m) }.map { MoveSentence.money($0) }
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                MoveSlipFigure(from: lends ? token : place, to: lends ? place : you,
                               words: .init(lead: move.figure, sub: lends ? earns ?? worth : worth), warn: blocked != nil,
                               act: live && !move.claims ? { toggle(.amount) } : nil)
                VStack(alignment: .leading, spacing: 0) {
                    MoveSlipLine(name: String(localized: "From"),
                                 value: lends ? MoveSlipWords.at(m.symbol, network) : String(localized: "\(m.symbol) in \(m.placeName)"),
                                 disabled: !live || move.pot) { toggle(.network) }
                    MoveSlipLine(name: String(localized: "To"), value: lends ? m.placeName : String(localized: "Your public account"),
                                 disabled: !live || !lends) { toggle(.place) }
                }
            }
            .padding(.horizontal, DSBubble.outset)
        }
    }

    private var receiptLines: some View {
        // **EARN IS A PAD, AS SEND AND SWAP ARE:** its two sides
        // as pills, the amount large under them.
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            // **TO PICKS THE PLACE (user, 2026-11-27: "aave isn't
            // tappable. the earn places come up when i click from").**
            // Depositing, To is where it earns, a choice under Public and
            // Private; From is your token, its network in words. Withdrawing,
            // the place is where the money comes from, so From holds it and
            // To is your public account, a pill that does not press.
            MovePadWell(joined: market != nil) {
                if move.mode == .lend {
                    // From leads, as on every Move page: what leaves, then
                    // where it goes (Earn is how you arrive at the place).
                    fromSide
                    if placeAsked {
                        MovePadSide(word: String(localized: "To"), text: String(localized: "Choose"),
                                    tone: open == .place ? .open : .empty, disabled: !live, seat: .bottom) { toggle(.place) }
                    } else if let m = market {
                        MovePadSide(word: String(localized: "To"), text: m.placeName, mark: MoveRowMark(token: m.placeName),
                                    tone: open == .place ? .open : .answered, disabled: !live, seat: .bottom) { toggle(.place) }
                    }
                } else {
                    fromSide
                    if market != nil {
                        // Your account's face, as Railgun's and Tacit's To wear it
                        // (walked 2026-12-10: the empty "+" read as unchosen).
                        MovePadSide(word: String(localized: "To"), text: String(localized: "Your public account"),
                                    face: MoveReceiptSteps.face(YourAccountDemo.shownAddress),
                                    disabled: true, seat: .bottom) {}
                    }
                }
            }
            // While typing, the figure shows what was typed (2026-11-27):
            // `figure` rounds, so "0." and "0.000" drew "0".
            let typedShown = open == .amount && inDollars ? "$" + (dollars.isEmpty ? "0" : MoveSentence.grouped(dollars))
                : open == .amount && !move.all && !move.claims
                ? move.amount.flatMap { $0.isEmpty ? nil : "\(MoveSentence.grouped($0)) \(move.market?.symbol ?? move.symbol)" }
                : nil
            // No amount before a place: From and To alone, as on Send. Nor
            // over a list, whose cards it pushed below where Send's stand.
            if !placeAsked, !cardsOpen {
            MovePadAmount(text: typedShown ?? move.figure, placeholder: typedShown == nil && move.units == nil,
                          warn: blocked != nil, typing: open == .amount, disabled: !live || move.claims, unit: open == .amount ? earnSwitch : nil,
                          note: amountNote,
                          // The amount's unit leads it, as on Send and Swap,
                          // so its word stands in From's and To's column
                          // (2026-12-08: it stood on the marks' edge).
                          lead: MoveRowMark(token: move.market?.symbol ?? move.symbol),
                          leadDollars: open == .amount && inDollars) { toggle(.amount) }
            }
        }
    }

    /// What the figure means, under it: typed in dollars, the
    /// token it works out to.
    private var amountNote: (text: String, ink: Color)? {
        guard open == .amount, let m = market,
              let n = MoveFieldNote.against(typed: typed.wrappedValue,
                                            have: MoveFieldNote.plain(units: move.available(m), decimals: m.decimals),
                                            symbol: m.symbol) else { return nil }
        if inDollars, n.ink != DS.attentionInk, let a = move.amount, !a.isEmpty {
            return (text: "≈ \(a) \(m.symbol)", ink: DS.textSecondary)
        }
        // **THE RATE STANDS BY THE HOLD (the 2026-12-08 walk: "Hold to
        // deposit" came up off the keys with nothing to read; the rate left
        // with the row that was tapped).** Depositing, what it earns today
        // leads the line under the figure.
        if move.mode == .lend, n.ink != DS.attentionInk, let rate = AaveLend.rateOnly(move.rates[LendMove.key(m)]) {
            // What you have stands at From's end (review item 6).
            return (text: String(localized: "Earns \(rate) today"), ink: n.ink)
        }
        return (text: n.text, ink: n.ink)
    }

    /// From as a pill: the token, its network on the mark's badge.
    private var fromSide: some View {
        Group {
            if placeAsked, move.mode == .lend, let token = move.wanted {
                // The card held on Home said it; its network is the place's.
                MovePadSide(word: String(localized: "From"), text: token, mark: MoveRowMark(token: token),
                            tone: .answered, disabled: !live, seat: .top) { toggle(.place) }
            } else if placeAsked, move.mode == .lend {
                // What it takes is known once the place is: never a token
                // already picked for you over a To still to choose.
                MovePadSide(word: String(localized: "From"), text: String(localized: "Choose"),
                            tone: .empty, disabled: !live, seat: .top) { toggle(.place) }
            } else if placeAsked {
                MovePadSide(word: String(localized: "From"), text: String(localized: "Choose"),
                            tone: open == .network ? .open : .empty, disabled: !live, seat: .top) { toggle(.network) }
            } else if let m = market {
                MovePadSide(word: String(localized: "From"), text: m.symbol,
                            mark: MoveRowMark(token: m.symbol, network: MoveSentence.networkMark(chainId: m.chainId)),
                            // Round-ups' own page opened it: there is one place.
                            tone: open == .network ? .open : .answered, disabled: !live || move.pot, seat: .top,
                            fact: move.mode == .lend ? MoveFieldNote.plain(units: move.available(m), decimals: m.decimals)
                                .map { MovePadFact(word: String(localized: "You have"), value: $0 + " " + m.symbol) } : nil) { toggle(.network) }
            } else {
                MovePadSide(word: String(localized: "From"), text: String(localized: "Choose"), tone: .empty, disabled: !live) { toggle(.network) }
            }
        }
    }

    /// A share of what there is: All is every unit, as Use all was.
    /// Today's price of the market's token, for $ | token.
    private var earnPrice: Double? {
        move.market.flatMap { move.prices[$0.symbol.lowercased()] }.flatMap { $0 > 0 ? $0 : nil }
    }

    /// $ | token beside the open amount; none for a dollar token or no price.
    private var earnSwitch: AnyView? {
        guard let m = move.market, earnPrice != nil,
              !MoveSentence.isDollar(symbol: m.symbol) else { return nil }
        return AnyView(MoveUnitFlip(symbol: m.symbol, dollars: inDollars, tokens: typed.wrappedValue, price: earnPrice) { on in
            withAnimation(DS.Motion.standard) {
                inDollars = on
                if on { dollars = MoveDollars.usd(from: typed.wrappedValue, price: earnPrice) }
            }
        })
    }

    private func pickShare(_ p: Int) {
        inDollars = false
        // A sum is a whole answer: the keys go down.
        defer { withAnimation(DS.Motion.standard) { open = nil } }
        guard let m = market, let have = move.available(m).flatMap({ Decimal(string: $0) }) else { return }
        if p == 100 {
            move.pick(nil, all: true)
            return
        }
        var raw = have * Decimal(p) / 100 / pow(10, m.decimals)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, min(m.decimals, 6), .down)
        move.pick(NSDecimalNumber(decimal: rounded).stringValue, all: false)
    }

    /// What the move does, how much it earns, who carries it and the cost.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            if let run = stepsRun {
                PrivateStepRows(run: run).transition(.opacity)
            }
            // **READY IS THE RECEIPT, AS SEND'S AND SWAP'S (user,
            // 2026-11-21: "fix earn's ready screen").** Each fact's word in
            // the label column, its value where the chips' words start: what
            // there is, the rate, who carries it, the fee. The fee is a plain
            // fact: its one part (gas) said again behind a door, rounded
            // another way ("under $0.01" over "about $0.00"), told nothing.
            if live, stepsRun == nil {
                MoveDeckFacts(facts: facts)
                .transition(.opacity)
            }
            line
        }
    }

    private var facts: [MoveDeckFacts.Fact] {
        guard let m = market else { return [] }
        let coin: MoveFactLead = .token(m.symbol)
        var out: [MoveDeckFacts.Fact] = []
        // Claiming is not earning: the figure is the Amount's own. Depositing,
        // what you have is From's already: under "This deposit" it read as
        // the deposit (the 2026-12-17 walk: $248.40 over a 124.2 USDC one).
        if hasAny, !move.claims, move.mode != .lend, let have = move.haveFigure {
            out.append(.init(name: String(localized: "Earning"), value: have, lead: coin))
        }
        if let get = ollaYouGet {
            out.append(.init(name: String(localized: "You get"), value: get, lead: .brand("Olla")))
        }
        // **WHAT IT EARNED, WITHDRAWING:** above what went
        // in, since this phone first read it; and the rate it earns.
        if hasAny, move.mode == .takeBack, !move.claims {
            if let e = move.earned(m), let usd = move.dollars(e.units, in: m), usd >= 0.005 {
                out.append(.init(name: String(localized: "Earned since \(e.since.formatted(.dateTime.month(.abbreviated).day()))"),
                                 value: LendMove.usd(usd), lead: coin))
            }
            if m.place == .aave, let rate = AaveLend.rateOnly(move.rates[LendMove.key(m)]) {
                out.append(.init(name: String(localized: "Earns"), value: String(localized: "\(rate) today"), lead: .none))
            }
        }
        if hasAny, let fact = rateFact {
            out.append(.init(name: fact.name, value: fact.value, lead: move.mode == .lend ? .none : .symbol("clock.fill")))
        }
        // **WHAT A YEAR WOULD BRING, AND HOW IT COMES BACK:**
        // the amount at today's rate, a figure and never
        // a promise; Olla's rate is the last 30 days'.
        if hasAny, move.mode == .lend {
            if let units = move.units, let year = move.yearly(units, in: m), year >= 0.01 {
                out.append(.init(name: String(localized: "A year at that rate"), value: "≈ " + LendMove.usd(year), lead: .none))
            }
            out.append(.init(name: String(localized: "Withdraw"),
                             value: m.place == .olla ? String(localized: "in about a day") : String(localized: "any time, at once"),
                             lead: .none))
        }
        if m.place == .olla, move.mode == .takeBack {
            if !move.claims, hasAny {
                out.append(.init(name: String(localized: "Casberi tells you when to claim it"), lead: .symbol("bell.fill")))
            }
            if !move.ollaWaiting.isEmpty {
                out.append(.init(name: String(localized: "On its way"),
                                 value: PrivateMoney.figure(move.ollaBack(ready: false), decimals: m.decimals, symbol: m.symbol), lead: coin))
            }
        }
        if move.units != nil, let cost = move.cost {
            out.append(.init(name: String(localized: "Fee"), value: cost.amount, lead: .symbol("dollarsign")))
        }
        return out
    }

    /// The keypad's figure: what was typed, or all of it written out.
    private var typed: Binding<String> {
        Binding(get: {
            guard move.all, let m = move.market, let units = move.units, let u = Decimal(string: units) else { return move.amount ?? "" }
            // At the keys' places, rounded down; `all` still moves every unit
            // (the review of 2026-11-27: Max drawn longer than the keys read
            // as more than you have).
            var whole = u / pow(10, m.decimals), cut = Decimal()
            NSDecimalRound(&cut, &whole, min(m.decimals, 6), .down)
            return NSDecimalNumber(decimal: cut).stringValue
        }, set: { text in
            move.pick(text.isEmpty ? nil : text, all: false)
        })
    }

    /// There is something to use all of.
    private var canUseAll: Bool {
        (move.market.flatMap { move.available($0) }.flatMap { Decimal(string: $0) } ?? 0) > 0
    }

    /// The markets Earn offers: not refused, and Olla only to someone with
    /// AZTEC or something there.
    private var offered: [AaveLend.Market] {
        AaveLend.markets.filter { m in
            !move.refused.contains(LendMove.key(m))
                && (m.place != .olla || (Decimal(string: move.available(m) ?? "0") ?? 0) > 0 || move.anyOlla)
        }
    }

    /// What a market's amount is worth in dollars, nil with no price.
    private func worth(_ m: AaveLend.Market) -> Double? { move.available(m).flatMap { move.dollars($0, in: m) } }

    /// One market as From's row: the token, its network in words, its rate
    /// today, what there is trailing. One with nothing is
    /// dimmed, never hidden.
    private func choice(_ m: AaveLend.Market) -> MoveTokenChoice {
        let name = YourAccountOp.networks.first { $0.chainId == m.chainId }?.name ?? m.network
        let have = move.available(m).flatMap { Decimal(string: $0) } ?? 0
        return MoveTokenChoice(id: LendMove.key(m), symbol: m.symbol, network: name,
                               sub: worth(m).map { MoveSentence.money($0, whole: true) } ?? PrivateMoney.figure(move.available(m) ?? "0", decimals: m.decimals, symbol: ""),
                               line: AaveLend.rateOnly(move.rates[LendMove.key(m)]),
                               picked: m.chainId == move.chainId && m.symbol == move.symbol, dim: have <= 0) {
            withAnimation(DS.Motion.standard) {
                move.chainId = m.chainId
                move.symbol = m.symbol
                // Yours by hand now, over the card held on Home.
                move.wanted = nil
                move.pick(nil, all: false)
                move.settle()
                open = .amount
            }
        }
    }

    /// **FROM (amending the place on the row).** Depositing,
    /// the tokens the place in To takes, from your public account, by worth.
    /// Withdrawing, every place under Public or Private, its name a grey
    /// head, as Holdings groups money: Aave, Olla and the farms you
    /// are in under Public, Tacit's private TAC under Private.
    @ViewBuilder private var fromRows: some View {
        if move.mode == .lend {
            let byWorth: (AaveLend.Market, AaveLend.Market) -> Bool = { (worth($0) ?? 0) > (worth($1) ?? 0) }
            let here = offered.filter { $0.place == market?.place }.sorted(by: byWorth)
            // Your public account's: Safe's card, its networks by worth.
            let networks = here.reduce(into: [Int]()) { out, m in if !out.contains(m.chainId) { out.append(m.chainId) } }
            MovePlaceCards(places: networks.map { id in
                let ms = here.filter { $0.chainId == id }
                return MoveTokenPlace(id: "public|\(id)", title: YourAccountOp.networks.first { $0.chainId == id }?.name ?? ms[0].network,
                                      choices: ms.map(choice), mark: MoveSentence.networkMark(chainId: id),
                                      total: Self.whole(ms.compactMap(worth).reduce(0, +)))
            })
        }
    }

    private static func whole(_ usd: Double) -> String? { usd > 0 ? MoveSentence.money(usd, whole: true) : nil }

    /// Which place a position is in, by its card's id.
    private static var poolsName: String { "Privacy Pools" }

    private static func place(_ e: Earning) -> String {
        switch e.choice.place {
        case "Aave": "aave"
        case "Olla": "olla"
        case Self.poolsName: "pools"
        default: "tacit"
        }
    }

    /// The token a market takes, to buy where there is none.
    private func token(_ m: AaveLend.Market) -> YourAccountOp.Token {
        m.native ? YourAccountOp.eth : YourAccountOp.Token(symbol: m.symbol, decimals: m.decimals, contract: m.asset)
    }

    /// "1.4–5.1%", or "5.1%" when the rates round alike: the facts, no
    /// "best".
    static func rateSpan(_ apys: [Double]) -> String? {
        guard let lo = apys.min(), let hi = apys.max(), let top = AaveLend.rateOnly(hi) else { return nil }
        guard let low = AaveLend.rateOnly(lo), low != top else { return top }
        return "\(low.dropLast())–\(top)"
    }

    // MARK: - Earn's home

    /// **EARN ASKS ONE THING FIRST, AS RECEIVE AND SEND DO.** Private or
    /// Public, where Home's cards stand, each with what you have there; a tap
    /// opens that side's table. Under them what each month earned, what a
    /// year comes to, and your positions.
    private var homeDeck: some View {
        MoveReceiptDeck(title: title, inTray: inTray, back: {
            if only != nil { withAnimation(DS.Motion.standard) { back?() }; return }
            // What was opened last shuts first: the page is still Earn.
            switch EarnRows.back(open: side != nil, asks: asking != nil, askedInside: askedInside) {
            case .shut:
                DSHaptic.selection()
                open(side: nil)
            case .letGo: withAnimation(DS.Motion.standard) { ask(nil) }
            case .leave: withAnimation(DS.Motion.standard) { back?() }
            }
        }, header: AnyView(EmptyView()), bleed: Self.cardOut, lift: MoveReceipt.gap, lines: {
            EmptyView()
        }, content: {
            ScrollViewReader { proxy in
                MoveDeckScroll {
                    VStack(spacing: HomeThread.gap) {
                        moneyCard
                        // A side's table stands alone, as Send's does.
                        if side == nil, move.readFor != nil, !(BalancePrivacy.shared.withheld && paceSaysMoney) {
                            // From the leading edge, under the card's own
                            // words: centred, it was the one line on a Move
                            // page that began somewhere else.
                            Text(verbatim: pace)
                                .dsText(.label15).monospacedDigit()
                                .foregroundStyle(DS.textSecondary)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, DS.Space.s4)
                        }
                        // What your own account holds that the table does
                        // not list (a loan, a perp, a pool), last.
                        if side == nil {
                            EarnPositions(live: chrome.ownPositions)
                                .padding(.horizontal, HomePlaceBand.inset)
                                .id(Self.positionsPlate)
                        }
                    }
                    .padding(.top, Self.cardTop)
                }
                // Opened from Positions in All, or the loan ask: the plate
                // comes into view once the page has settled.
                .task {
                    #if DEBUG
                    // `-earnToPositions YES`: as the door in All opens it.
                    if UserDefaults.standard.bool(forKey: "earnToPositions") { chrome.earnToPositions = true }
                    #endif
                    if let wanted = chrome.earnOnly {
                        chrome.earnOnly = nil
                        only = wanted
                        side = .privately
                        asking = .lend
                    }
                    guard chrome.earnToPositions else { return }
                    chrome.earnToPositions = false
                    try? await Task.sleep(for: .milliseconds(450))
                    withAnimation(DS.Motion.standard) { proxy.scrollTo(Self.positionsPlate, anchor: .bottom) }
                }
            }
        }, word: { EmptyView() })
        #if DEBUG
        // `-earnSide private|public`: that side's table open.
        // `-earnAsk lend|takeBack`: Earn's page with that key down.
        .task {
            if let side = UserDefaults.standard.string(forKey: "earnSide").flatMap(EarnSide.init) {
                try? await Task.sleep(for: .seconds(2))
                open(side: side)
            }
            guard let raw = UserDefaults.standard.string(forKey: "earnAsk") else { return }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(DS.Motion.standard) { asking = raw == "takeBack" ? .takeBack : .lend }
        }
        #endif
    }

    private func ask(_ mode: LendMove.Mode?) {
        asking = mode
        askedInside = mode != nil && side != nil
        // Let go, the token it was held for goes with it.
        if mode == nil { move.wanted = nil }
        DSHaptic.selection()
    }

    /// A card opens into its table, and shuts into the card again.
    private func open(side now: EarnSide?) {
        withAnimation(still ? DS.Motion.swap : DS.Motion.glide) { side = now }
    }

    private static var positionsPlate: String { "earnPositions" }

    /// Past the page's own edge, to where Home's money stands.
    private static var cardOut: CGFloat { DSRoomChassis.leadInset - HomeSlipPaper.margin }
    /// Up to where Send's From stands, so the first row lands on Home's
    /// first card. Measured on screen against Home and Send.
    private static var cardTop: CGFloat { -(DS.Space.s1 * 6) }

    /// What earns: the two keys, then Private and Public as cards, each
    /// opening on its own table, and the months under them.
    private var moneyCard: some View {
        let rows = only.map { id in tableRows.filter { $0.id.hasPrefix(id) } } ?? tableRows
        let sides = EarnSide.allCases.filter { s in rows.contains(where: s.has) }
        // One side is no choice: its table is the page.
        let table = side.flatMap { sides.contains($0) ? $0 : nil } ?? (sides.count == 1 ? sides[0] : nil)
        let mask = BalancePrivacy.shared.withheld ? BalancePrivacy.mask : nil
        let months = side == nil ? Earned.shared.months() : []
        return VStack(alignment: .leading, spacing: 0) {
            // Deposit and Withdraw stand where Send's From and To do, and the
            // one pressed turns into its own From and To in the same place,
            // so the rows under them start where Home's cards do and never
            // shift. No figure: the column says what each row holds, and
            // Home's Earned says what it made.
            ZStack(alignment: .bottomLeading) {
                askedHead(.takeBack).hidden().accessibilityHidden(true)
                restHead.opacity(asking == nil ? 1 : 0).accessibilityHidden(asking != nil)
                    .allowsHitTesting(asking == nil)
                if let asking { askedHead(asking).transition(.opacity) }
            }
            if !rows.isEmpty {
                ZStack(alignment: .top) {
                    if let table {
                        EarnTable(side: table, rows: rows.filter(table.has), mask: mask)
                            .transition(.cardOpens(from: sides.firstIndex(of: table) ?? 0, height: MoveChoiceCards.height(pitch), still: still))
                    } else {
                        MoveChoiceCards(choices: sides.map { s in
                            s.card(rows, mask: mask, gives: EarnLanding.shared.gives) { open(side: s) }
                        })
                        // The table stands under its heads, and these stand where it does.
                        .padding(.top, MoveGroupWord.height)
                        .transition(.opacity.animation(DS.Motion.handOver))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)
                .homePlaceCards()
                .padding(.top, DS.Space.s1 * 2)
            }
            // What each month earned, under the keys: the page that says
            // where money earns also says what it came to.
            if months.count > 1, !typeSize.isAccessibilitySize {
                StatementMonthBars(months: months, mask: mask, onOpen: nil, said: Text("Earned each month"))
                    .frame(height: StatementMonthBars.height)
                    .homePlaceCards()
                    .padding(.top, DS.Space.s3)
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, WalletCardFace.headAir)
        .padding(.bottom, DS.Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        // A deposit lands on whichever is up, its card or its row.
        .task(id: rows.filter(\.rises).map(\.id)) {
            let risen = rows.filter(\.rises).map(\.id)
            guard !risen.isEmpty else { return }
            // The page is in and still first.
            try? await Task.sleep(for: .seconds(DS.Motion.duration + 0.25))
            guard !Task.isCancelled else { return }
            // On its own: each one shown changes what this waits on, which
            // would cut the next one's landing short.
            Task { await EarnLanding.shared.land(risen, still: still) }
        }
    }

    /// The page's two acts, at rest: each a key in From and To's own shape.
    private var restHead: some View {
        MovePadWell(joined: false) {
            MovePadSide(word: String(localized: "Deposit"), text: String(localized: "Choose"), glyph: "arrow.down.to.line",
                        tone: .empty, seat: .top) { withAnimation(DS.Motion.standard) { ask(.lend) } }
            MovePadSide(word: String(localized: "Withdraw"), text: String(localized: "Choose"), glyph: "arrow.up.to.line",
                        tone: .empty, seat: .bottom) { withAnimation(DS.Motion.standard) { ask(.takeBack) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// From and To, still to choose: a row under them is the answer.
    private func askedHead(_ mode: LendMove.Mode) -> some View {
        MovePadWell(joined: false) {
            if mode == .lend, let token = move.wanted {
                MovePadSide(word: String(localized: "From"), text: token, mark: MoveRowMark(token: token),
                            tone: .answered, disabled: true, seat: .top) {}
            } else {
                MovePadSide(word: String(localized: "From"), text: String(localized: "Choose"),
                            tone: mode == .takeBack ? .open : .empty, disabled: true, seat: .top) {}
            }
            if mode == .lend {
                MovePadSide(word: String(localized: "To"), text: String(localized: "Choose"),
                            tone: .open, disabled: true, seat: .bottom) {}
            } else {
                MovePadSide(word: String(localized: "To"), text: String(localized: "Your public account"),
                            face: MoveReceiptSteps.face(YourAccountDemo.shownAddress), disabled: true, seat: .bottom) {}
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Earn's rows

    private static func some(_ units: String?) -> Bool { (units.flatMap { Decimal(string: $0) } ?? 0) > 0 }

    /// Privacy Pools' rates, asked for here: Home reads them last of all it
    /// reads, so a page opened soon after launch had none to show. One call
    /// missed leaves a rate out, so it asks again.
    private func readPoolsRates() async {
        let store = PrivateMoneyStore.shared
        for wait in [0, 3, 10] {
            try? await Task.sleep(for: .seconds(wait))
            await store.readYield(including: .ethereum)
            if store.yieldRate(symbol: "ETH") != nil, store.yieldRate(symbol: "USDC") != nil { return }
        }
    }

    /// **EVERY POOL THAT CAN EARN, A ROW EACH.** What you have in one leads
    /// its place; the rest follow with their rate alone, so the page that
    /// says what earns also says what could. A row is a door: with money in
    /// it, to its Withdraw; with none, to its Deposit; and to whichever key
    /// is down. Held for a token on Home, the rows that cannot take it dim.
    private var tableRows: [EarnTableRow] {
        let asks: EarnRows.Ask? = asking.map { $0 == .lend ? .deposit : .withdraw }, wanted = move.wanted
        var out: [EarnTableRow] = []
        func add(_ id: String, _ place: String, _ placeName: String, _ name: String, note: String? = nil, earns: String?,
                 usd: Double?, earned: Double? = nil, has: Bool, read: Bool = true, put: (() -> Void)?, take: (() -> Void)?) {
            let act: (() -> Void)? = switch EarnRows.door(held: has, asks: asks) {
            case .put: put
            case .take: take
            case .none: nil
            }
            let off = EarnRows.dims(held: has, name: name, asks: asks, wanted: wanted)
            let was = has ? EarnLanding.shared.before(id, now: usd) : nil
            let have = EarnRows.have(held: has, read: read, usd: usd)
            out.append(EarnTableRow(id: id, place: place, placeName: placeName, name: name, note: note, earns: earns,
                                    have: have.map { has && $0 == 0 ? "<1¢" : MoveSentence.money($0, whole: true) },
                                    rises: was != nil, was: was.map { MoveSentence.money($0, whole: true) },
                                    earned: has ? earned.map { $0 >= 0.01 ? LendMove.usd($0) : MoveSentence.money($0, whole: true) } : nil,
                                    worth: has ? usd ?? 0 : 0, wasWorth: was, unread: has && usd == nil, held: has, dim: off, act: act))
        }
        // Aave's and Olla's markets, in the open.
        for m in AaveLend.markets where !move.refused.contains(LendMove.key(m)) {
            let key = LendMove.key(m)
            let has = Self.some(move.lent[key]) || (m.place == .olla && move.anyOlla)
            let net = YourAccountOp.networks.first { $0.chainId == m.chainId }?.name ?? m.network
            let put: (() -> Void)? = Self.some(move.held[key]) ? { deposit(m) }
                : swapFor.map { buy in { buy(token(m), m.chainId) } }
            add(LendMove.row(m), m.place == .olla ? "olla" : "aave", m.placeName, m.symbol, note: m.place == .olla ? nil : net,
                earns: AaveLend.rateOnly(move.rates[key]), usd: move.there(m).flatMap { move.dollars($0, in: m) },
                earned: move.made(m).flatMap { move.dollars($0, in: m) }, has: has, read: move.emptyIsKnown(m),
                put: put, take: { withdraw(m) })
        }
        // Privacy Pools: what is private there sits on Aave inside the pool.
        var poolsUSD = 0.0, poolsPriced = true
        if let privately, PrivateMove.available {
            let store = PrivateMoneyStore.shared
            var seen: Set<String> = []
            for row in store.rows where row.kind == .held {
                // A test network's money has no worth, and no row.
                guard !PrivateMoney.testnets.contains(row.chainId), let network = PrivacyNetwork.forChain(row.chainId),
                      network.yield.contains(where: { $0.symbol == row.symbol }) else { continue }
                // Held with no price yet is still held: never a "$0" row.
                let usd = PrivateMoney.rowUSD(row, prices: store.shownPrices)
                guard usd != 0 else { continue }
                seen.insert(row.symbol)
                if let usd { poolsUSD += usd } else { poolsPriced = false }
                add("earn|pools|\(row.chainId)|\(row.symbol)", "pools", Self.poolsName, row.symbol,
                    earns: AaveLend.rateOnly(store.heldAPY(row)), usd: usd,
                    earned: store.earnedAmount(row).flatMap { a in store.shownPrices[row.symbol.lowercased()].map { a * $0 } },
                    has: true, put: { privately(.lend) }, take: { privately(.takeBack) })
            }
            let rates = ReceiveWords.Pools.current
            for (symbol, rate) in [("ETH", rates.ethRate), ("USDC", rates.usdcRate)] where !seen.contains(symbol) {
                add("earn|pools|\(symbol)", "pools", Self.poolsName, symbol, earns: AaveLend.rateOnly(rate), usd: nil,
                    has: false, put: { privately(.lend) }, take: nil)
            }
        }
        // Tacit: private TAC, Starfish's wstETH, the Tide Pool's pairs, the farms.
        // What earns by what others pay publishes no rate, as Make private's
        // table says of the same places.
        let varies = String(localized: "Varies")
        let account = TacitAccount.shared
        if let tacit, account.connected {
            if let r = account.reading {
                let held = r.privateTAC ?? 0, loose = (r.accountTAC ?? 0) + (r.publicTAC ?? 0)
                let price = account.tacPrice
                let put: (() -> Void)? = !TacitFirstPool.takesDeposits ? nil : loose > 0 ? { tacit(.lend) }
                    : swapFor.flatMap { buy in YourAccountTokens.appTokens[1]?.first.map { tac in { buy(tac.token, 1) } } }
                if held > 0 || put != nil {
                    add("earn|tacit", "tacit", "Tacit", "TAC", earns: AaveLend.rateOnly(account.earnRate(r)) ?? varies,
                        usd: price.map { held * $0 }, earned: r.earnedTAC.flatMap { e in price.map { e * $0 } },
                        has: held > 0, put: put, take: { tacit(.takeBack) })
                }
            }
            let starfish = TacitStarfish.shared
            if YourAccountKey.address != nil || starfish.shows {
                let held = starfish.held("wstETH")
                add("earn|starfish|wstETH", "tacit", "Tacit", "wstETH", earns: starfish.rateWords("wstETH") ?? varies,
                    usd: starfish.usd(TacitStarfish.Coin(symbol: "wstETH", amount: held)), has: held > 0, read: starfish.isCurrent,
                    put: { chrome.moveStarfish = "wstETH" }, take: { chrome.moveStarfishOut = "wstETH" })
            }
            let tide = TacitTide.shared
            if YourAccountKey.address != nil || tide.shows {
                for p in TacitTide.pools {
                    let share = tide.held.first { $0.slot == p.slot }
                    add("earn|tide|\(p.slot)", "tacit", "Tacit", p.name, earns: varies, usd: share.flatMap { tide.usd($0) },
                        has: share != nil, read: tide.isCurrent, put: { chrome.moveTideIn = p.slot }, take: { chrome.moveTideOut = p.slot })
                }
            }
            if let farms = account.farms {
                let mine = account.reading?.farmed ?? []
                let paying = TacitFarms.offered(farms, depositing: true, mine: mine)
                for p in TacitFarms.offered(farms, depositing: false, mine: mine) + paying.filter({ p in !mine.contains { $0.lpAsset == p.lpAsset } }) {
                    // Shares in no farm earn none of its rate.
                    let position = mine.first { $0.lpAsset == p.lpAsset && $0.loose != true }
                    let rate = TacitFarms.rate(p, in: farms)
                    let name = TacitFarms.name(p.pair)
                    let joins = p.pair.contains("cETH") && (!DemoMode.isActive || TacitWalk.on)
                    let put: () -> Void = { if joins, let farmJoin { farmJoin(p.lpAsset, name) } else { farmPage = true } }
                    add(TacitFarmJoin.row(p.lpAsset), "tacit", "Tacit", name, note: TacitFarms.dayLine(p),
                        // Ended, it pays nothing, which is known.
                        earns: p.pays(at: .now) ? TacitFarms.rateWords(rate) : "0%", usd: position.flatMap { account.farmUSD($0) },
                        earned: position.flatMap { held in account.tacPrice.map { held.pendingTAC * $0 } },
                        has: position != nil, read: account.isCurrent, put: paying.contains { $0.lpAsset == p.lpAsset } ? put : nil,
                        take: { if let farm { farm(p.lpAsset) } else { farmPage = true } })
                }
            }
        }
        // What you have leads its place, most first; then what pays most.
        out.sort { EarnRows.leads((held: $0.held, worth: $0.worth), (held: $1.held, worth: $1.worth)) }
        // **POINTS ARE A ROW OF THEIR OWN:** they come at their own rate (so
        // many a dollar a day) beside the interest, and what they have come
        // to is a count, never dollars. Under Privacy Pools' tokens.
        if let total = PoolPoints.shared.total, let last = out.lastIndex(where: { $0.place == "pools" }) {
            let perDay = PoolPoints.shared.byAccount.values.map(\.perDay).reduce(0, +)
            let each = EarnRows.pointsADollar(perDay: perDay, usd: poolsPriced ? poolsUSD : 0)
            // With nothing held there they lead the place, as what you have does.
            let after = out.lastIndex { $0.place == "pools" && $0.held }
                ?? (out.firstIndex { $0.place == "pools" } ?? last) - 1
            out.insert(EarnTableRow(id: "earn|pools|points", place: "pools", placeName: Self.poolsName, name: String(localized: "Points"),
                                    earns: String(localized: "\(each) a $ a day"),
                                    earned: total >= 1 ? Int(total.rounded(.down)).formatted() : String(localized: "Under 1"),
                                    held: true, dim: asks != nil), at: after + 1)
        }
        return out
    }

    /// Deposit, opened on one market: its amount is all there is left to say.
    private func deposit(_ m: AaveLend.Market) {
        withAnimation(DS.Motion.standard) {
            asking = nil
            placeAsked = false
            move.mode = .lend
            move.chainId = m.chainId
            move.symbol = m.symbol
            move.pick(nil, all: false)
            move.home = false
            open = .amount
        }
    }

    /// The line under the cards says a figure, which hidden balances keep back.
    private var paceSaysMoney: Bool { earningRows.contains { ($0.year ?? 0) > 0 || ($0.earned ?? 0) >= 0.005 } }

    /// What a year of it comes to at today's rates, and what it has earned.
    private var pace: String {
        let rows = earningRows
        let year = rows.compactMap(\.year).reduce(0, +)
        let earned = rows.compactMap(\.earned).reduce(0, +)
        let pace: String = rows.isEmpty ? String(localized: "Nothing earning yet")
            : year >= 1 ? (earned >= 0.005 ? String(localized: "About \(MoveSentence.money(year, whole: true)) a year")
                           : String(localized: "Earning about \(MoveSentence.money(year, whole: true)) a year at today's rates"))
            : year > 0 ? (earned >= 0.005 ? String(localized: "About \(LendMove.usd(year)) a year")
                          : String(localized: "Earning about \(LendMove.usd(year)) a year at today's rates"))
            : String(localized: "Earning at today's rates")
        return earned >= 0.005 && !rows.isEmpty
            ? [pace, String(localized: "earned \(LendMove.usd(earned))")].joined(separator: " · ") : pace
    }

    private struct Earning {
        let choice: MoveTokenChoice
        let usd: Double?
        let year: Double?
        /// Dollars earned above what went in.
        let earned: Double?
        /// Its rate today, where it has one.
        var rate: Double? = nil
    }

    /// Each position earning: Aave's and Olla's markets with something lent,
    /// and Tacit's private TAC. Its line says where, the rate, and what it
    /// earned since this phone first read it; a tap opens Withdraw on it.
    private var earningRows: [Earning] {
        var out: [Earning] = []
        for m in AaveLend.markets {
            let key = LendMove.key(m)
            guard let units = move.lent[key], (Decimal(string: units) ?? 0) > 0 else { continue }
            let net = YourAccountOp.networks.first { $0.chainId == m.chainId }?.name ?? m.network
            let earned = move.earned(m).flatMap { move.dollars($0.units, in: m) }
            let usd = move.dollars(units, in: m)
            // **THE NETWORK IS A WORD ON THE LINE, NEVER A SQUARE ON THE
            // MARK (design-system ruling 9, user, 2026-12-09, over the earlier
            // badge; design pass D23).** The figure still never cuts:
            // it keeps its width and the line gives way.
            let line = [AaveLend.rateOnly(move.rates[key]), net].compactMap { $0 }.joined(separator: " · ")
            out.append(Earning(choice: MoveTokenChoice(id: "earning|\(key)", symbol: m.symbol, network: net,
                                                       // Dollars or nothing: a raw amount shown while the
                                                       // price reads was a different number, clipped
                                                       // (user, 2026-11-28: "264..." then $2).
                                                       sub: usd.map { MoveSentence.money($0, whole: true) },
                                                       place: m.placeName, line: line) { withdraw(m) },
                               usd: usd, year: move.yearly(units, in: m), earned: earned, rate: move.rates[key]))
        }
        // **PRIVACY POOLS EARNS TOO:** what is private there sits on Aave
        // inside the pool, a row a token at its rate, with what 0xBow's SDK
        // says it earned. A token with no yield pool earns nothing and is
        // left to Holdings.
        if privately != nil, PrivateMove.available {
            let store = PrivateMoneyStore.shared
            for row in store.rows where row.kind == .held {
                guard let network = PrivacyNetwork.forChain(row.chainId),
                      network.yield.contains(where: { $0.symbol == row.symbol }),
                      let usd = PrivateMoney.rowUSD(row, prices: store.shownPrices), usd > 0 else { continue }
                let rate = store.heldAPY(row)
                // Its earned tokens at the price the month's Earned counts them at.
                let earned = store.earnedAmount(row).flatMap { a in store.shownPrices[row.symbol.lowercased()].map { a * $0 } }
                let net = YourAccountOp.networks.first { $0.chainId == row.chainId }?.name ?? "Ethereum"
                let line = [AaveLend.rateOnly(rate), net].compactMap { $0 }.joined(separator: " · ")
                out.append(Earning(choice: MoveTokenChoice(id: "earning|pools|\(row.chainId)|\(row.symbol)", symbol: row.symbol, network: net,
                                                           sub: MoveSentence.money(usd, whole: true),
                                                           place: Self.poolsName, line: line) { privately?(.takeBack) },
                                   usd: usd, year: rate.map { usd * $0 }, earned: earned, rate: rate))
            }
        }
        if let tacit, TacitAccount.shared.connected, let r = TacitAccount.shared.reading, let held = r.privateTAC, held > 0 {
            let price = TacitAccount.shared.tacPrice
            let apy = TacitAccount.shared.earnRate(r)
            let earned = r.earnedTAC.flatMap { e in price.map { e * $0 } }
            let usd = price.map { held * $0 }
            out.append(Earning(choice: MoveTokenChoice(id: "earning|tacit", symbol: "TAC", network: String(localized: "Tacit chain"),
                                                       sub: usd.map { MoveSentence.money($0, whole: true) },
                                                       line: AaveLend.rateOnly(apy)) { tacit(.takeBack) },
                               usd: usd, year: usd.flatMap { u in apy.map { u * $0 } }, earned: earned, rate: apy))
        }
        // The Tide Pool's shares earn swap fees, with no rate to say.
        if TacitAccount.shared.connected {
            for share in TacitTide.shared.held {
                let usd = TacitTide.shared.usd(share)
                out.append(Earning(choice: MoveTokenChoice(id: "earning|tide|\(share.slot)", symbol: share.name, network: String(localized: "Ethereum"),
                                                           sub: usd.map { MoveSentence.money($0, whole: true) }, line: TacitTide.shared.fact) {
                                       DSHaptic.selection()
                                       chrome.moveTideOut = share.slot
                                   }, usd: usd, year: nil, earned: nil))
            }
        }
        // **YOUR FARMS EARN TOO:** each position at its farm's
        // rate today, a door to its Withdraw.
        let tacitAccount = TacitAccount.shared
        if self.tacit != nil, tacitAccount.connected, let farms = tacitAccount.farms {
            // Shares in no farm earn none of its rate.
            for position in tacitAccount.reading?.farmed ?? [] where position.loose != true {
                guard let pool = farms.pools.first(where: { $0.lpAsset == position.lpAsset }) else { continue }
                let rate = TacitFarms.rate(pool, in: farms)
                let usd = tacitAccount.farmUSD(position)
                let earned = tacitAccount.tacPrice.map { position.pendingTAC * $0 }
                // The rate stops on a day: said beside it (user, 2026-11-27).
                // One line, never clipped (2026-11-27): the rate and its day.
                let line = [TacitFarms.rateWords(rate), TacitFarms.dayLine(pool)].compactMap { $0 }.joined(separator: " ")
                out.append(Earning(choice: MoveTokenChoice(id: "earning|farm|\(position.lpAsset)", symbol: TacitFarms.name(position.pair),
                                                           network: String(localized: "Ethereum"),
                                                           sub: usd.map { MoveSentence.money($0, whole: true) }, line: line) {
                                       if let farm { farm(position.lpAsset) } else { farmPage = true }
                                   },
                                   usd: usd, year: usd.flatMap { u in rate.map { u * $0 } }, earned: earned, rate: rate))
            }
        }
        return out.sorted { ($0.usd ?? 0) > ($1.usd ?? 0) }
    }

    /// The farms' rates, low to high, in Tacit's own words.
    static func farmSpan(_ rates: [Double]) -> String? {
        guard let lo = rates.min(), let hi = rates.max(), let top = TacitFarms.rateWords(hi) else { return nil }
        guard let low = TacitFarms.rateWords(lo), low != top else { return top }
        return "\(low.dropLast())–\(top)"
    }

    /// Withdraw, opened on one position.
    private func withdraw(_ m: AaveLend.Market) {
        withAnimation(DS.Motion.standard) {
            asking = nil
            move.mode = .takeBack
            move.chainId = m.chainId
            move.symbol = m.symbol
            move.pick(nil, all: false)
            move.home = false
            placeAsked = false
            open = .amount
        }
        DSHaptic.selection()
    }

    /// Face ID has the act.
    private var failedNow: Bool { if case .failed = move.stage { true } else { false } }
    private var isDone: Bool { if case .done = move.stage { true } else { false } }
    private var signing: Bool { if case .working(.signing) = move.stage { !move.faceIDPassed } else { false } }

    /// The page is named for the key that opened it.
    private var kindTitle: some View {
        MoveDeckName(title: move.mode == .lend ? String(localized: "Deposit") : String(localized: "Withdraw"))
    }

    /// Earn's home again: Deposit is where a deck opens from it next.
    private func goHome() {
        withAnimation(DS.Motion.standard) {
            open = nil
            trail.forget()
            placeAsked = false
            move.mode = .lend
            move.wanted = nil
            move.pick(nil, all: false)
            move.home = true
        }
    }

    /// From (the network), Amount.
    private var steps: [MoveDeckStep] {
        [MoveDeckStep(id: "from", word: String(localized: "From"), on: open == .network, answered: hasAny) {
            toggle(.network)
        },
         MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: open == .amount, answered: move.units != nil) {
            toggle(.amount)
        }]
    }

    /// **THE FOOT'S ONE WORD:** Hold to earn, Hold to take
    /// back; the stage while it works; Done or Try again after.
    @ViewBuilder private var footWord: some View {
        switch move.stage {
        case .done:
            MoveFootWord(word: String(localized: "Done")) {
                if inTray { chrome.moveTray = false } else { Task { await move.read(account: account) } }
            }
        case .failed:
            MoveFootWord(word: String(localized: "Try again")) { Task { await move.read(account: account) } }
        case .working:
            MoveFootWord(word: footVerb, ink: DS.textSecondary,
                         glyph: signing ? "faceid" : nil)
        case .reading:
            // **NO ACT BEFORE THE PAGE KNOWS (2026-11-27, user: "also says
            // hold to deposit but it's not active and user may not be
            // depositing").** Deposit · Withdraw is drawn once the read says
            // something is earning; until then the foot names no verb.
            EmptyView()
        case .ready where blocked != nil:
            // **THE FOOT SAYS WHY IT CAN'T ACT:** the act's place
            // holds the reason, amber, and nothing to press.
            MoveFootWord(word: blocked ?? "", ink: DS.attentionInk)
        case .ready where live && (placeAsked || (open == .place && move.units == nil && !move.claims)):
            MoveFootWord(word: String(localized: "Choose a place"), asks: true) { toggle(askBlank) }
        case .ready where live && open == .network && move.units == nil && !move.claims:
            // **THE FOOT NAMES THE OPEN LINE (the 2026-12-08 walk: From's
            // list stood open under "Choose an amount").**
            MoveFootWord(word: String(localized: "Choose a token"), asks: true) { toggle(.network) }
        case .ready where live && move.units == nil && !move.claims:
            // **THE FOOT NAMES WHAT IS MISSING, as public Send's
            // does:** never a grey Hold to deposit that says nothing.
            MoveFootWord(word: String(localized: "Choose an amount"), asks: true) { toggle(.amount) }
        case .ready:
            MoveHoldWord(word: move.claims ? String(localized: "Hold to claim")
                         : move.mode == .lend ? String(localized: "Hold to deposit") : String(localized: "Hold to withdraw"),
                         enabled: live && move.units != nil && !move.ollaUnderMinimum) {
                open = nil
                Task { await move.run(account: account) }
            }
        }
    }

    // No credit under the act (retiring the protocol credit): the sentence
    // already says "on Aave".

    /// What stops the move, said where its act would be: Olla's floor, or
    /// more than there is. Typing, the field's own note says it.
    private var blocked: String? {
        guard open != .amount, live else { return nil }
        if move.ollaUnderMinimum { return String(localized: "Withdraw 100 or more") }
        if let m = market, let have = MoveFieldNote.plain(units: move.available(m), decimals: m.decimals).flatMap({ Decimal(string: $0) }),
           let t = Decimal(string: typed.wrappedValue), t > have { return String(localized: "More than you have") }
        return nil
    }

    private var footVerb: String {
        switch move.stage {
        // The rows say each step; the act waits, as Aztec's and Railgun's do.
        // Passed at the tap, Face ID is not asked for again.
        case .working(.signing) where !move.faceIDPassed: String(localized: "Confirm with Face ID")
        case .working(.cosigning): String(localized: "Waiting for your co-signer…")
        // The act's own word: "Sending…" stood for a deposit (2026-12-08).
        case .working: move.claims ? String(localized: "Claiming…")
            : move.mode == .lend ? String(localized: "Depositing…") : String(localized: "Withdrawing…")
        default: move.claims ? String(localized: "Claim") : move.mode == .lend ? String(localized: "Deposit") : String(localized: "Withdraw")
        }
    }

}
