import SwiftUI

/// What Settings' Security bubble knows about your backup: what the Security
/// page last found, never a guess. Observed, so the bubble says it on return.
@MainActor @Observable
final class SettingsBackup {
    static let shared = SettingsBackup()
    private static let key = "settings.backedUp.v1"
    /// Per account, so the demo's verdict never stands for yours.
    private var found: [String: Bool] = UserDefaults.standard.dictionary(forKey: key) as? [String: Bool] ?? [:]

    func remember(_ backedUp: Bool, account: String) {
        guard found[account.lowercased()] != backedUp else { return }
        found[account.lowercased()] = backedUp
        UserDefaults.standard.set(found, forKey: Self.key)
    }

    func last(_ account: String?) -> Bool? { account.flatMap { found[$0.lowercased()] } }

    private static let coSignerKey = "settings.coSigner.v1"
    private var signed: [String: Bool] = UserDefaults.standard.dictionary(forKey: coSignerKey) as? [String: Bool] ?? [:]

    /// Whether the Security page last found a co-signer on this account.
    func rememberCoSigner(_ has: Bool, account: String) {
        guard signed[account.lowercased()] != has else { return }
        signed[account.lowercased()] = has
        UserDefaults.standard.set(signed, forKey: Self.coSignerKey)
    }

    func coSigner(_ account: String?) -> Bool? { account.flatMap { signed[$0.lowercased()] } }
}

/// One Settings bubble: the told shape every Settings page stands its rows on.
struct SettingsBubbleShell: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, HomeWidgetShape.side).padding(.vertical, DS.Space.s3)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(HomeSlipPaper.fill, in: DSBubble.told(HomeWidgetShape.corner))
            .contentShape(Rectangle())
    }
}

/// A setting's row: a bubble of its own, or a line of its group's list.
struct SettingsRowShell: ViewModifier {
    let alone: Bool
    func body(content: Content) -> some View {
        if alone {
            content.settingsBubble()
        } else {
            content
                .padding(.horizontal, HomeWidgetShape.side)
                .frame(maxWidth: .infinity, minHeight: HomeHoldingPitch.line, alignment: .leading)
                .contentShape(Rectangle())
        }
    }
}

/// A bubble springs, a row dims: each answers the hand as its kind does.
struct SettingsRowPress: ButtonStyle {
    let alone: Bool
    func makeBody(configuration: Configuration) -> some View {
        if alone { PressSpring().makeBody(configuration: configuration) }
        else { RowPress().makeBody(configuration: configuration) }
    }
}

extension View {
    func settingsBubble() -> some View { modifier(SettingsBubbleShell()) }

    /// **EVERY SETTINGS PAGE IS LISTS ON PLATES (owner, 2026-12-22: "Tidy
    /// them").** The front page is the thread; what it opens is where you
    /// look something up: rows at the card's pitch, names in one weight,
    /// each group on one plate.
    func settingsPlate() -> some View {
        padding(.vertical, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeSlipPaper.fill,
                        in: RoundedRectangle(cornerRadius: HomeWidgetShape.corner, style: .continuous))
    }

    /// One line of a Settings plate.
    func settingsLine() -> some View { modifier(SettingsRowShell(alone: false)) }

