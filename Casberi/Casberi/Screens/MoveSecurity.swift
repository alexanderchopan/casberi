import LocalAuthentication
import SwiftUI

/// **YOUR ACCOUNT'S KEYS (prd §1427, in the Wallet's Security tile since
/// §1436)**: the canvas's rows —
/// a name, a line that says the state, and a verb only where there is
/// something to do. Who signs, network by network (this iPhone, or another
/// device the recovery key can move it from); the recovery key and where it
/// is on; and the key that changes with every send.
///
/// Every line is read from the chain on open — the shared signer's key and
/// the Safe's owners — never remembered, because each network keeps its own.
/// Sign and Revoke are not drawn until they work (§83).
struct MoveSecurity: View {
    /// Which of Settings' pages this draws (money only, 2026-12-19): each
    /// bubble opens one plate. The account's reads run whichever it is.
    enum Part { case accounts, security, saving }
    var part: Part = .security
    let account: String
    /// Raises the savings goal's tray; nil where there is none to raise.
    var openGoal: (() -> Void)? = nil
    /// Your accounts' Public lines past the Safe: the Safes you hold a key to
    /// (prd §1937). Drawn by the Wallet, which reads them.
    var publicLines: AnyView? = nil
    /// Following, under Your accounts (prd §1947): the line the Wallet draws.
    var following: AnyView? = nil
    /// Your accounts' Private lines: Privacy Pools, Railgun, Aztec (prd §1947).
    var privateLines: AnyView? = nil
    @Environment(ShellChrome.self) private var chrome

    typealias Op = YourAccountOp
    typealias Chain = YourAccountChain

    struct Standing: Identifiable {
        let network: Op.Network
        let deployed: Bool
        /// The index of this phone's key the network answers to; nil when
        /// another device's key signs there (or it is not there yet).
        let keyIndex: Int?
        let recovery: Chain.RecoveryState
        /// Owners that are plain addresses: keys the person holds outside
        /// Casberi (the shared signer and the recovery key are contracts),
        /// less the keys exported from this phone.
        let outside: [String]
        /// Plain-key owners this phone exported (prd §1493).
        let exported: [String]
        /// How many keys a send needs (prd §1447); nil when not there yet.
        let threshold: Int?
        var id: Int { network.chainId }
    }

