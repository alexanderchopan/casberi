import SwiftUI

/// **WITHDRAW FROM A TACIT FARM.** Earn's Withdraw on a farm you
/// are in, in Move's deck as Tacit's other pages are (`TacitOutSheet`): From
/// the farm, the pair, All of it; what it earned and what comes back; then
/// Tacit's three steps (claim, release, take out), the sheet going behind
/// once they start, since they ask nobody anything. The whole position comes
/// out: Tacit's farms bond a position whole, so there is no amount to type.
///
/// **OR ONLY WHAT IT EARNED:** Amount offers the TAC the position has earned
/// by itself. Tacit's first step alone, and the position stays in the farm.
struct TacitFarmOutSheet: View {
    let lpAsset: String
    var leave: () -> Void
    /// Earn · Deposit · Withdraw in the title's place.
    var header: AnyView? = nil
    @Bindable private var out = TacitFarmOut.shared
    @Bindable private var account = TacitAccount.shared
    @Environment(\.moveBack) private var moveBack
    @Environment(ShellChrome.self) private var chrome
    /// Only what it earned, the position staying in; and Amount's list open.
    @State private var earned = false
    /// The portfolio's Claim opened it, and it goes back there.
    @State private var fromPortfolio = false
    @State private var picking = false
    /// What it has earned, where that is worth a claim.
    private var canClaim: Double? {
        guard let p = position, p.pendingTAC > 0 else { return nil }
        return p.pendingTAC
    }
    private var claims: Bool { working ? out.earnedOnly : earned && canClaim != nil }

    private var position: TacitFarms.Position? {
        account.reading?.farmed?.first { $0.lpAsset == lpAsset }
    }
    private var pool: TacitFarms.Pool? { account.farms?.pools.first { $0.lpAsset == lpAsset } }
    /// "TAC/ETH", the pair as Tacit's page names it.
    private var pair: String { TacitFarms.name(position?.pair ?? pool?.pair ?? "") }
    /// The pair's two coins, by name: what comes back.
    private var coins: [String] { pair.split(separator: "/").map(String.init) }

    var body: some View {
        MoveReceiptDeck(title: claims ? String(localized: "Claim") : String(localized: "Withdraw"), inTray: true, backDisabled: out.inFlight, paper: true,
                        stamp: working && out.step == .done ? (out.earnedOnly ? String(localized: "Claimed") : String(localized: "Withdrawn")) : nil, back: {
            guard !fromPortfolio else { chrome.moveTray = false; return }
            withAnimation(DS.Motion.standard) { moveBack?() ?? leave() }
        }, header: header, lines: {
            // **THE LINES STAND WHILE IT GOES, AS EVERY PRIVATE SEND'S
            // (2026-12-12, user: "tacit should be the same as every other").**
            MoveReceiptSteps(steps: deckSteps, disabled: working)
        }, content: {
            Group {
                if working {
                    MoveDeckStatus(linesStand: true, sentence: { MovePhrase(sentenceWords) }) {
                        if let run = stepsRun { PrivateStepRows(run: run).transition(.opacity) }
                        finish
                    }
                } else if picking {
                    MoveDeckScroll { amountList }.padding(.horizontal, MovePad.inset)
                } else {
                    MoveDeckScroll { receipt }
                }
            }
        }, word: { foot })
        .onChange(of: out.step) { _, now in follow(now) }
        // In Move's tray the steps go behind it.
        .onAppear { out.onAway = chrome.moveTray ? { chrome.moveTray = false } : nil }
        .onAppear { if !out.inFlight, out.lpAsset != lpAsset { out.finish() } }
        // Its Claim is a new one: the last run's receipt, or a withdrawal that
        // failed here, is not what was pressed.
        .onAppear {
            guard chrome.moveTacitClaim else { return }
            chrome.moveTacitClaim = false
            fromPortfolio = true
            earned = true
            out.finish()
        }
        #if DEBUG || TESTS
        .onAppear { if UserDefaults.standard.string(forKey: "phoneTestFarm") == "earned" { earned = true } }
        #endif
        #if DEBUG
        .onAppear {
            if let how = UserDefaults.standard.string(forKey: "tacitFarmSample") { out.sample(how, lpAsset: lpAsset) }
        }
        #endif
    }

    /// The steps run, or they ended: the page says them, not the receipt.
    private var working: Bool {
        switch out.step {
        case .claiming, .releasing, .takingOut, .done: out.lpAsset == lpAsset
        default: false
        }
    }

    // MARK: - The deck