    /// A list row holding a Settings page's bubbles.
    func settingsBubblesRow() -> some View {
        listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin, bottom: DS.Space.s6,
                            trailing: HomeSlipPaper.margin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// **SETTINGS IS A HEADED THREAD (owner, 2026-12-22, canvas "Casberi
/// Settings", artboard 4: "this is good ready to build").** Three centred
/// headers, as a chat centres its dates: Wallet, Safety, App. Under each, one
/// bubble a setting, hugging its words, pointed on the told side: the
/// setting's name in white on top, its state small and grey under it
/// (flipped the same day: you look for the name), any real mark, and the
/// arrow that says it
/// opens. A tick tapback stands on a bubble whose state is good (backed up,
/// Tor on). It was three lists (2026-12-21) after a run of full-width
/// bubbles the owner called terrible; these hug, and the headers and names
/// make them scan. When the account is not backed up, Security still leads
/// as a bubble that says "Back up" itself: one warning, not two.
extension FeedScreen {
    /// A mark on a setting's bubble.
    static let settingsMark: CGFloat = 30

    @ViewBuilder
    var walletSettingsBubbles: some View {
        Section {
            VStack(alignment: .leading, spacing: DS.Space.s6) {
                if settingsNeedsBackup { settingsSecurityRow(alone: true) }
                settingsThread(String(localized: "Wallet")) {
                    settingsAccountsRow
                    settingsContactsRow
                    settingsRoundUpsRow
                }
                settingsThread(String(localized: "Safety")) {
                    if !settingsNeedsBackup { settingsSecurityRow(alone: false) }
                    settingsPrivacyRow
                    settingsDataRow
                }
                settingsThread(String(localized: "App")) {
                    settingsNotificationsRow
                    settingsNotesRow
                    settingsAppRow
                    #if DEBUG || TESTS
                    settingsTestsRow
                    #endif
                }
            }
            .settingsBubblesRow()
            // The nudge's landing (`ShellChrome.openYourAccount`).
            .id(ShellChrome.settingsAnchor)
        }
        .environment(\.rowPressGlows, true)
    }

    /// One header and the bubbles under it.
    private func settingsThread<Rows: View>(_ title: String, @ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: HomeThread.close) {
            Text(verbatim: title).dsText(.label15).foregroundStyle(DS.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.bottom, DS.Space.s1)
                .accessibilityAddTraits(.isHeader)
            rows()
        }
    }

    /// A fact inside a setting's state. Plain: the state is all one grey,
    /// so the name over it is the only white word (see `settingsSays`).
    static func settingsFact(_ words: String) -> Text { Text(verbatim: words) }

    /// A setting as the thread tells it: its name, what stands, its marks.
    /// **THE NAME IS WHITE, THE STATE GREY (owner, 2026-12-22: "the user is
    /// going to be looking for categories not statuses"; "they aren't looking
    /// for '3' they are looking for 'contacts'").** It was the other way
    /// round. Only a state that needs you keeps an ink of its own.
    private func settingsSays<Marks: View>(_ name: String, _ says: Text, also: Text? = nil, good: Bool = false,
                                           @ViewBuilder marks: () -> Marks = { EmptyView() },
                                           action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            action()
        } label: {
            HStack(spacing: DS.Space.s3) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name).dsText(.heading20).foregroundStyle(DS.textPrimary)
                    says.dsText(.label15).foregroundStyle(DS.textSecondary)
                    if let also { also.dsText(.label15).foregroundStyle(DS.textSecondary) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                marks()
                HomeOpens()
            }
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.quiet, in: DSBubble.says())
            .overlay(alignment: .topTrailing) {
                if good {
                    Image(systemName: "checkmark")
                        .dsGlyph(.tick, weight: .bold)
                        .foregroundStyle(DS.confirmInk)
                        .padding(DS.Space.s1 + DS.Space.hair)
                        .background(DSBubble.lifted, in: Circle())
                        .offset(x: DS.Space.s2, y: -DS.Space.s2)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle().inset(by: -HomeThread.close / 2))
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .combine)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// **A GROUP IS ONE LIST, AS HOME'S CARD IS (owner, 2026-12-21, of a
    /// bubble per setting: "its terrible").** Eight full-width bubbles read
    /// as neither a chat nor a list. A group's rows stand on one plate at the
    /// card's own pitch, name left and state right; only what needs you (not
    /// backed up) is a bubble, with its reply.
    private func settingsGroup<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0, content: rows)
            .settingsPlate()
    }

    /// Whether this account is known not to be backed up: Security leads then.
    private var settingsNeedsBackup: Bool {
        guard let account = YourAccountDemo.shownAddress, !homeSetupPending else { return false }
        return !DemoMode.isActive && !PrivateRootKey.iCloudSignedIn
            ? true : SettingsBackup.shared.last(account) == false
    }

    // MARK: - The rows, top to bottom

    /// One setting: its name, any real mark, its state. The whole bubble is
    /// one door; `reply` is what it asks you to do, under the name.
    private func settingsRow<Marks: View>(_ name: String, line: String? = nil, value: String,
                                          ink: Color = DS.textSecondary, reply: String? = nil,
                                          alone: Bool = false,
                                          @ViewBuilder marks: () -> Marks = { EmptyView() },
                                          action: @escaping () -> Void) -> some View {
        return Button {
            DSHaptic.selection()
            action()
        } label: {
            // ONE BUBBLE HOLDS THE STATEMENT AND ITS FACT (owner, 2026-12-20:
            // "they don't have to be pairs of question and reply ... the
            // statement and fact can be in one bubble, e.g. the list names").
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                HStack(alignment: .center, spacing: DS.Space.s3) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: name).dsText(alone ? .heading20 : .body20).foregroundStyle(DS.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.75)
                        if let line {
                            Text(verbatim: line).dsText(.subhead15).foregroundStyle(DS.textTertiary).lineLimit(1)
                        }
                    }
                    // Never wider than the screen at large text: the words
                    // give a little, the name last.
                    .layoutPriority(1)
                    Spacer(minLength: DS.Space.s2)
                    // The marks of what it holds stand inline, before its state
                    // (owner, 2026-12-20, mock C: "name left, fact right, marks
                    // inline"): none hang over the bubble above.
                    marks()
                        if !value.isEmpty {
                        Text(verbatim: value).dsText(.body20).foregroundStyle(ink)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    Image(systemName: "chevron.right").dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                        .accessibilityHidden(true)
                }
                if let reply {
                    Text(verbatim: reply).dsText(.heading20).foregroundStyle(DS.pickInk)
                }
            }
            .modifier(SettingsRowShell(alone: alone))
        }
        .buttonStyle(SettingsRowPress(alone: alone))
        .accessibilityElement(children: .combine)
    }

    private var settingsAccountsRow: some View {
        let privately = homePrivatePlaces
        let account = YourAccountDemo.shownAddress
        let count = Self.settingsFact(privately.isEmpty ? String(localized: "None yet")
            : privately.count == 1 ? String(localized: "1 private")
            : String(localized: "\(privately.count) private"))
        return settingsSays(String(localized: "Your accounts"),
                            account != nil && !privately.isEmpty ? Text("\(Self.settingsFact(String(localized: "A Safe"))) and \(count)")
                                : account != nil ? Self.settingsFact(String(localized: "A Safe")) : count,
                           marks: {
            HStack(spacing: -8) {
                if account != nil {
                    ReceiveMark(image: "brand-safe", side: FeedScreen.settingsMark)
                }
                // Two marks, as Contacts': a third shrank the row's name.
                ForEach(privately.prefix(account != nil ? 1 : 2)) { place in
                    BridgeIcon(name: place.name, size: FeedScreen.settingsMark)
                        .clipShape(Circle())
                }
            }
            .accessibilityHidden(true)
        }) {
            chrome.walletSection = .settingsAccounts
        }
    }

    private var settingsContactsRow: some View {
        // Who you deal with, as the Contacts page lists them (prd §1392, #688):
        // a wallet you follow as your own is Accounts', not a contact.
        let people = AddressBook.shared.all.filter { !WalletStore.shared.watches($0.address) }
        let count = people.count
        return settingsSays(String(localized: "Contacts"),
                            Self.settingsFact(count == 0 ? String(localized: "None yet") : "\(count)"),
                           marks: {
            HStack(spacing: -8) {
                ForEach(people.prefix(2)) { entry in
                    WalletFace(address: entry.address, size: DS.Face.ledger, circular: true)
                        .clipShape(Circle())
                }
            }
            .accessibilityHidden(true)
        }) {
            route.push(.contacts(""))
        }
    }

    /// **NOTES ARE HERE, FOR NOW (owner, 2026-12-21: "what if someone wants to
    /// see the notes they have. for now add it to settings. we will just have
    /// to figure it out").** The + adds one; this is where you read them.
    private var settingsNotesRow: some View {
        settingsSays(String(localized: "Notes"), Self.settingsFact(String(localized: "All notes"))) {
            route.push(.notes)
        }
    }

    /// Round-ups is the account's: with none there is no page.
    @ViewBuilder
    private var settingsRoundUpsRow: some View {
        if YourAccountDemo.shownAddress != nil {
            let goal = SavingsGoalStore.shared.shown
            let saved = SavingsGoal.savedNow()
            // The page's own words for the goal (`MoveSecurity.savingsGoalRow`).
            let goalSays: Text? = goal.map { goal in
                BalancePrivacy.shared.withheld
                    ? Text("Goal \(Self.settingsFact(SavingsGoal.percent(saved: saved, goal: goal)))")
                    : saved >= goal.dollars
                    ? Text("Goal of \(Self.settingsFact(WalletValue.money(goal.dollars))) reached")
                    : Text("\(Self.settingsFact(WalletValue.money(saved))) of \(WalletValue.money(goal.dollars))")
            }
            settingsSays(String(localized: "Savings"),
                         RoundUps.setting.on ? Text("Round-ups to the next \(Self.settingsFact("$\(RoundUps.setting.step)"))")
                            : Text("Round-ups \(Self.settingsFact(String(localized: "Off")))"),
                         also: goalSays,
                        marks: {
                BridgeIcon(name: "Privacy Pools", size: FeedScreen.settingsMark)
                    .clipShape(Circle()).accessibilityHidden(true)
            }) {
                chrome.walletSection = .settingsSaving
            }
        }
    }

    /// Security is the account's too: with none it offers to make one.
    @ViewBuilder
    private func settingsSecurityRow(alone: Bool) -> some View {
        if let account = YourAccountDemo.shownAddress {
            let backedUp = !DemoMode.isActive && !PrivateRootKey.iCloudSignedIn ? false
                : SettingsBackup.shared.last(account)
            let pending = homeSetupPending
            if !alone {
                let word = pending ? String(localized: "Finish setup")
                    : backedUp == nil ? String(localized: "Check backup")
                    : backedUp == true ? String(localized: "Backed up") : String(localized: "Not backed up")
                let ink = pending || backedUp == false ? DS.attentionInk : DS.textSecondary
                let coSigner = SettingsBackup.shared.coSigner(account)
                settingsSays(String(localized: "Security"),
                             backedUp == true && !pending
                                ? Text("\(Self.settingsFact(word)) to iCloud Keychain")
                                : Text(verbatim: word).fontWeight(.semibold).foregroundStyle(ink),
                             also: pending ? nil : coSigner.map {
                                 Self.settingsFact($0 ? String(localized: "Co-signer") : String(localized: "No co-signer"))
                             },
                             good: backedUp == true && !pending) {
                    chrome.walletSection = .settingsSecurity
                }
            } else {
            settingsRow(String(localized: "Security"),
                        line: backedUp == true && !pending ? String(localized: "iCloud Keychain") : nil,
                        value: pending ? String(localized: "Finish setup")
                            : backedUp == nil ? String(localized: "Check backup")
                            : backedUp == true ? String(localized: "Backed up") : String(localized: "Not backed up"),
                        ink: pending || backedUp == false ? DS.attentionInk
                            : backedUp == true ? DS.confirmInk : DS.textSecondary,
                        reply: backedUp == false && !pending ? String(localized: "Back up") : nil,
                        alone: alone) {
                chrome.walletSection = .settingsSecurity
            }
            }
        } else {
            settingsSays(String(localized: "Security"),
                         Text(verbatim: String(localized: "Create account")).fontWeight(.semibold).foregroundStyle(DS.pickInk)) {
                chrome.moveTray = true
            }
        }
    }

    private var settingsDataRow: some View {
        settingsSays(String(localized: "Data"),
                     Self.settingsFact(UserDefaults.standard.bool(forKey: "icloud.sync") ? String(localized: "Syncs with iCloud") : String(localized: "This iPhone"))) {
            route.push(.settingsPage(.data))
        }
    }

    private var settingsPrivacyRow: some View {
        let state = TorStatus.shared.state
        let on: Bool = switch state { case .idle, .ready: true; default: false }
        return settingsSays(String(localized: "Privacy"),
                            Text("Tor \(Self.settingsFact(TorFact.word(state)))"), good: on) {
            chrome.walletSection = .settingsPrivacy
        }
    }

    private var settingsNotificationsRow: some View {
        settingsSays(String(localized: "Notifications"),
                     Self.settingsFact(Notifications.settings.anyOn ? String(localized: "On") : String(localized: "Off"))) {
            route.push(.settingsPage(.notifications))
        }
    }

    private var settingsAppRow: some View {
        settingsSays(String(localized: "App"),
                     Self.settingsFact(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""),
                    marks: { CasberiAppIcon(size: FeedScreen.settingsMark).accessibilityHidden(true) }) {
            chrome.walletSection = .settingsApp
        }
    }

    #if DEBUG || TESTS
    /// Every way money moves, to try one by one. Never in a store build.
    private var settingsTestsRow: some View {
        settingsSays("Tests", HomeThread.figure(PhoneTests.shared.fact)) { PhoneTestsWindow.show(in: chrome) }
    }
    #endif

    // MARK: - Your accounts' linked apps

    /// Linked apps, under your own accounts: Settings is where you set up
    /// what Casberi reads (money only, 2026-12-19). Watched tokens left
    /// (owner, 2026-12-20: not accounts): Home's + watches the first,
    /// its Watchlist card holds the rest.
    @ViewBuilder
    var walletSettingsLinked: some View {
        let linked = homeLinkedSources
        Section {
            settingsRow(String(localized: "Linked accounts"),
                        value: linked.isEmpty ? String(localized: "Link") : "\(linked.count)",
                        ink: linked.isEmpty ? DS.pickInk : DS.textSecondary, alone: true) {
                route.present(.apps)
            }
            // Air over the bubble: the Following plate above ends flush with
            // this row's top, so the two touched.
            .padding(.top, DS.Space.s3)
            .settingsBubblesRow()
        }
        .environment(\.rowPressGlows, true)
    }

    // MARK: - Privacy and App

    /// How you are seen: Tor, where you read from, what the screen shows and
    /// every host the app reaches. Bubbles, as Settings is (mock E).
    @ViewBuilder
    var walletSettingsPrivacy: some View {
        Section {
            VStack(alignment: .leading, spacing: DS.Space.s6) {
                settingsGroup {
                    HStack(spacing: DS.Space.s3) {
                        Text("Tor").dsText(.body20).foregroundStyle(DS.textPrimary)
                        Spacer(minLength: DS.Space.s2)
                        Text(verbatim: TorFact.word(TorStatus.shared.state))
                            .dsText(.body20).foregroundStyle(TorFact.ink(TorStatus.shared.state))
                    }
                    .settingsLine()
                    .accessibilityElement(children: .combine)
                    settingsDoor(String(localized: "Nodes")) { feedSheet = .ownNodes }
                }
                settingsGroup {
                    DSToggleRow(title: Text("Hide balances"),
                                isOn: Binding(get: { BalancePrivacy.shared.hidden },
                                              set: { on in
                                                  if on != BalancePrivacy.shared.hidden { BalancePrivacy.shared.toggleByHand() }
                                              }))
                        .settingsLine()
                    HidePreviewsRow()
                        .settingsLine()
                }
                settingsGroup {
                    settingsDoor(String(localized: "Who sees what")) { route.push(.reach) }
                }
            }
            .settingsBubblesRow()
        }
        .environment(\.rowPressGlows, true)
    }

    /// A line that only opens: a name and its chevron.
    private func settingsDoor(_ name: String, action: @escaping () -> Void) -> some View {
        settingsRow(name, value: "", action: action)
    }

    /// The app itself: its theme, language, support and licenses.
    @ViewBuilder
    var walletSettingsApp: some View {
        Section {
            SettingsRows(style: .bubbles, appOnly: true)
                .settingsBubblesRow()
            SettingsRows(style: .colophon)
                .padding(.bottom, DS.Space.s6)
                .walletStackRow()
        }
        .environment(\.rowPressGlows, true)
    }
}

/// What the app switcher shows. It stands with Hide balances in Privacy, not
/// in Data (owner, 2026-12-19).
private struct HidePreviewsRow: View {
    @AppStorage("privacy.hidePreviews") private var hidden = true

    var body: some View {
        DSToggleRow(title: Text("Hide previews"),
                    isOn: Binding(get: { hidden }, set: { hidden = $0; DSHaptic.tap() }))
    }
}