    @State private var standings: [Standing] = []
    /// The networks a read failed on, any read: named, never dropped, and
    /// nothing is offered until they answer (prd §1549).
    @State private var unread: [Op.Network] = []
    @State private var reading = false
    @State private var hasRecoveryKey = false
    /// The row acting and what its verb says meanwhile; every other row's
    /// verb waits, in its own word.
    @State private var working: (row: String, label: String)?
    /// The outside key's field, open after Add.
    @State private var addingOutside = false
    @State private var outsideText = ""
    @FocusState private var outsideFocused: Bool
    /// The co-signer switch's tray: true turning it on, false off; nil shut.
    @State private var coSignerTray: Bool?
    /// Each network's step while the switch walks them.
    @State private var coSignerSteps: [Int: CoSignerStep] = [:]
    @State private var coSignerWalking = false
    @State private var roundUps = YourAccountDemo.isOn ? YourAccountDemo.roundUps : RoundUps.setting
    @State private var roundUpsTray = false
    /// How your accounts work (prd §1948).
    @State private var guideOpen = false
    /// Export keys, the list of what each account hands over.
    @State private var exportOpen = false
    /// Whether there is a private root to export Railgun's words from, read
    /// once as the tray opens (a Keychain read is never a body's, §628).
    @State private var exportHasRoot = false
    /// Aave's USDC rate on Base, for the Round-ups plate's Earns row; read
    /// when the tray opens, nil until then or when unread.
    @State private var roundUpsBaseRate: Double?
    /// Whether private money is on this phone alone (prd §1562), read in a
    /// task: the Keychain and the store, never in a body.
    @State private var privateBackup: PrivateRoot.Backup = .fine
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    /// **TWO SECTIONS, SEVEN ROWS, NO LINES (prd §1496, user: "the two
    /// sections … is better b/c spend limit and round ups are different type
    /// than the key stuff"; "perhaps those things don't need subtext either").**
    /// Keys and Spending are the Feed's section names (`SectionPanelName`,
    /// `heading24`, the glyph in its column); every row is a name and ONE
    /// trailing word — a fact in grey, the verb in the pick's ink where there
    /// is something to do, a state in amber where something is missing. The
    /// lines that read as technical (key indexes, "a new key with every
    /// send", the network list on every row) are gone; the networks are one
    /// row, said once.
    var body: some View {
        // **THREE PLATES (prd §1947, amending §1937):** Your accounts, then
        // Security, who signs and how it is reached, then Saving.
        VStack(alignment: .leading, spacing: DS.Space.s4) {
            if part == .accounts { accountsPlate }
            if part == .security {
            AccountPlate(name: String(localized: "Security"), glyph: Self.keysGlyph) {
            row(title: String(localized: "Signs from"), value: deviceValue,
                verb: canMoveHere ? (ThisDevice.use, moveHere) : nil)
            // **ONE BACKUP ROW (prd §1803, user: "One 'Backup' row replaces
            // 'Recovery keys' and 'Private balance'").** Add where there is
            // no recovery key yet, "iCloud Keychain" when everything is
            // saved, "Not backed up" in amber where iCloud is off or private
            // money sits on this phone alone, with the fix beside or under it.
            // iCloud Keychain off: the fix is the line's own verb, never a
            // second line under it (prd §1944).
            row(title: Self.backupTitle, value: backupValue.text, tone: backupValue.tone,
                verb: backupOff ? (String(localized: "Turn on"), {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }) : backupVerb)
            if coSignerSwitchable {
                coSignerSwitchRow
            } else {
            row(title: String(localized: "Co-signer"), value: outsideValue.text, tone: outsideValue.tone,
                verb: addingOutside ? nil : outsideVerb.map { word in
                    // Add opens the field; Finish puts the key already on one
                    // network on the rest.
                    (word, { if outsideOwner == nil {
                        withAnimation(DS.Motion.standard) { addingOutside = true }
                    } else { addOutside() } })
                })
            }
            // Aztec's co-signer rule is said where it applies, in Move, not
            // under the row (prd §1937, user: "the cosigner section looks busy").
            if addingOutside { outsideField }
            // Named for what it is: the way out to another wallet (prd §1803).
            // It opens Export keys, every account and what leaves with it
            // (2026-12-08); a Safe key already out is the fact beside it.
            AccountLine(label: String(localized: "Export"), value: exportedKey.map(YourAccount.short),
                        end: .opens, action: { openExport() })
            // Tor is Privacy's (money only, 2026-12-19).
            }
            }
            if part == .saving {
            // **SAVING, ITS OWN PLATE (prd §1947):** round-ups and the goal
            // they fill put money away ("Saving", not "Spending", §1803).
            AccountPlate(name: String(localized: "Saving"), glyph: Self.savingGlyph) {
                roundUpsRow
                // Beside Round-ups, which feed it (prd §1700f item 10).
                if let openGoal { savingsGoalRow(openGoal) }
            }
            }
            // Said once, under the keys, only on a device that cannot open
            // them (§1442n item 3; user: "the user will have created their
            // account on the device they are reading this on"): the fact is
            // the account's, not either key's, and which device that was the
            // app does not know.
            if part == .security, !elsewhere.isEmpty {
                Text("\(names(elsewhere)) \(elsewhere.count == 1 ? "opens" : "open") from the device this account was created on.")
                    .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, DS.Space.s2)
            }
        }
        // The co-signer switch's tray (prd §1570); a walk continues if it is
        // pulled down, and the row says so.
        .sheet(isPresented: Binding(get: { coSignerTray != nil }, set: { shown in
            if !shown { coSignerTray = nil; if !coSignerWalking { coSignerSteps = [:] } }
        })) { coSignerTraySheet }
        .sheet(isPresented: $roundUpsTray) { roundUpsTraySheet }
        .sheet(isPresented: $guideOpen) { AccountsGuideTray() }
        .sheet(isPresented: $exportOpen) {
            ExportKeysTray(safe: exportSafeLine,
                           railgun: exportHasRoot ? { export(.railgun) } : nil,
                           aztec: AztecAccountStore.shared.isShown && AztecProver.isAvailable ? { export(.aztec) } : nil,
                           fresh: DemoMode.isActive ? [] : FreshExport.funded(FreshReceive.shared.entries) + FreshExit.exportable,
                           openFresh: { entry in
                               Task { @MainActor in
                                   if let key = await FreshExport.reveal(entry) { FreshExport.present(entry, key: key) }
                               }
                           })
        }
        // Settings' Security bubble says what this page last found, and only
        // what it found (`SettingsBackup`).
        .onChange(of: backupVerdict, initial: true) { _, verdict in
            if let verdict { SettingsBackup.shared.remember(verdict, account: account) }
        }
        // Read again whenever a send lands (`MoveSentence` bumps the rooms'
        // revision): a first send creates the account and moves its key.
        .task(id: "\(account)·\(chrome.roomRevision)") { await readUntilAnswered() }
        .task(id: PrivateMoneyStore.shared.notes.map(\.id)) { readPrivateBackup() }
        // Tor connecting late reads what failed again, unasked (prd §1549).
        .onChange(of: TorStatus.shared.state) { _, now in
            if case .ready = now, !unread.isEmpty, !reading { Task { await read(unread) } }
        }
        .task {
            #if DEBUG
            // `-moveOutsideDraft "<address>"`: the outside key's field open and
            // filled, because a `simctl`-booted simulator drops typed characters.
            if let draft = UserDefaults.standard.string(forKey: "moveOutsideDraft"), outsideText.isEmpty {
                addingOutside = true
                outsideText = draft
            }
            // `-accountsGuide YES|safe|pools|railgun|aztec`: How your accounts
            // work raised at mount, that account open (`AccountsGuideTray`).
            if UserDefaults.standard.string(forKey: "accountsGuide") != nil { guideOpen = true }
            // `-exportKeyPreview intro|shown`: the export page raised at mount,
            // `shown` with a key created here and put on no network — the
            // page's look, never a key that opens anything.
            // `phrase` is Railgun's page over BIP-39's all-zero sample words;
            // `list` is Export keys itself.
            if let preview = UserDefaults.standard.string(forKey: "exportKeyPreview") {
                UserDefaults.standard.removeObject(forKey: "exportKeyPreview")
                try? await Task.sleep(for: .seconds(1.5))
                NSLog("exportKey: preview %@", preview)
                if preview == "list" { openExport(); return }
                let nets = Op.networks.filter(YourAccountExport.eligible)
                var stage = MoveExportKey.Stage.intro
                var which = MoveExportKey.Which.safe
                if preview == "shown", let key = try? YourAccountExport.create() {
                    stage = .shown(key, on: nets.map(\.name), failed: [])
                }
                if preview == "phrase", let words = RecoveryPhrase.words(entropy: [UInt8](repeating: 0, count: 32)) {
                    stage = .phraseShown(words)
                    which = .railgun
                }
                MoveExportKey.present(account: account, networks: nets, which: which, stage: stage) {}
            }
            #endif
        }
    }

    // **A ROW STARTS UNDER ITS SECTION'S NAME (§1496, §1814).** These rows
    // have no lead of their own. They were indented past the header's glyph
    // column to stand under the name; the name is at the left edge now, and
    // so are they (user, 2026-11-15, of Keys and Connection: "is this weird
    // that these aren't left justified on account?").

    // MARK: - Private balance (prd §1562)

    private func readPrivateBackup() {
        #if DEBUG
        let notes = PrivateMoneyStore.shared.notes
        privateBackup = PrivateRoot.backup(holdsPrivate: !notes.isEmpty,
                                           deviceOnlyHolds: PrivateAccount.legacyExists && PrivateMigration.needed(notes),
                                           iCloud: PrivateRootKey.iCloudSignedIn)
        #endif
    }

    static var backupTitle: String { String(localized: "Backup") }
    static var exportTitle: String { String(localized: "Move to another wallet") }
    static let savingGlyph = "banknote"

    /// iCloud is off on this device: nothing kept in iCloud Keychain leaves
    /// it, so the row may not say "iCloud Keychain" (the demo holds no key).
    private var backupOff: Bool {
        !DemoMode.isActive && !YourAccountDemo.isDemo(account) && !PrivateRootKey.iCloudSignedIn
    }

    /// Backed up, or not; nil while the page is still reading.
    private var backupVerdict: Bool? {
        guard unsettled == nil, backupValue.text != nil else { return nil }
        return backupValue.tone != DS.attentionInk
    }

    private var backupValue: (text: String?, tone: Color) {
        if let unsettled { return (unsettled, DS.textSecondary) }
        if backupOff || privateBackup == .deviceOnly { return (String(localized: "Not backed up"), DS.attentionInk) }
        return recoveryValue
    }

    /// The fix beside the fact: Add or Finish the recovery key, or Back up
    /// private money that sits on this phone alone (prd §1562). With iCloud
    /// off the fix is the line's Turn on (prd §1944).
    private var backupVerb: (String, () -> Void)? {
        guard unsettled == nil, !backupOff else { return nil }
        if let word = recoveryVerb { return (word, setUp) }
        if privateBackup == .deviceOnly { return (String(localized: "Back up"), backUpPrivate) }
        return nil
    }


    private func backUpPrivate() {
        #if DEBUG
        working = (Self.backupTitle, String(localized: "Backing up…"))
        Task {
            let outcome = await PrivateMigration.run(context: modelContext)
            working = nil
            if case .failed(let why) = outcome { chrome.flash(why) }
            readPrivateBackup()
        }
        #endif
    }

    /// Who signs, as a section's glyph: a person with a key. Not Permissions'
    /// bare key (who can spend FROM you) and not Your account's shield.
    static let keysGlyph = "person.badge.key"
    static let connectionGlyph = "globe"

    /// **YOUR ACCOUNTS (prd §1947, user: "the user will want to know what
    /// their accounts are", "they will also want to know and copy their
    /// addresses").** How your accounts work first (its own tray, prd
    /// §1948); then Public, the Safe and the Safes you
    /// hold a key to; Private, each private account; Following, the
    /// read-only accounts. Each account its name, where it is, and its copy.
    ///
    /// **NOT ONE WALL (owner, 2026-12-10):** the name and its door stand on
    /// the page, and each group is its own short bubble (`AccountBubble`),
    /// `DSBubble.gap` between them.
    @ViewBuilder private var accountsPlate: some View {
        VStack(alignment: .leading, spacing: DSBubble.gap) {
            VStack(alignment: .leading, spacing: 0) {
                SectionPanelName(name: String(localized: "Your accounts"), glyph: "", inset: 0)
                AccountLine(label: String(localized: "How your accounts work"), end: .opens,
                            action: { guideOpen = true })
            }
            // **PRIVATE FIRST, IN EVERY LIST (user, 2026-12-08).**
            if let privateLines {
                AccountBubble {
                    AccountSubhead(text: String(localized: "Private"))
                    privateLines
                }
            }
            AccountBubble {
                AccountSubhead(text: String(localized: "Public"))
                if unread.isEmpty || reading {
                    // Its copy glyph stands on the demo too, as the private
                    // places' do: the demo says it acts later (2026-12-05 walk).
                    AccountCopyRow(name: "Safe", line: NetworkList.on(Self.publicNetworks), mark: "brand-safe", copy: {
                        if YourAccountDemo.isDemo(account) { chrome.flash(YourAccountDemo.actsLater); return }
                        DSPasteboard.copy(account)
                        chrome.flash(String(localized: "Address copied"), tone: .success)
                    })
                } else {
                    // A network that did not answer says so, with its fix (prd §1548).
                    row(title: "Safe", value: networksValue, tone: DS.attentionInk, short: networksShort,
                        verb: (String(localized: "Try again"), { _ = Task { _ = await read() } }))
                }
            }
            // Safes you sign for: its own subhead, its own bubble.
            if let publicLines { AccountBubble { publicLines } }
            if let following {
                AccountBubble {
                    AccountSubhead(text: String(localized: "Following"))
                    following
                }
            }
        }
    }

    /// The public networks the Safe is good on, A–Z (user, 2026-11-13).
    static var publicNetworks: [String] {
        Op.networks.filter { !$0.isTest }.map(\.name)
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// A row (prd §1496): its name, then the fact in grey and, where there is
    /// something to do, the verb in the pick's ink — both when a fact stands
    /// beside a verb ("…d203" then "Finish"). A row acting shows its word
    /// ("Setting up…") in the verb's place, grey.
    private func row(title: String, value: String?, tone: Color = DS.textSecondary, short: String? = nil,
                     verb: (String, () -> Void)?) -> some View {
        // **A LINE (prd §1937, §1944):** the name, the fact at the trailing
        // edge (grey, or its state's ink), the verb at the end in the pick's
        // ink, and the whole line is the verb. A line with no verb is a fact
        // and takes no tap.
        let acting = working?.row == title
        let end: AccountLineEnd = acting ? .acts(working!.label, busy: true)
            : verb.map { AccountLineEnd.acts($0.0, busy: working != nil) } ?? .states
        return AccountLine(label: title, value: acting ? nil : value, ink: tone, short: short,
                           end: end, action: verb?.1)
    }

    /// The demo's account changes no key (§1475): it says so, and nothing runs.
    private func demoSays() -> Bool {
        guard YourAccountDemo.isDemo(account) else { return false }
        chrome.flash(YourAccountDemo.actsLater)
        return true
    }

    // MARK: - Round-ups (prd §1452)

    /// Under the spend limit (user: "same place we have spend limits"): one
    /// row whose trailing word says the setting ("$1, buys ETH", or Off) and
    /// opens the one glass menu — the switch, $1 or $5, and what it buys,
    /// the tokens with their marks (prd §1452, §1496). The sentence under it
    /// says the one thing the word cannot: when the change is spent.
    /// The savings goal (prd §1667, moved here by §1700f item 10): what both
    /// private balances hold against it, or Set. Its tray says the rest.
    private func savingsGoalRow(_ open: @escaping () -> Void) -> some View {
        let goal = SavingsGoalStore.shared.shown
        let saved = SavingsGoal.savedNow()
        // Past the goal, "$1K of $500" read backwards (2026-12-05): a goal
        // met says so, at the goal's own figure.
        let word = goal.map { BalancePrivacy.shared.withheld ? SavingsGoal.percent(saved: saved, goal: $0)
            : saved >= $0.dollars ? String(localized: "\(WalletValue.money($0.dollars)) reached")
            : String(localized: "\(WalletValue.money(saved)) of \(WalletValue.money($0.dollars))") } ?? String(localized: "Set")
        // Unset, "Set" is the line's verb; set, the figure opens its tray.
        return AccountLine(label: String(localized: "Goal"), value: goal == nil ? nil : word,
                           end: goal == nil ? .acts(word) : .opens, action: open)
            .accessibilityLabel(Text("Savings goal, \(word)"))
    }

    @ViewBuilder private var roundUpsRow: some View {
        // The setting and its tray (the switch, $1 or $5, what it buys):
        // one line, its word where values start (prd §1937).
        AccountLine(label: String(localized: "Round-ups"), value: roundUpWord, end: .opens,
                    action: { roundUpsTray = true })
        .accessibilityLabel(Text("Round-ups, \(roundUpWord)"))
        .task {
            // Where round-ups move privately on Ethereum: the pool's smallest
            // deposit, read live for the sentence below (prd §1567).
            if PrivateMove.available {
                await PrivateMoneyStore.shared.readYield(including: .ethereum)
            }
        }
    }

    private func saveRoundUps(_ change: (inout RoundUps.Setting) -> Void) {
        withAnimation(DS.Motion.standard) { change(&roundUps) }
        let was = RoundUps.setting.on
        RoundUps.setting = roundUps
        // Off, what is set aside reads as lent, so Withdraw offers it.
        if was != roundUps.on, !YourAccountDemo.isDemo(account) {
            Task { await LendMove.holdings.read(account: account) }
        }
    }

    /// **ROUND-UPS IN A TRAY (user, 2026-10-27: "same for roundups").** One
    /// sentence, Move's way: its pink words are the choices, the target's in
    /// the glass box Move opens (tokens by network, then your private
    /// balance); the example under it; the switch at the foot.
    @ViewBuilder private var roundUpsTraySheet: some View {
        // **THE SWITCH, THEN THE SUM, THEN ONE LINE (prd §1803, user: "no
        // pill buttons; amounts as the large rows Move uses for sums; on/off
        // before the amount; far less text").**
        DSTray(title: String(localized: "Round-ups"), height: 620, detents: [.height(620), .large]) {
            VStack(alignment: .leading, spacing: 0) {
                DSToggleRow(title: Text("Round up what you send"),
                            isOn: Binding(get: { roundUps.on }, set: { on in saveRoundUps { $0 = $0.simple; $0.on = on } }))
                    .walletRowPitch()
                if roundUps.on {
                    // $1 or $5 (prd §1741): the walk's pick, changed here after.
                    RoundUpStepPick(setting: Binding(get: { roundUps },
                                                     set: { picked in saveRoundUps { $0 = picked } }))
                        .padding(.top, DS.Space.s2)
                        .transition(.opacity)
                }
                // Off with money in it: where it is, and the way out.
                if !roundUps.on, DustSweep.isPositive(RoundUpsPot.shownPot) {
                    Text("\(BalancePrivacy.shared.value(RoundUpsPot.figure(RoundUpsPot.shownPot))) is still in Aave on Base. Withdraw it in Earn.")
                        .dsText(.body20).foregroundStyle(DS.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, DS.Space.s4)
                }
                // **WHERE THE CHANGE GOES, IN ORDER (user, 2026-11-22:
                // "nobody's gonna know that from all of this"; then "write
                // this as a paragraph").** Saved as USDC in public, in Aave on
                // Base; at the target, to private, in Aave on Ethereum; each
                // stage's rate read live (`MoneyPlate.roundUps`).
                Text(verbatim: MoneyPlate.roundUps(
                    step: roundUps.step == 5 ? 5 : 1, baseRate: roundUpsBaseRate,
                    privateRate: DemoMode.isActive ? 0.0379 : PrivateMoneyStore.shared.yieldRate(symbol: "USDC"),
                    privateFee: DemoMode.isActive ? "20" : PrivateMoneyStore.shared.yieldFeePercent(symbol: "USDC")))
                    .dsText(.body20).foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, DS.Space.s4)
                Spacer(minLength: 0)
            }
            .padding(.vertical, DS.Space.s4)
            .task {
                if roundUpsBaseRate == nil {
                    roundUpsBaseRate = await MoneyPlate.baseUSDCRate(demo: DemoMode.isActive || YourAccountDemo.isDemo(account))
                }
            }
        }
    }

    /// The setting only: Off, or On and what it rounds to (user: "here it
    /// should just be on or off and the amount you have it set to"). What
    /// Round-ups holds is Holdings' and Spending's (prd §1690).
    private var roundUpWord: String {
        guard roundUps.on else { return String(localized: "Off") }
        return String(localized: "On · $\(roundUps.step)")
    }

    /// **HOW ROUND-UPS WORKS, IN ONE SENTENCE (prd §1690, user: "we need to
    /// make it clear in the UI tho that this is how it works").** Said where
    /// it is turned on: here, the keys walk and Create.
    @MainActor static var roundUpsSentence: String {
        let at = RoundUpsPot.targetWords
        return String(localized: "Round up every buy, swap and dollar send. The change goes to Round-ups and earns interest. At \(at), it moves to Privacy Pools, where it keeps earning.")
    }

    /// A worked send, because "the next $1" read as a $1 round-up: what a
    /// $3.40 send sets aside. Security and the keys walk say it the same way.
    static func roundUpsExample(_ setting: RoundUps.Setting) -> String {
        setting.step == 5 ? String(localized: "Spend $3.40, save $1.60.")
                          : String(localized: "Spend $3.40, save 60¢.")
    }

    /// The walk's and the tray's one line under the headline (prd §1741,
    /// user: "we need to say 'once it reaches 10$ moves to your private
    /// balance'" and that it earns "at both steps"): the headline says
    /// interest, this says when it turns private and that it keeps earning.
    @MainActor static var roundUpsMoves: String {
        String(localized: "Once it reaches \(RoundUpsPot.targetWords), it moves to Privacy Pools and keeps earning.")
    }

    /// **$1 OR $5 (prd §1741, its shape §1741a).** The one choice round-ups
    /// has, as one two-part control: the walk draws it under the headline
    /// and the tray under its sentence. Each half says what it does, so no
    /// label stands beside it (user, of a label, two small chips and an
    /// example in three sizes: "this looks messy").
    struct RoundUpStepPick: View {
        @Binding var setting: RoundUps.Setting

        private var picked: Int { setting.step == 5 ? 5 : 1 }

        /// **THE SUMS ARE MOVE'S LARGE ROWS (prd §1803, user: "no pill
        /// buttons; amounts as the large rows Move uses for sums").** Each
        /// row says what a $3.40 send sets aside, so no example stands
        /// apart from the choice; the pick takes the pick's ink and a mark.
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                ForEach([1, 5], id: \.self) { step in
                    Button {
                        DSHaptic.selection()
                        withAnimation(DS.Motion.standard) { setting.step = step }
                    } label: {
                        HStack(spacing: DS.Space.s3) {
                            Text("To the next $\(step)")
                                .dsText(.heading24)
                                .foregroundStyle(picked == step ? DS.moveInk : DS.textPrimary)
                            Spacer(minLength: DS.Space.s2)
                            Text(verbatim: Self.saves(step))
                                .dsText(.body20)
                                .foregroundStyle(picked == step ? DS.textPrimary : DS.textSecondary)
                            Image(systemName: "checkmark")
                                .dsGlyph(.caption, weight: .semibold)
                                .foregroundStyle(DS.moveInk)
                                .opacity(picked == step ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(minHeight: MoveChoiceRowLabel.height)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(RowPress())
                    .accessibilityLabel(Text("Round up to the next $\(step)"))
                    .accessibilityAddTraits(picked == step ? [.isButton, .isSelected] : .isButton)
                }
            }
        }

        /// What a $3.40 send sets aside at this step.
        static func saves(_ step: Int) -> String {
            step == 5 ? String(localized: "$1.60 on $3.40") : String(localized: "60¢ on $3.40")
        }
    }

    /// ONE gutter for this card's limit sentence; sized to the widest glue,
    /// "up to". Move and the keys walk share `MoveSentence.gutter`, a
    /// narrower one, on their own screens.
    static let sentenceGutter: CGFloat = 76

    static func target(_ listed: YourAccountTokens.Listed, on net: YourAccountOp.Network) -> RoundUps.Target {
        RoundUps.Target(chainId: net.chainId, address: listed.token.contract ?? YourAccountSwap.native,
                        symbol: listed.token.symbol, decimals: listed.token.decimals, network: net.name)
    }

    /// A token's mark at a menu's size, circular, its own colours kept (a
    /// menu otherwise tints a picture to one ink); a monogram when the app
    /// holds no picture for it, as Holdings draws one.
    static func menuMark(_ symbol: String, image: UIImage?) -> UIImage {
        let side: CGFloat = 24
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        let drawn = UIGraphicsImageRenderer(size: rect.size).image { _ in
            UIBezierPath(ovalIn: rect).addClip()
            if let image {
                image.draw(in: rect)
            } else {
                UIColor.systemGray4.setFill()
                UIRectFill(rect)
                let words = String(symbol.prefix(2)).uppercased() as NSString
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.dsMark(side, weight: .semibold),
                    .foregroundColor: UIColor.secondaryLabel,
                ]
                let size = words.size(withAttributes: attributes)
                words.draw(at: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2), withAttributes: attributes)
            }
        }
        return drawn.withRenderingMode(.alwaysOriginal)
    }

    // MARK: - The lines

    private var live: [Standing] { standings.filter(\.deployed) }

    private func names(_ list: [Standing]) -> String {
        names(list.map(\.network))
    }

    private func names(_ list: [Op.Network]) -> String {
        NetworkList.words(list.map(\.name))
    }

    /// **A READ THAT FAILED IS NOT A FACT (prd §1549, user, on a Keys card
    /// reading "Signs from · Use on this iPhone" and "Activates on first
    /// move" for an account this phone made: "now it's acting like i haven't
    /// activated my account").** Every key row says what every network
    /// answered, so until each one has answered every read, the rows say
    /// "Reading…" or "Couldn't read" and offer nothing: a failed key read
    /// had offered to move the account's key here, a transaction resting on
    /// a timeout. nil once every network answered.
    private var unsettled: String? {
        if !unread.isEmpty { return reading ? String(localized: "Reading…") : String(localized: "Couldn't read") }
        if standings.isEmpty { return String(localized: "Reading…") }
        return nil
    }

    /// Who signs: this device, your other one, or both — the fact alone (the
    /// key index and "a new key with every send" read as technical, §1496).
    private var deviceValue: String {
        if let unsettled { return unsettled }
        let here = live.filter { $0.keyIndex != nil }
        let elsewhere = live.filter { $0.keyIndex == nil }
        if live.isEmpty || elsewhere.isEmpty { return ThisDevice.title }
        if here.isEmpty { return String(localized: "Your other device") }
        return String(localized: "\(ThisDevice.title) and another")
    }

    /// Networks another device signs on that the recovery key can move here.
    private var movable: [Standing] {
        live.filter { $0.keyIndex == nil && $0.recovery == .added }
    }
    private var canMoveHere: Bool { unsettled == nil && hasRecoveryKey && !movable.isEmpty }

    /// Where the recovery key is still missing: every network the account
    /// can be on, created where it is not there yet (prd §1427: both at once,
    /// so money on a network never used cannot be stuck behind one key).
    private var missing: [Standing] { standings.filter { $0.recovery != .added } }

    /// The missing networks this phone can put the key on: where it signs, or
    /// — where the account is not there yet — only on the phone that made it
    /// (prd §1442m). The rest are named, never offered and refused.
    private var fixable: [Standing] {
        missing.filter { $0.deployed ? $0.keyIndex != nil : YourAccountKey.holdsOrigin }
    }
    private var stuck: [Standing] {
        let ids = Set(fixable.map(\.id))
        return missing.filter { !ids.contains($0.id) }
    }

    /// Every network neither key can reach from here: not there yet, and
    /// this is not the device that made the account.
    private var elsewhere: [Standing] { standings.filter { !$0.deployed && !YourAccountKey.holdsOrigin } }

    /// Whether this phone can sign the change on a network (prd §1442m).
    private func canFix(_ s: Standing) -> Bool {
        s.deployed ? s.keyIndex != nil : YourAccountKey.holdsOrigin
    }

    /// The keys chosen at Create still to go on (prd §1457): the networks
    /// the account is not on yet, where its first send carries them.
    private var setup: YourAccountSetup.Choice? { YourAccountSetup.choice(for: account) }
    private var unopened: [Standing] { standings.filter { !$0.deployed && YourAccountKey.holdsOrigin } }
    private var withFirstSend: String { String(localized: "with your first send on \(names(unopened))") }

    /// **A NETWORK NOT OPENED YET IS NOT "NOT YET" (user: "need to figure
    /// out how we do this better").** With a recovery key on this phone the
    /// opening send carries it (`YourAccountChain.setupCalls`), as it carries
    /// the Signer, so those networks are said the Signer's way and never
    /// offered as a Finish that spends a fee there.
    private var recoveryRides: [Standing] { hasRecoveryKey ? unopened.filter { $0.recovery != .added } : [] }
    private var recoveryTargets: [Standing] {
        let rides = Set(recoveryRides.map(\.id))
        return fixable.filter { !rides.contains($0.id) }
    }

    /// Where the recovery key is: iCloud Keychain once it stands anywhere (or
    /// rides the first send there); "Not yet on …" in amber where this phone
    /// can still put it (Finish stands beside); nothing beside Set up.
    private var recoveryValue: (text: String?, tone: Color) {
        if let unsettled { return (unsettled, DS.textSecondary) }
        // The Aztec account's key rides iCloud Keychain too (prd §1700f
        // item 5): used here and not on this device, it is not recoverable here.
        if AztecAccountStore.shared.snapshot.used, !DemoMode.isActive, !AztecRoot.exists {
            return (String(localized: "Aztec key not on this iPhone"), DS.attentionInk)
        }
        let on = standings.filter { $0.recovery == .added }
        if !recoveryTargets.isEmpty, !on.isEmpty {
            return (String(localized: "Not yet on \(names(recoveryTargets))"), DS.attentionInk)
        }
        if on.isEmpty, recoveryTargets.isEmpty, !recoveryRides.isEmpty {
            return (String(localized: "iCloud Keychain"), DS.textSecondary)
        }
        if on.isEmpty { return (recoveryVerb == nil ? String(localized: "Not set up") : nil, DS.attentionInk) }
        return (String(localized: "iCloud Keychain"), DS.textSecondary)
    }

    private var recoveryVerb: String? {
        guard unsettled == nil, !recoveryTargets.isEmpty else { return nil }
        return standings.contains { $0.recovery == .added } ? String(localized: "Finish") : String(localized: "Add")
    }

    // MARK: - Reading

    /// **READ UNTIL EVERY NETWORK ANSWERS (prd §1548, §1549; user: "whenever
    /// I open the app in account, it always shows reading, but if I tap
    /// holdings and then go back, it's there").** At launch Tor is still
    /// connecting, so the first read times out and nothing asked again until
    /// a remount. The unread networks are asked again — 2s, then doubling to
    /// every 30s — for as long as the page is on screen; leaving it cancels
    /// the loop. Tor reporting ready asks at once (the `onChange` above); this
    /// covers a Tor that reads ready over circuits too slow to answer.
    private func readUntilAnswered() async {
        await read()
        var pause: Duration = .seconds(2)
        while !Task.isCancelled, !unread.isEmpty {
            NSLog("moveSecurity| unread %@, again in %@", unread.map(\.name).joined(separator: ","), "\(pause)")
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled, !unread.isEmpty else { return }
            if !reading { await read(unread) }
            pause = min(pause * 2, .seconds(30))
        }
    }

    /// Reads `nets` and returns the ones that did not answer (§1549).
    @discardableResult
    private func read(_ nets: [Op.Network] = Op.networks) async -> [Op.Network] {
        // The demo's account (§1475): every network on, its key here, the
        // recovery key and a Signer required — read off no node,
        // and nothing of it noted for this phone's own account.
        if YourAccountDemo.isDemo(account) {
            hasRecoveryKey = true
            standings = Op.networks.filter { !$0.isTest }.map { net in
                Standing(network: net, deployed: true, keyIndex: 3, recovery: .added,
                         outside: [YourAccountDemo.signer], exported: [], threshold: 2)
            }
            #if DEBUG
            raiseTrayIfAsked()
            #endif
            return []
        }
        let recovery = YourAccountRecovery.publicKey(for: account)
        hasRecoveryKey = recovery != nil
        reading = true
        defer { reading = false }
        let signer = try? await recovery.asyncMap { try await Chain.recoverySigner(x: $0.x, y: $0.y) }
        // A recovery key whose signer could not be read leaves its standing
        // unknown on every network it could be on (§1549).
        let signerUnread = recovery != nil && signer == nil
        var found: [Standing] = []
        var failed: Set<Int> = []
        // Each network answers a Standing, or nil when ANY of its reads
        // failed (§1549): a failed key read is not another device signing,
        // a failed owners read is not a missing recovery key or co-signer.
        await withTaskGroup(of: (Int, Standing?).self) { group in
            for net in nets {
                group.addTask {
                    guard let deployed = try? await Chain.isDeployed(net, account) else { return (net.chainId, nil) }
                    guard deployed else {
                        return (net.chainId, Standing(network: net, deployed: false, keyIndex: nil, recovery: .notThere,
                                                      outside: [], exported: [], threshold: nil))
                    }
                    guard !signerUnread else { return (net.chainId, nil) }
                    // **ASKED AT ONCE, EACH ONCE.** Every read here went one
                    // after another over Tor (~1–2s each), and the recovery
                    // state asked the code, the owners and the threshold
                    // again: eleven round trips a network before the page
                    // said anything. The owners answer the recovery key too.
                    async let configured = Chain.configuredX(net, account)
                    async let ownersRead = Chain.owners(net, account)
                    async let spending = Self.spending(net, account)
                    let x: [UInt8]?
                    do { x = try await configured } catch { return (net.chainId, nil) }
                    let all: [String]
                    do { all = try await ownersRead } catch { return (net.chainId, nil) }
                    // This phone's only if it can still sign with it.
                    var index: Int?
                    if let x, let i = YourAccountKey.index(matchingX: x), YourAccountKey.holds(i) {
                        index = i
                    }
                    var state: Chain.RecoveryState = .missing
                    if let signer {
                        state = all.contains { $0.caseInsensitiveCompare(signer) == .orderedSame } ? .added : .missing
                    }
                    var exported: [String] = []
                    var asked: [String] = []
                    for owner in all where owner.caseInsensitiveCompare(YourAccount.sharedSigner) != .orderedSame {
                        if YourAccountExport.isExported(owner, for: account) { exported.append(owner) }
                        else { asked.append(owner) }
                    }
                    let isContract = await IngestSupport.boundedGather(asked, maxConcurrent: 6) {
                        try? await Chain.isContract(net, $0)
                    }
                    guard !isContract.contains(where: { $0 == nil }) else { return (net.chainId, nil) }
                    let outside = zip(asked, isContract).filter { $0.1 == false }.map { $0.0 }
                    let threshold = await spending
                    guard threshold != nil else { return (net.chainId, nil) }
                    return (net.chainId, Standing(network: net, deployed: deployed, keyIndex: index, recovery: state,
                                                  outside: outside, exported: exported, threshold: threshold))
                }
            }
            for await (id, s) in group {
                if let s { found.append(s) } else { failed.insert(id) }
            }
        }
        // A network not asked this time keeps what it last said, read or
        // unread; one asked that failed drops its standing (§1549).
        let asked = Set(nets.map(\.chainId))
        let wasUnread = Set(unread.map(\.chainId))
        found += standings.filter { !asked.contains($0.network.chainId) }
        let order = Op.networks.map(\.chainId)
        standings = found.sorted { (order.firstIndex(of: $0.network.chainId) ?? 0) < (order.firstIndex(of: $1.network.chainId) ?? 0) }
        unread = Op.networks.filter { failed.contains($0.chainId) || (!asked.contains($0.chainId) && wasUnread.contains($0.chainId)) }
        // Nothing is noted for the Wallet from a read with a gap in it: the
        // nudges and the Signers figure wait for every network (§1549).
        if unread.isEmpty {
            // The Wallet's Needs you asks for an outside key until every network
            // the account is on has one (prd §1432); an exported key is one
            // (prd §1493: the same way out, held in another wallet).
            let live = standings.filter(\.deployed)
            YourAccountKey.noteOutsideKey(held: !live.isEmpty && live.allSatisfy { !$0.outside.isEmpty || !$0.exported.isEmpty })
            // The box's Signers figure (prd §1462): distinct keys across the networks.
            YourAccountFacts.noteSigners(Set(live.flatMap(\.outside).map { $0.lowercased() }).count)
            // And the keys themselves, for Permissions' Co-signer rows (prd §1861).
            YourAccountFacts.noteCoSigners(live.flatMap(\.outside))
            // And for the recovery key where money sits (prd §1442m), so Finish
            // clears the nudge as soon as it lands.
            await YourAccountProtection.check(force: true)
        }
        #if DEBUG
        NSLog("coSigner| %@", standings.map { "\($0.network.name):\($0.threshold.map(String.init) ?? "-")" }.joined(separator: ","))
        raiseTrayIfAsked()
        #endif
        return nets.filter { failed.contains($0.chainId) }
    }

    #if DEBUG
    /// `-coSignerTray on|off`: the switch's tray raised, because a
    /// simulator does not flip a switch — over the demo's account too.
    private func raiseTrayIfAsked() {
        if let tray = UserDefaults.standard.string(forKey: "coSignerTray"), coSignerTray == nil, coSignerSwitchable {
            coSignerTray = tray == "on"
        }
    }
    #endif

    /// How many keys a send needs on `net`; nil when it could not be read.
    private static func spending(_ net: Op.Network, _ account: String) async -> Int? {
        try? await Chain.threshold(net, account)
    }

    /// Networks this phone signs on: the account there, and its key here.
    private var signingNetworks: [Standing] { live.filter { $0.keyIndex != nil } }

    /// The networks the co-signer can be required on: the account there,
    /// this phone signing for it, and a co-signer standing.
    private var coSignerNetworks: [Standing] { signingNetworks.filter { !$0.outside.isEmpty } }

    /// Every network read, a co-signer on each: the switch stands.
    private var coSignerSwitchable: Bool {
        unsettled == nil && outsideOwner != nil && outsideTargets.isEmpty && !coSignerNetworks.isEmpty
    }

    /// Required where both keys sign everything: two keys.
    private func required(_ s: Standing) -> Bool { s.threshold == 2 }

    private var coSignerRequired: Bool { coSignerNetworks.allSatisfy(required) }
    private var notRequired: [Standing] { coSignerNetworks.filter { !required($0) } }

    enum CoSignerStep: Equatable { case next, waiting(String), done, failed(String) }

    /// **ONE ROW: WHO, AND WHETHER IT IS REQUIRED (user, 2026-10-27: "we
    /// should just turn cosigner on or off"; the spend limit's allowance is
    /// retired).** The address, then the switch; on, one line says what it
    /// means; partly on, the networks it is not on, in amber. Flipping it
    /// opens the tray that walks the networks.
    @ViewBuilder private var coSignerSwitchRow: some View {
        let who = YourAccount.short(outsideOwner ?? "")
        let partly = !coSignerRequired && notRequired.count < coSignerNetworks.count
        // The line: its address, Off | On at the end (prd §1937).
        AccountLine(label: String(localized: "Co-signer"),
                    value: partly ? String(localized: "Not on \(names(notRequired))") : who,
                    ink: partly ? DS.attentionInk : DS.textSecondary) {
            AccountOnOff(on: coSignerRequired, disabled: coSignerWalking || working != nil) { on in
                coSignerSteps = [:]
                coSignerTray = on
            }
            .accessibilityLabel(Text("Co-signer required"))
        }
    }

    /// The networks the switch changes: on, those not yet required; off,
    /// those that require it.
    private func coSignerTargets(on: Bool) -> [Standing] {
        on ? notRequired : coSignerNetworks.filter { $0.threshold == 2 }
    }

    /// **OFF NEVER NEEDS THE CO-SIGNER (prd §1647, user: "user should be
    /// able to just turn off cosigner and do it").** Where this phone's key
    /// signs and the recovery key is an owner, the two keys this iPhone holds
    /// pass threshold 2 alone.
    static func offAlone(threshold: Int?, keyIndex: Int?, recovery: Chain.RecoveryState, hasRecoveryKey: Bool) -> Bool {
        threshold == 2 && keyIndex != nil && recovery == .added && hasRecoveryKey
    }

    private func offAlone(_ s: Standing) -> Bool {
        Self.offAlone(threshold: s.threshold, keyIndex: s.keyIndex, recovery: s.recovery, hasRecoveryKey: hasRecoveryKey)
    }

    /// The networks that ask the co-signer: off, only where this iPhone
    /// cannot turn it off alone; on, only where a session left from the spend
    /// limit stands under both keys.
    private func coSignerAsked(on: Bool) -> [Standing] {
        coSignerTargets(on: on).filter { $0.threshold == 2 && (on || !offAlone($0)) }
    }

    private func coSignerApprovals(on: Bool) -> Int { coSignerAsked(on: on).count }

    /// The switch's tray (user: "it isn't clear to user that they need to
    /// wait for each network"): what it does, each network and its step, how
    /// many approvals, then the verb.
    @ViewBuilder private var coSignerTraySheet: some View {
        let on = coSignerTray ?? true
        let who = YourAccount.short(outsideOwner ?? "")
        let targets = coSignerTargets(on: on)
        let approvals = coSignerApprovals(on: on)
        let finished = !coSignerSteps.isEmpty && !coSignerWalking
        DSTray(title: on ? String(localized: "Require co-signer") : String(localized: "Stop requiring co-signer"), height: 520) {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                Text(on ? String(localized: "Every send and swap will need approval in \(who), on each network.")
                        : String(localized: "Face ID alone will send and swap again, on each network."))
                    .dsText(.body20).foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(targets) { s in
                        HStack {
                            Text(verbatim: s.network.name).dsText(.body20).foregroundStyle(DS.textPrimary)
                            Spacer(minLength: DS.Space.s2)
                            let (word, ink) = coSignerStepWord(s, on: on)
                            Text(verbatim: word).dsText(.body20).foregroundStyle(ink).lineLimit(1)
                        }
                        .frame(minHeight: DSFeed.headHeight)
                    }
                }
                if approvals > 0, !finished {
                    Text(approvals == 1 ? String(localized: "You'll approve once in \(who).")
                                        : String(localized: "You'll approve \(approvals) times in \(who), once for each network."))
                        .dsText(.subhead15).foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    Button {
                        if finished { coSignerTray = nil; coSignerSteps = [:] } else { walkCoSigner(on: on) }
                    } label: {
                        Text(finished ? String(localized: "Done") : on ? String(localized: "Turn on") : String(localized: "Turn off"))
                            .dsText(.heading28)
                            .foregroundStyle(coSignerWalking ? DS.textTertiary : DS.moveInk)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(RowPress())
                    .disabled(coSignerWalking)
                }
            }
            .padding(.vertical, DS.Space.s4)
        }
    }

    /// A network's word in the tray: where it stands before the walk, then its step.
    private func coSignerStepWord(_ s: Standing, on: Bool) -> (String, Color) {
        switch coSignerSteps[s.id] {
        case .next: return (String(localized: "Next"), DS.textTertiary)
        case .waiting(let word): return (word, DS.moveInk)
        case .done: return (on ? String(localized: "Required") : String(localized: "Face ID alone"), DS.confirmInk)
        case .failed(let why): return (why, DS.attentionInk)
        case nil:
            if s.threshold != 2 { return (String(localized: "Face ID alone"), DS.textSecondary) }
            return (String(localized: "Required"), DS.textSecondary)
        }
    }

    /// One network at a time, each its own transaction, each step said in
    /// the tray. On: this phone alone where one key signs, both where an
    /// allowance is removed; off: both, every network.
    private func walkCoSigner(on: Bool) {
        if demoSays() { return }
        guard !coSignerWalking else { return }
        let targets = coSignerTargets(on: on)
        guard !targets.isEmpty else { coSignerTray = nil; return }
        coSignerWalking = true
        coSignerSteps = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, CoSignerStep.next) })
        let cosigned = coSignerAsked(on: on)
        // One Face ID for the recovery key across the walk (prd §1647).
        let context = LAContext()
        let batch = Self.sharedSigner(cosigned).map {
            SignerRequestSheet.Batch(owner: $0, chainIds: cosigned.map(\.network.chainId))
        }
        Task {
            defer { Task { await batch?.finish() } }
            for s in targets {
                let net = s.network
                let alone = !on && offAlone(s)
                let co = s.threshold == 2 && !alone ? coSigner(s, batch) : nil
                coSignerSteps[s.id] = .waiting(co.map { String(localized: "Approve in \(YourAccount.short($0.owner))") }
                                               ?? String(localized: "Confirm with Face ID"))
                do {
                    let sent: Chain.Sent?
                    if on {
                        sent = try await Chain.requireCoSigner(on: net, coSigner: co,
                                                               reason: String(localized: "Require your co-signer on \(net.name)")) { _ in }
                    } else if alone {
                        sent = try await Chain.turnOffAlone(on: net,
                                                            reason: String(localized: "Stop requiring your co-signer on \(net.name)"),
                                                            context: context) { _ in }
                    } else if let co {
                        sent = try await Chain.turnOffLimit(on: net, coSigner: co,
                                                            reason: String(localized: "Stop requiring your co-signer on \(net.name)")) { _ in }
                    } else {
                        coSignerSteps[s.id] = .failed(String(localized: "No co-signer here"))
                        continue
                    }
                    if let sent, case .pending = sent.outcome {
                        coSignerSteps[s.id] = .failed(String(localized: "Sent, not yet seen"))
                    } else {
                        coSignerSteps[s.id] = .done
                    }
                } catch let failure as Chain.Failure {
                    coSignerSteps[s.id] = .failed(MoveRecovery.worded(failure.message, on: net))
                } catch {
                    coSignerSteps[s.id] = .failed(String(localized: "Not sent"))
                }
            }
            coSignerWalking = false
            await read()
        }
    }

    private static func sharedSigner(_ list: [Standing]) -> String? {
        list.first?.outside.first { owner in
            list.allSatisfy { $0.outside.contains { $0.caseInsensitiveCompare(owner) == .orderedSame } }
        }
    }

    /// The batch's Signer where it stands on this network; else the
    /// network's own, asked alone.
    private func coSigner(_ s: Standing, _ batch: SignerRequestSheet.Batch?) -> Chain.CoSigner? {
        if let batch, s.outside.contains(where: { $0.caseInsensitiveCompare(batch.owner) == .orderedSame }) {
            return batch.coSigner(chainId: s.network.chainId)
        }
        return s.outside.first.map { SignerRequestSheet.coSigner(owner: $0, chainId: s.network.chainId) }
    }

    // MARK: - The outside key (prd §1432)

    /// The Signer chosen at Create rides the opening send on a network not
    /// opened yet (`setupCalls`); only a network already open needs Finish.
    private var signerRides: [Standing] { setup?.signer == nil ? [] : unopened.filter { $0.outside.isEmpty } }
    private var outsideTargets: [Standing] {
        let rides = Set(signerRides.map(\.id))
        return standings.filter { $0.outside.isEmpty && canFix($0) && !rides.contains($0.id) }
    }
    /// The key Finish puts on: one already on a network, else the one chosen.
    private var outsideOwner: String? { live.flatMap(\.outside).first ?? setup?.signer }

    /// The co-signer: its short address (or how many), "Not yet on …" in
    /// amber where it still has to go (Finish stands beside), nothing beside
    /// Add. A key chosen at Create and on no network yet says when it lands,
    /// never its address alone, which read as a key already standing (prd
    /// §1499; user: "it connects, but it doesn't sign"), and never "Waiting",
    /// which reads as waiting on the wallet to sign.
    private var outsideValue: (text: String?, tone: Color) {
        if let unsettled { return (unsettled, DS.textSecondary) }
        let keys = Set(live.flatMap(\.outside).map { $0.lowercased() })
        let who: String
        if let one = keys.first {
            who = keys.count == 1 ? YourAccount.short(one) : String(localized: "\(keys.count) keys")
        } else if let chosen = setup?.signer {
            if outsideTargets.isEmpty, !signerRides.isEmpty {
                return (String(localized: "Activates on first move"), DS.textSecondary)  // prd §1501: the flow's one word
            }
            who = YourAccount.short(chosen)
        } else {
            return (nil, DS.textSecondary)
        }
        if !outsideTargets.isEmpty { return (String(localized: "Not yet on \(names(outsideTargets))"), DS.attentionInk) }
        return (who, DS.textSecondary)
    }

    /// The networks the account is on, said once (§1496); the ones that did
    /// not answer, by name, in their place (§1549).
    private var networksValue: String {
        if !unread.isEmpty {
            return reading ? String(localized: "Reading…") : String(localized: "Couldn't read \(names(unread))")
        }
        if standings.isEmpty { return String(localized: "Reading…") }
        // **EVERY NETWORK THE ACCOUNT IS GOOD ON, A–Z (user, 2026-11-13:
        // "Networks needs to say Aztec, Base, Ethereum, Robinhood").** The
        // row listed only where a first transaction had landed, so a new
        // account read "Aztec" alone under an address good on three more.
        // **ON MONEY'S PUBLIC, THE PUBLIC NETWORKS (prd §1937):** Aztec is
        // Private's own line now, so this one names where the public address
        // is good.
        let all = Op.networks.filter { !$0.isTest }.map(\.name)
        return all.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.joined(separator: ", ")
    }

    private var networksShort: String? {
        if !unread.isEmpty { return unread.count > 1 && !reading ? String(localized: "Couldn't read \(unread.count) networks") : nil }
        // The names are the fact: they shrink to fit, never fold to a count.
        return nil
    }

    private var outsideVerb: String? {
        guard unsettled == nil else { return nil }
        if outsideOwner == nil { return String(localized: "Add") }
        return outsideTargets.isEmpty ? nil : String(localized: "Finish")
    }

    /// The address to add, the one warning that matters, and the verb.
    private var outsideField: some View {
        VStack(alignment: .leading, spacing: DS.Space.s2) {
            TextField("0x… of a wallet you hold", text: $outsideText, axis: .vertical)
                .lineLimit(1...2)
                .focused($outsideFocused)
                .submitLabel(.done)
                // A wrapping field takes Return as a line break: here it is
                // Done, and no address holds one.
                .onChange(of: outsideText) { _, text in
                    guard text.contains("\n") else { return }
                    outsideText = text.replacingOccurrences(of: "\n", with: "")
                    outsideFocused = false
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .dsText(.body20)
                .foregroundStyle(DS.textPrimary)
                .disabled(working != nil)
            if outsideCandidate == nil, outsideText.trimmingCharacters(in: .whitespacesAndNewlines).count >= 40 {
                Text("Check the address")
                    .dsText(.subhead15)
                    .foregroundStyle(DS.attentionInk)
            }
            DSFootnote("Alone, this key moves everything. Never an exchange address.")
            HStack {
                Button { addOutside() } label: {
                    Text("Add as a key")
                        .dsText(.heading20)
                        .foregroundStyle(outsideCandidate == nil || working != nil ? DS.textTertiary : DS.moveInk)
                        .frame(minHeight: 44)
                }
                .buttonStyle(RowPress())
                .disabled(outsideCandidate == nil || working != nil)
                Spacer()
                Button { withAnimation(DS.Motion.standard) { addingOutside = false; outsideText = "" } } label: {
                    Text("Cancel").dsText(.body20).foregroundStyle(DS.textSecondary).frame(minHeight: 44)
                }
                .buttonStyle(RowPress())
                .disabled(working != nil)
            }
        }
        .padding(.bottom, DS.Space.s3)
    }

    /// A whole, correctly checksummed address that is not the account, nor
    /// one imitating an address in the book.
    private var outsideCandidate: String? {
        let text = outsideText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ENS.isHexAddress(text), AddressSafety.checksum(text) != .failed else { return nil }
        let address = EIP55.checksum(text)
        guard address.caseInsensitiveCompare(account) != .orderedSame else { return nil }
        let book = AddressBook.shared
        if book.name(for: address) == nil, !book.lookalikes(of: address).isEmpty { return nil }
        return address
    }

    /// The outside key on every network it is missing from — the account
    /// created where it is not there yet (§1427's rule: nothing stuck).
    private func addOutside() {
        if demoSays() { return }
        guard working == nil, let owner = addingOutside ? outsideCandidate : outsideOwner else { return }
        let targets = outsideTargets.map(\.network)
        // A typed address is a key only once its wallet signs for it (prd
        // §1516); the one chosen at Create signed then.
        let typed = addingOutside
        working = (String(localized: "Co-signer"), typed ? String(localized: "Waiting for your wallet…") : String(localized: "Adding…"))
        Task {
            if typed {
                do {
                    try await SignerRequestSheet.prove(signer: owner, on: YourAccountOp.networks.filter { !$0.isTest }.map(\.chainId),
                                                       account: account)
                } catch {
                    working = nil
                    chrome.flash(SignerRequestSheet.proofWords(error)
                                 ?? String(localized: "No wallet connected, so nothing was added"), tone: .failure, seconds: 6)
                    return
                }
                working = (String(localized: "Co-signer"), String(localized: "Adding…"))
            }
            var done: [String] = []
            var failed: [String] = []
            for net in targets {
                do {
                    let sent = try await Chain.addOutsideKey(
                        owner, on: net, reason: String(localized: "Add \(YourAccount.short(owner)) as a key on \(net.name)")) { _ in }
                    if case .pending = sent.outcome { failed.append(String(localized: "\(net.name): sent, not yet seen")) }
                    else { done.append(net.name) }
                } catch let failure as Chain.Failure {
                    failed.append(MoveRecovery.worded(failure.message, on: net))
                } catch {
                    failed.append(String(localized: "\(net.name): not sent"))
                }
            }
            working = nil
            addingOutside = false
            outsideText = ""
            await read()
            if failed.isEmpty {
                chrome.flash(String(localized: "Co-signer on \(NetworkList.words(done))"), tone: .success)
            } else {
                chrome.flash(failed.joined(separator: " · "), tone: done.isEmpty ? .failure : .neutral, seconds: 6)
            }
        }
    }

    // MARK: - The private key (prd §1493)

    /// Where Export puts the key: every network the account can be on but
    /// Robinhood, created where it is not there yet (§1427's rule).
    private var exportTargets: [Standing] {
        standings.filter { YourAccountExport.eligible($0.network) && canFix($0) }
    }
    /// The exported key on chain, one at a time: Remove comes before another.
    private var exportedKey: String? { live.flatMap(\.exported).first }

    /// The Safe's line on Export keys: a key already out is its address and
    /// Remove (one at a time, §1493); none to make says "None"; else it opens
    /// the page that makes one.
    private var exportSafeLine: (value: String?, end: AccountLineEnd, action: (() -> Void)?) {
        if let unsettled { return (unsettled, .states, nil) }
        if let key = exportedKey {
            let removing = working?.row == Self.exportTitle
            return (YourAccount.short(key), .acts(removing ? working!.label : String(localized: "Remove"), busy: working != nil),
                    { removeExported() })
        }
        if exportTargets.isEmpty { return (String(localized: "None"), .states, nil) }
        return (String(localized: "Private key"), .opens, { export(.safe) })
    }

    private func openExport() {
        exportHasRoot = PrivateRootKey.currentID != nil
        exportOpen = true
    }

    private func export(_ which: MoveExportKey.Which) {
        if demoSays() { return }
        guard working == nil, which != .safe || !exportTargets.isEmpty else { return }
        MoveExportKey.present(account: account, networks: exportTargets.map(\.network), which: which) {
            Task { await read() }
        }
    }

    /// Off every network it is on, one Face ID each.
    private func removeExported() {
        if demoSays() { return }
        guard working == nil, let key = exportedKey else { return }
        let on = live.filter { s in s.exported.contains { $0.caseInsensitiveCompare(key) == .orderedSame } }.map(\.network)
        working = (Self.exportTitle, String(localized: "Removing…"))
        Task {
            let failed = await MoveExportKey.remove(key, account: account, from: on)
            working = nil
            await read()
            if failed.isEmpty {
                chrome.flash(String(localized: "Private key removed"), tone: .success)
            } else {
                chrome.flash(failed.joined(separator: " · "), tone: .failure, seconds: 6)
            }
        }
    }

    // MARK: - Acting

    /// Put the recovery key on every network it is missing from, one signed
    /// operation each; a network that cannot pay its fee is named, not fatal.
    private func setUp() {
        if demoSays() { return }
        guard working == nil else { return }
        let targets = recoveryTargets.map(\.network)
        working = (Self.backupTitle, String(localized: "Setting up…"))
        Task {
            var done: [String] = []
            var failed: [String] = []
            for net in targets {
                do {
                    let sent = try await Chain.addRecovery(
                        on: net, reason: String(localized: "Add your recovery key on \(net.name)")) { _ in }
                    if case .pending = sent.outcome { failed.append(String(localized: "\(net.name): sent, not yet seen")) }
                    else { done.append(net.name) }
                } catch let failure as Chain.Failure {
                    failed.append(MoveRecovery.worded(failure.message, on: net))
                } catch {
                    failed.append(String(localized: "\(net.name): not sent"))
                }
            }
            working = nil
            await read()
            if failed.isEmpty {
                chrome.flash(String(localized: "Recovery key on \(NetworkList.words(done))"), tone: .success)
            } else {
                chrome.flash(failed.joined(separator: " · "), tone: done.isEmpty ? .failure : .neutral, seconds: 6)
            }
        }
    }

    /// The recovery key moves the account to this phone on every network
    /// another device signs on.
    private func moveHere() {
        if demoSays() { return }
        guard working == nil else { return }
        let targets = movable.map(\.network)
        working = (String(localized: "Signs from"), String(localized: "Setting up…"))
        Task {
            // A key made now: never one that might be dead or in use.
            guard let index = try? YourAccountKey.freshKey() else {
                working = nil
                chrome.flash(String(localized: "Couldn't make a key on this device"), tone: .failure)
                return
            }
            let failed = await MoveRecovery.move(targets, to: index)
            working = nil
            await read()
            if failed.isEmpty {
                chrome.flash(ThisDevice.ready, tone: .success)
            } else {
                chrome.flash(failed.joined(separator: " · "), tone: .failure, seconds: 6)
            }
        }
    }
}

