import SwiftUI

/// **YOUR ACCOUNT, RIGHT AFTER CREATE (prd §1457, rebuilt by §1501).**
/// Four steps in the sentence's grammar, each one that can wait — a recovery
/// key in iCloud Keychain, a co-signer in another wallet, with a co-signer a
/// spend limit, and round-ups — then the account itself, Created, with Done.
/// Nothing here touches a chain: the recovery key is made at once (free), the
/// co-signer and the limit are kept in `YourAccountSetup` and ride the first
/// move on each network, and round-ups are this phone's setting.
///
/// The walk was reviewed word by word (user, 2026-10-24: "i want to talk
/// about every word"); §1501 records each line and why.
struct MoveKeysWalk: View {
    let account: String
    var inTray = false
    /// Inert (DEBUG's `-movePreview keys`): every step draws, nothing is kept.
    var inert = false
    /// How the walk ends: Done closes Move, Receive opens it on Receive.
    enum Ending { case close, receive }
    let done: (Ending) -> Void

    /// `intro` opens the walk and is no step (prd §1741a): it says what the
    /// wallet holds, has nothing to choose, and wears no counter.
    enum Step: Int { case intro = 0, recovery, signer, limit, roundUps, created }

    @State private var step: Step
    @State private var choice = YourAccountSetup.Choice()
    @State private var connecting = false
    @State private var note: String?
    @State private var roundUps = RoundUps.Setting(on: true)
    /// The recovery key was made with the account (prd §2027): its page is
    /// skipped and the count is of two. Read once, so it never changes midway.
    private let backedUp: Bool
    /// Round-ups were turned on with the account (prd §2027): no page asks.
    private let roundedUp: Bool
    /// An account made for you on this install (prd §2027, user: "cosigner
    /// can just be something in their account they do but we just let them
    /// find"): the walk is the opening page and the end. A co-signer is
    /// Account's; a page here asks only for what could not be done for you.
    private let brief: Bool
    /// Aave's USDC rate on Base for the round-ups words, read on that step.
    @State private var roundUpsBaseRate: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(account: String, inTray: Bool = false, inert: Bool = false, step: Step = .intro,
         done: @escaping (Ending) -> Void) {
        self.account = account
        self.inTray = inTray
        self.inert = inert
        self.done = done
        _step = State(initialValue: step)
        backedUp = !inert && (YourAccountSetup.choice(for: account)?.recovery ?? false)
        roundedUp = !inert && YourAccountFirstOpen.madeHere(account) && RoundUps.setting.on
        brief = !inert && YourAccountFirstOpen.madeHere(account)
        // Picked up where it was left (DEBUG's `-keysWalk YES` reopens it).
        if !inert, let kept = YourAccountSetup.choice(for: account) { _choice = State(initialValue: kept) }
        #if DEBUG
        if inert {
            // The preview draws every key chosen; `-keysNoSigner YES` draws
            // none, so Ready offers its "Add a co-signer" row.
            let noSigner = UserDefaults.standard.bool(forKey: "keysNoSigner")
            _choice = State(initialValue: .init(recovery: true,
                                                signer: noSigner ? nil : "0x2F60D2BB84Eb8df6951F7215ef035eF052BA2725",
                                                requiresCoSigner: !noSigner))
        }
        #endif
    }

    /// The networks this phone's account is on, as the Create screen names them.
    private var networks: [YourAccountOp.Network] { YourAccountOp.networks.filter { !$0.isTest } }

    /// "1 of 3", and it never changes midway (user, 2026-11-13: it read
    /// "of 4" then "of 3"): the limit is the co-signer's second half, so
    /// it keeps the co-signer's number.
    /// Nothing is left to ask (prd §2027, user: "we don't even need to say
    /// 'create account' we can make it say 'creating account'"): the
    /// opening page says what is happening and leaves by itself.
    private var auto: Bool { brief && backedUp && roundedUp }
    /// Long enough to read the page's three lines.
    private static let autoHold: Duration = .seconds(3)