    /// From the farm, to Tacit, All of it: a farm bonds a position whole.
    private var deckSteps: [MoveDeckStep] {
        let usd = position.flatMap { account.farmUSD($0) }
        return [
            MoveDeckStep(id: "from", word: String(localized: "From"), answered: true,
                         value: String(localized: "\(pair) farm"), mark: MoveRowMark(token: coins.isEmpty ? "TAC" : pair), fixed: true) {},
            // It comes back private in Tacit: the well's second side, so the
            // page is bubbles as every Move page is (2026-12-11, owner).
            MoveDeckStep(id: "to", word: String(localized: "To"), answered: true, value: "Tacit", fixed: true) {},
            claims ? MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: picking, answered: true,
                                  value: String(localized: "What it earned"), fixed: canClaim == nil,
                                  // The figure is the TAC itself: its rows have nothing left to say.
                                  slip: (canClaim ?? (out.claimedTAC > 0 ? out.claimedTAC : nil)).map {
                                      .init(lead: "\(Self.figure($0)) wTAC", sub: String(localized: "What it earned"))
                                  }) {
                withAnimation(DS.Motion.standard) { picking.toggle() }
            } : MoveDeckStep(id: "amount", word: String(localized: "Amount"), on: picking, answered: true,
                             value: usd.map { String(localized: "All · \(MoveSentence.money($0, whole: false))") } ?? String(localized: "All"),
                             fixed: canClaim == nil,
                             slip: usd.map { .init(lead: MoveSentence.money($0), sub: String(localized: "All")) }) {
                if canClaim != nil { withAnimation(DS.Motion.standard) { picking.toggle() } }
            },
        ]
    }

    /// All of it, or only what it earned.
    private var amountList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                DSHaptic.selection()
                withAnimation(DS.Motion.standard) { earned = false; picking = false }
            } label: {
                amountRow(String(localized: "All"), sub: String(localized: "Leave the farm"), glyph: "tray.and.arrow.up")
            }
            .buttonStyle(RowPress())
            if let canClaim {
                Button {
                    DSHaptic.selection()
                    withAnimation(DS.Motion.standard) { earned = true; picking = false }
                } label: {
                    amountRow(String(localized: "What it earned"), sub: String(localized: "\(Self.figure(canClaim)) wTAC, and stay in"), glyph: "leaf")
                }
                .buttonStyle(RowPress())
            }
        }
    }

    private func amountRow(_ name: String, sub: String, glyph: String) -> some View {
        HStack(spacing: DSRoomChassis.headGap) {
            Image(systemName: glyph).dsGlyph(.body, weight: .regular).foregroundStyle(DS.textSecondary)
                .frame(width: DSRoomChassis.headGlyph)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).dsText(.body20).foregroundStyle(DS.textPrimary)
                Text(verbatim: sub).dsText(.label15).foregroundStyle(DS.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: DSFeed.headHeight)
        .contentShape(Rectangle())
    }

    /// **WHAT YOU GET, IN FIGURES (user, 2026-11-27: "build them all").**
    /// Each coin the position comes back as, read off the pool's reserves,
    /// the fee taken from its coin; what it earned as wTAC; then the fee and
    /// when it lands.
    @ViewBuilder private var receipt: some View {
        VStack(alignment: .leading, spacing: MoveReceipt.gap) {
            if !claims, let position, let farms = account.farms {
                VStack(alignment: .leading, spacing: 0) {
                    let coins = TacitFarms.payout(position, in: farms, fee: out.feeFor == lpAsset ? out.fee : nil)
                    ForEach(coins) { coin in
                        coinRow(coin, first: coin.id == coins.first?.id)
                    }
                }
            }
            MoveDeckFacts(facts: facts)
            if case .failed(let why) = out.step, out.lpAsset == lpAsset {
                Text(verbatim: why).dsText(.body20).foregroundStyle(DS.attentionInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: lpAsset) { await out.quote(lpAsset) }
    }

    private var facts: [MoveDeckFacts.Fact] {
        // In dollars, as every Earn page says its fee: the relay's cut is
        // paid in the pool's first coin, ETH or TAC.
        let fee = out.feeFor == lpAsset ? out.fee : nil
        let cost = fee.flatMap { f in
            f.coin == "ETH" ? account.feeCost(eth: f.amount) : f.coin == "TAC" ? account.feeCost(tac: f.amount) : nil
        }
        // A fee not yet quoted is left out, never drawn as a dash. A claim's
        // comes out of what it pays, so it has none of its own to say.
        let feeValue = claims ? nil : cost?.amount ?? fee.map { String(localized: "about \(TacitAccountRows.amount($0.amount)) \($0.coin)") }
        return (feeValue.map { [MoveDeckFacts.Fact(name: String(localized: "Fee"), value: $0, lead: .symbol("dollarsign"))] } ?? []) + [
            .init(name: String(localized: "Arrives"), value: String(localized: "In a few minutes"), lead: .symbol("clock.fill")),
            .init(name: String(localized: "Stays"), value: String(localized: "Private in Tacit"), lead: .symbol("lock.fill")),
        ]
    }

    /// Four significant places at most: "0.0512", "99.1", "1,204".
    static func figure(_ amount: Double) -> String {
        amount >= 1 ? TacitAccountRows.amount(amount)
            : amount.formatted(.number.precision(.significantDigits(1...3)))
    }

    /// One coin coming back: its mark and its amount (wTAC says it is what it
    /// earned); "about" until it lands.
    private func coinRow(_ coin: TacitFarms.Coin, first: Bool = false, about: Bool = true) -> some View {
        let figure = "\(Self.figure(coin.amount)) \(coin.name)"
        let earned = coin.name == "wTAC"
        return MoveReceiptRow(title: earned || !about ? figure : "≈ \(figure)",
                              sub: earned ? String(localized: "What it earned")
                                  : !about ? nil : first ? String(localized: "You get") : String(localized: "And")) {
            MoveFactMark(lead: .token(earned ? "TAC" : coin.name))
        }
    }

    // MARK: - The steps

    private var sentenceWords: String {
        out.earnedOnly ? String(localized: "What the \(pair) farm earned") : String(localized: "\(pair) out of Tacit's farm")
    }

    private var stepsRun: PrivateSendSteps.Run? {
        guard let run = PrivateSendSteps.shared.run, run.kind == .move, run.plan == TacitFarmOut.plan || run.plan == TacitFarmOut.claimPlan else { return nil }
        return run
    }

    /// The steps, told to the shared run; the sheet goes behind once they start.
    private func follow(_ step: TacitFarmOut.Step) {
        guard out.lpAsset == lpAsset else { return }
        let steps = PrivateSendSteps.shared
        switch step {
        case .claiming:
            if stepsRun?.isRunning != true {
                steps.forget(.move)
                steps.begin(.move, plan: out.earnedOnly ? TacitFarmOut.claimPlan : TacitFarmOut.plan, quiet: true)
                if let onAway = out.onAway, steps.sendAway(from: .tacitFarm, landed: out.earnedOnly ? String(localized: "Claimed from the farm") : String(localized: "Out of the farm")) {
                    onAway()
                }
            }
        case .releasing: steps.mark(.signing)
        case .takingOut: steps.mark(.sent)
        case .done: steps.finish()
        case .failed(let why): steps.fail(why)
        default: break
        }
    }

    /// **WHERE IT LANDED (one finish, with the coins under it):**
    /// the headline and how long it took, each coin that came back, and the
    /// door to Home, where they now are.
    @ViewBuilder private var finish: some View {
        if case .done = out.step {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                PrivateFinishLines(headline: out.earnedOnly ? String(localized: "Claimed, private in Tacit") : String(localized: "Back in Tacit, private"),
                                   note: PrivateFinish.took(out.tookSeconds))
                    .onAppear { chrome.rain(sources: ["Wallet"]) }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(paidCoins) { coin in coinRow(coin, about: false) }
                }
                DSPushRow(title: Text("See them on Home"), action: {
                    DSHaptic.selection()
                    out.finish()
                    chrome.moveTray = false
                    chrome.openHoldings(.privately, place: FeedScreen.homeTacitPlace)
                }) { EmptyView() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, DS.Space.s6)
        }
    }

    /// The coins that came back, the earned wTAC last.
    private var paidCoins: [TacitFarms.Coin] {
        var coins = out.paid.sorted { $0.key < $1.key }.map { TacitFarms.Coin(name: $0.key, amount: $0.value) }
        if out.claimedTAC > 0 { coins.append(TacitFarms.Coin(name: "wTAC", amount: out.claimedTAC)) }
        return coins
    }

    // MARK: - The foot

    @ViewBuilder private var foot: some View {
        switch out.step {
        case .claiming:
            MoveFootWord(word: String(localized: "Claiming…"), ink: DS.textSecondary)
        case .releasing, .takingOut:
            MoveFootWord(word: String(localized: "Withdrawing…"), ink: DS.textSecondary)
        case .done where out.lpAsset == lpAsset:
            MoveFootWord(word: String(localized: "Done")) {
                out.finish()
                if fromPortfolio { chrome.moveTray = false } else { leave() }
            }
        // Only what the page says is tried again: a withdrawal that failed is
        // never one tap away under the word Claim.
        case .failed where out.lpAsset == lpAsset && out.earnedOnly == claims:
            MoveFootWord(word: String(localized: "Try again")) { Task { if out.earnedOnly { await out.claim(lpAsset) } else { await out.leave(lpAsset) } } }
        default:
            if DemoMode.isActive {
                MoveFootWord(word: String(localized: "Not in the demo"), ink: DS.textSecondary)
            } else if !TacitEngine.shared.isOpen, let coSigner = YourAccountFacts.coSigners.first {
                MoveFootWord(word: String(localized: "Connect")) { Task { await account.open(coSigner: coSigner) } }
            } else if position == nil {
                MoveFootWord(word: String(localized: "Not in this farm"), ink: DS.textSecondary)
            } else {
                MoveHoldWord(word: claims ? String(localized: "Hold to claim") : String(localized: "Hold to withdraw"), enabled: TacitEngine.shared.isOpen) {
                    Task { if claims { await out.claim(lpAsset) } else { await out.leave(lpAsset) } }
                }
            }
        }
    }
}