/// Moving the account here, network by network — shared by the Security
/// row's Move here and the first page of a phone the account is recovered to.
enum MoveRecovery {
    /// The failures, worded per network; empty when every one moved.
    static func move(_ networks: [YourAccountOp.Network], to index: Int) async -> [String] {
        // The same-phone wait, said once rather than per network.
        if index > 0, case let opens = YourAccountRecovery.sameDeviceOpens(), opens > .now {
            return [String(localized: "Face ID changed on this iPhone, so moving your account here opens \(opens.formatted(date: .abbreviated, time: .shortened)). Nothing was moved.")]
        }
        var failed: [String] = []
        for net in networks {
            do {
                let sent = try await YourAccountChain.recover(
                    on: net, to: index, reason: ThisDevice.reason(net.name)) { _ in }
                if case .pending = sent.outcome { failed.append(String(localized: "\(net.name): sent, not yet seen")) }
            } catch let failure as YourAccountChain.Failure {
                failed.append(worded(failure.message, on: net))
            } catch {
                failed.append(String(localized: "\(net.name): not moved"))
            }
        }
        return failed
    }

    /// A failure on one network, named once: most messages already say
    /// which network ("Needs … ETH on Base"), the rest get it in front.
    static func worded(_ message: String, on net: YourAccountOp.Network) -> String {
        message.contains(net.name) ? message : "\(net.name): \(message)"
    }
}