    private var stepCount: Int { 3 - (backedUp ? 1 : 0) - (brief ? 1 : 0) - (roundedUp ? 1 : 0) }
    private var stepNumber: Int {
        switch step {
        case .intro, .recovery: 1
        case .signer, .limit: backedUp ? 1 : 2
        case .roundUps, .created: stepCount
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s1) {
                // The opening page and the end are not steps: no counter.
                // One step is not counted ("1 of 1").
                if step != .created, step != .intro, stepCount > 1 {
                    Text("\(stepNumber) of \(stepCount)")
                        .dsText(.body20).foregroundStyle(DS.textSecondary)
                        // The Round-ups step holds a headline, two rows and
                        // a line: less air, so the line stays in view.
                        .padding(.bottom, step == .roundUps ? DS.Space.s2 : DS.Space.s6)
                }
                content
                    // The opening and the end are one thread: what was said stays.
                    .id(step == .created ? Step.intro : step)
                    .transition(.opacity)
                if let note {
                    Text(verbatim: note)
                        .dsText(.body20).foregroundStyle(DS.attentionInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, DS.Space.s3)
                }
            }
            .padding(.horizontal, inTray ? DSRoomChassis.leadInset - DS.Space.s4 : DSRoomChassis.leadInset)
            .padding(.top, inTray ? DS.Space.s8 : DS.Space.s6 + DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .task {
            guard auto, step == .intro else { return }
            try? await Task.sleep(for: Self.autoHold)
            guard !Task.isCancelled, step == .intro else { return }
            act()
        }
        .onAppear {
            #if DEBUG
            NSLog("keysWalk: step %d", step.rawValue)
            #endif
        }
        // Home's + hints once, for an account made now (`HomePlusGlyph`).
        .onChange(of: step) { _, now in
            if now == .created, !inert { UserDefaults.standard.set(true, forKey: HomePlusGlyph.armedKey) }
        }
    }

    // MARK: - The steps

    @ViewBuilder private var content: some View {
        // Each step is one running sentence at Move's one size (§1501), the
        // pick pink, and one line of small print at most.
        switch step {
        case .intro, .created:
            opening
        case .recovery:
            MoveFlow {
                // No line of one word (prd §2027, user: "these single words
                // on a row look weird"): each page's words break as phrases.
                MoveWord(String(localized: "Your key,"))
                MoveWord(String(localized: "backed up"))
                MoveClause(glue: String(localized: "in")) { MoveWord(String(localized: "iCloud."), ink: DS.moveInk) }
            }
            // "Device", not "iPhone": the key opens it on an iPad or a Mac on
            // the same Apple Account too. No "sign in": there is no Casberi
            // login to sign into (§1501).
            small(String(localized: "If you lose this device, you can open your account on another device."))
        case .signer:
            MoveFlow {
                MoveWord(String(localized: "A co-signer"))
                // Everything, not sends alone (prd §2027, user: "its not 'for
                // sends' its for all things. so say transactions").
                MoveClause(glue: String(localized: "for every")) { MoveWord(String(localized: "transaction."), ink: DS.moveInk) }
            }
            // **RECOMMENDED, AND WHY (prd §1741a, user: "it really makes
            // aztec easier to use. how can we somehow say its good to turn
            // on"; "i like recommended. and say use another wallet to approve
            // every send and swap. i think the aztec line comes after").**
            // The word leads in the primary ink; when it lands moved to the
            // next step, where it is required (§1499).
            Text(Self.signerWords)
                .dsText(.body20).foregroundStyle(DS.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DS.Space.s4)
        case .limit:
            // One switch, never an amount (prd §1570): required or not.
            MoveFlow {
                MoveWord(String(localized: "Require your co-signer"))
                MoveClause(glue: String(localized: "for every")) { MoveWord(String(localized: "transaction."), ink: DS.moveInk) }
            }
            small(String(localized: "Activates on your first move. You can turn it off later in Settings. Getting your account back needs it too."))
        case .roundUps:
            // **THE PAYOFF, NOT THE MECHANISM (prd §1741, user: "save change,
            // earn interest, privately works. i mean it moves to private
            // balance").** A tester met "Round up your sends into Round-ups."
            // and asked whether privacy was the point. The line under it says
            // when the change turns private and that it earns at both stages;
            // the step is $1 or $5, and the example follows the pick.
            MoveFlow {
                MoveWord(String(localized: "Round up,"))
                MoveWord(String(localized: "earn on it,"))
                MoveWord(String(localized: "privately."), ink: DS.moveInk)
            }
            // One control under the headline, then one paragraph in one size
            // that follows the pick (prd §1741a, user, of the pick beside the
            // foot's acts: "ugly and weird"; of four pieces in three sizes:
            // "this looks messy").
            // The sums as Move's large rows, each saying what it saves, and
            // one line (prd §1803, user: "no pill buttons; far less text").
            MoveSecurity.RoundUpStepPick(setting: $roundUps)
                .padding(.top, DS.Space.s2)
            // The same words as Account's Round-ups tray (user, 2026-11-22):
            // where the change goes, as USDC, in public then private, and
            // what each earns, read live (`MoneyPlate.roundUps`).
            small(MoneyPlate.roundUps(
                step: roundUps.step == 5 ? 5 : 1, baseRate: roundUpsBaseRate,
                privateRate: YourAccountDemo.isDemo(account) ? 0.0379 : PrivateMoneyStore.shared.yieldRate(symbol: "USDC"),
                privateFee: YourAccountDemo.isDemo(account) ? "20" : PrivateMoneyStore.shared.yieldFeePercent(symbol: "USDC")))
                .task {
                    if roundUpsBaseRate == nil {
                        roundUpsBaseRate = await MoneyPlate.baseUSDCRate(demo: YourAccountDemo.isDemo(account))
                    }
                    if PrivateMove.available, !YourAccountDemo.isDemo(account) {
                        await PrivateMoneyStore.shared.readYield(including: .ethereum)
                    }
                }
        }
    }

    /// **THE FIRST RUN IS ONE THREAD (owner, 2026-12-21: "feels like a chat and
    /// looks like a chat").** Two pages took each other's place, each a
    /// headline; now Casberi says it line by line, the account is made under
    /// what was said, and its two sides arrive last, with your reply at the
    /// thumb. The words are the ones ruled on 2026-12-21.
    @ViewBuilder private var opening: some View {
        let said = String(localized: "Casberi Wallet shows you all of it\nand moves it privately.").components(separatedBy: "\n")
        // **CASBERI ANSWERS THE RAIN (owner, 2026-12-22: "you can do better on
        // the part that follows").** The cover was every app talking at once;
        // here one speaker answers, its mark beside its last bubble as a
        // chat's is. The row of app faces is gone (the cover showed them, each
        // with its line), and making the account is three dots typing, which
        // the answer replaces, never a spinner beside a label.
        VStack(alignment: .leading, spacing: HomeThread.gap) {
            VStack(alignment: .leading, spacing: HomeThread.close) {
                spoken(last: false) {
                    says(Text(verbatim: String(localized: "Your money is scattered across apps and your crypto moves in public.")),
                         run: .init(opens: true, ends: false))
                }
                .bubbleArrives(0, from: DSBubble.dealt, once: true)
                spoken(last: step != .created && !auto) {
                    says(Text(verbatim: said[0] + " ")
                         + Text(verbatim: said.count > 1 ? said[1] : "").foregroundStyle(DS.moveInk),
                         run: .init(opens: false, ends: step != .created && !auto))
                }
                .bubbleArrives(3, from: DSBubble.dealt, once: true)
                if step == .created {
                    spoken(last: true) {
                        says(Text(verbatim: String(localized: "Your account") + " ")
                             + Text(verbatim: String(localized: "is ready.")).foregroundStyle(DS.moveInk),
                             run: .init(opens: false, ends: true))
                    }
                    .transition(lands(0))
                } else if auto {
                    spoken(last: true) {
                        DSTypingBubble()
                            .accessibilityLabel(Text("Creating account"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .bubbleArrives(6, from: DSBubble.dealt, once: true)
                    .transition(.opacity)
                }
            }
            if step == .created {
                side(String(localized: "Public"), String(localized: "Get paid. Spend it."),
                     networks.map(\.name).sorted().joined(separator: ", "), yours: false)
                    .padding(.leading, Self.speaker + DS.Space.s2)
                    .transition(lands(1))
                side(String(localized: "Private"), String(localized: "Keep it. Nobody sees it."),
                     "Aztec, Privacy Pools, Railgun", yours: true)
                    .transition(lands(2))
            }
        }
        .animation(DS.Motion.folder, value: step == .created)
        .modifier(DSBubbleClock())
    }

    /// Casberi's mark, a speaker's size beside a bubble.
    private static let speaker: CGFloat = 28

    /// A told bubble with who says it: the mark stands beside the last of a
    /// run and the others keep its column, as a chat's do.
    private func spoken<Bubble: View>(last: Bool, @ViewBuilder _ bubble: () -> Bubble) -> some View {
        HStack(alignment: .bottom, spacing: DS.Space.s2) {
            CasberiAppIcon(size: Self.speaker)
                .opacity(last ? 1 : 0)
                .accessibilityHidden(true)
            bubble()
        }
    }

    /// A bubble that arrives after the page's own opening has landed: it
    /// grows from its speaker's corner in turn, or fades where motion is off.
    private func lands(_ order: Int) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: DSBubble.dealt, anchor: .bottomLeading).combined(with: .opacity)
                .animation(DS.Motion.folder.delay(Double(order) * 0.12)),
            removal: .opacity)
    }

    private func says(_ words: Text, run: DSThreadRun = .init()) -> some View {
        words.dsText(.body20).foregroundStyle(DS.newsInk)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            // One run from one speaker: only its last bubble wears the point.
            .background(DSBubble.quiet, in: DSBubble.says(run: run))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static var signerWords: AttributedString {
        var lead = AttributedString(String(localized: "Recommended."))
        lead.foregroundColor = DS.textPrimary
        return lead + AttributedString(" " + String(localized: "Use another wallet to approve every transaction. It also serves as the external wallet Aztec requires."))
    }

    private func side(_ title: String, _ line: String, _ places: String, yours: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).dsText(.heading40).foregroundStyle(DS.textPrimary)
            Text(verbatim: line).dsText(.body20).foregroundStyle(DS.textSecondary)
                .padding(.top, DS.Space.s1)
            Text(verbatim: places).dsText(.subhead15).foregroundStyle(DS.textSecondary)
                .padding(.top, DS.Space.s4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, DS.Space.s4 + DS.Space.s1)
        .padding(.vertical, DS.Space.s4)
        .background(yours ? DSBubble.lifted : DSBubble.news,
                    in: yours ? DSBubble.reply() : DSBubble.told())
        .frame(maxWidth: .infinity, alignment: yours ? .trailing : .leading)
    }

    private func small(_ words: String) -> some View {
        Text(verbatim: words)
            .dsText(.body20).foregroundStyle(DS.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, DS.Space.s4)
    }

    // MARK: - The foot

    /// The opening's and the end's acts are replies, as Home's are: the verb
    /// in the white pill at the thumb, what puts it off a quiet word under it.
    @ViewBuilder private var reply: some View {
        VStack(alignment: .trailing, spacing: 0) {
            if verbEnabled { DSAskButton(word: verb) { act() } }
            if step == .created {
                Button {
                    DSHaptic.selection()
                    done(.close)
                } label: {
                    Text(String(localized: "Later")).dsText(.label15).foregroundStyle(DS.textSecondary)
                        .padding(.horizontal, DS.Space.s4)
                        .padding(.vertical, DS.Space.s3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, inTray ? DSRoomChassis.leadInset - DS.Space.s4 : DSRoomChassis.leadInset)
        .modifier(MoveFootClearance(inTray: inTray))
        .background { if inTray { DS.surfaceSheet } else { DSPageBackground() } }
    }

    @ViewBuilder private var foot: some View {
        if step == .intro || step == .created { reply } else { steps }
    }

    private var steps: some View {
        // **THE WALK'S ACTS ARE MOVE'S CARDS (prd §1803):** the step's act
        // in the pick's card, what puts it off in the grey one beside it,
        // as Move's foot draws Back and its verb (§1781, §1801).
        HStack(spacing: DS.Space.s3) {
            Button { advance() } label: {
                Text(String(localized: "Later"))
                    .dsText(.heading20).foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, DS.Space.s6)
                    .frame(minHeight: MoveSentence.actHeight)
                    .background(RoundedRectangle(cornerRadius: DS.Radius.widget, style: .continuous).fill(DS.fillStrong))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressSpring())
            .disabled(connecting)
            Button { act() } label: { MoveSentence.actCard(verb, on: verbEnabled) }
                .buttonStyle(PressSpring())
                .disabled(!verbEnabled)
        }
        .padding(.horizontal, inTray ? DSRoomChassis.leadInset - DS.Space.s4 : DSRoomChassis.leadInset)
        .modifier(MoveFootClearance(inTray: inTray))
        .background { if inTray { DS.surfaceSheet } else { DSPageBackground() } }
    }

    private var verb: String {
        switch step {
        case .intro: auto ? String(localized: "Creating account") : String(localized: "Create account")
        case .recovery: String(localized: "Add")
        case .signer: connecting ? String(localized: "Connecting…") : String(localized: "Connect")
        case .limit: String(localized: "Require")
        case .roundUps: String(localized: "Turn on")
        case .created: String(localized: "Add money")
        }
    }

    private var verbEnabled: Bool {
        switch step {
        case .intro: !auto
        case .signer: !connecting
        case .limit: true
        default: true
        }
    }

    private func act() {
        note = nil
        switch step {
        case .intro:
            // Everything was done for you (prd §2027, user: "rain tiles
            // then the wallet and apps privately onboarding screen then
            // land on the new home"): the opening page, then Ready. A send's own page
            // shows its round-up before you confirm it.
            // **THEN READY, WITH THE CO-SIGNER OFFERED (user, 2026-12-07:
            // "we could give them the option on that page to set up
            // cosigner").** The opening no longer closes onto Home: it moves
            // to Ready, which says where your money is and offers a co-signer
            // as one row, never a step you must answer.
            if brief, backedUp, roundedUp {
                DSHaptic.success()
                withAnimation(DS.Motion.standard) { step = .created }
                return
            }
            advance()
        case .recovery:
            if !inert {
                do {
                    try YourAccountRecovery.make(for: account)
                } catch {
                    note = String(localized: "iCloud Keychain did not take the key. Add it later in Wallet › Your account.")
                    return
                }
            }
            choice.recovery = true
            DSHaptic.success()
            advance()
        case .signer:
            guard !inert else { advance(); return }
            connecting = true
            Task {
                defer { connecting = false }
                do {
                    let owner = try await SignerRequestSheet.choose(on: networks.map(\.chainId), account: account)
                    // A contract (a smart wallet) cannot sign for the account.
                    if try await YourAccountChain.isContract(YourAccountOp.base, owner) {
                        note = String(localized: "That wallet is a contract, not one whose key you hold")
                        return
                    }
                    guard owner.caseInsensitiveCompare(account) != .orderedSame else {
                        note = String(localized: "That is your account's own address")
                        return
                    }
                    choice.signer = owner
                    DSHaptic.success()
                    advance()
                } catch {
                    note = SignerRequestSheet.proofWords(error)
                        ?? String(localized: "No wallet connected. Try again, or add one later.")
                }
            }
        case .limit:
            choice.requiresCoSigner = true
            DSHaptic.success()
            advance()
        case .roundUps:
            if !inert { RoundUps.setting = roundUps.simple }
            DSHaptic.success()
            advance()
        case .created:
            // Add money opens Move on Receive: the address, to copy or share.
            done(.receive)
        }
    }

    /// The next step, kept as it goes; the limit only stands with a
    /// co-signer, and Created ends the walk.
    private func advance() {
        note = nil
        if !inert { YourAccountSetup.save(choice, for: account) }
        let next: Step
        switch step {
        case .intro: next = !backedUp ? .recovery : !brief ? .signer : roundedUp ? .created : .roundUps
        case .recovery: next = !brief ? .signer : roundedUp ? .created : .roundUps
        case .signer: next = choice.signer != nil ? .limit : roundedUp ? .created : .roundUps
        case .limit: next = roundedUp ? .created : .roundUps
        case .roundUps, .created: next = .created
        }
        #if DEBUG
        NSLog("keysWalk: step %d recovery=%@ signer=%@ limit=%@ roundUps=%@", next.rawValue, choice.recovery ? "yes" : "no",
              choice.signer ?? "none", choice.required ? "required" : "none",
              RoundUps.setting.on ? "\(RoundUps.setting.step)/\(RoundUps.setting.target.symbol)" : "off")
        #endif
        withAnimation(DS.Motion.standard) { step = next }
    }
}