private extension Optional {
    func asyncMap<T>(_ transform: (Wrapped) async throws -> T) async rethrows -> T? {
        guard let self else { return nil }
        return try await transform(self)
    }
}

/// **THE OUTSIDE-KEY NUDGE (prd §1432, §1422 item 7): one row under Needs
/// you** — the Wallet's Home, and a dot on its tab (prd §1489) — while your
/// account answers only to keys inside Casberi. A passkey signs only where
/// it was made, so the way out is a key the person holds elsewhere; the row
/// stands until every network the account is on has one, and opens the
/// Wallet's Security, where Outside key adds it (§1436). Same anatomy as the rows around it
/// (§1413 item 7): the account's face, a name, one line.
struct OutsideKeyNudge: View {
    @Environment(ShellChrome.self) private var chrome

    /// Drawn at all: the account needs the key.
    static var shown: Bool { YourAccountKey.needsOutsideKey && !YourAccountDemo.isOn }

    var body: some View {
        Button {
            DSHaptic.selection()
            chrome.openYourAccount(at: FeedScreen.SecurityAnchor.account.id)
        } label: {
            DSFeedRow(name: String(localized: "Add a co-signer"),
                      line: Text("If you lose Casberi, a key in a wallet you hold signs instead")) {
                if let address = YourAccountKey.address {
                    WalletFace(address: address, size: DS.Face.seat, circular: true)
                }
            } trailing: {
                EmptyView()
            } below: {
                EmptyView()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Opens the Wallet's security tile"))
    }

    /// As a row of a `List`, in the feed's insets.
    var listRow: some View {
        self
            .walletListRow()
    }
}

/// **THE RECOVERY-KEY NUDGE (prd §1442m): one row under Needs you** while a
/// network holds your money without the recovery key, and this phone can put
/// it there (`YourAccountProtection`). It leads Needs you: until the key is
/// there, losing this phone loses that money. Opens the Wallet's Security,
/// where the recovery row's Finish opens the network and adds the key.
struct RecoveryKeyNudge: View {
    @Environment(ShellChrome.self) private var chrome

    static var shown: Bool { YourAccountProtection.shown }

    var body: some View {
        let names = NetworkList.words(YourAccountProtection.unprotected.map(\.name))
        Button {
            DSHaptic.selection()
            chrome.openYourAccount(at: FeedScreen.SecurityAnchor.account.id)
        } label: {
            // One line each (§902): the verb is the title, as the outside
            // key's row; where the money is rides the line.
            DSFeedRow(name: String(localized: "Add your recovery key"),
                      line: Text("On \(names), only this \(ThisDevice.name) can move it")) {
                if let address = YourAccountKey.address {
                    WalletFace(address: address, size: DS.Face.seat, circular: true)
                }
            } trailing: {
                EmptyView()
            } below: {
                EmptyView()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityHint(Text("Opens the Wallet's security tile"))
    }

    /// As a row of a `List`, in the feed's insets.
    var listRow: some View {
        self
            .walletListRow()
    }
}

/// **THIS DEVICE, BY ITS NAME (prd §1434, user: "say your other 'device' …
/// what if it is ipad")**: the account's words name the device they run on
/// — iPhone, iPad, Mac — and the one that signed before is "your other
/// device", whatever it was.
enum ThisDevice {
    static var name: String {
        #if targetEnvironment(macCatalyst)
        return "Mac"
        #else
        return UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        #endif
    }
    static var title: String { String(localized: "This \(name)") }
    static var use: String { String(localized: "Use on this \(name)") }
    static var ready: String { String(localized: "Your account works on this \(name)") }
    static func reason(_ network: String) -> String {
        String(localized: "Use your account on this \(name) · \(network)")
    }
}
