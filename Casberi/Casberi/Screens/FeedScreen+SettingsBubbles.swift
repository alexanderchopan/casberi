import SwiftUI

/// What Settings' Security line knows about your backup: what the Security
/// page last found, never a guess. Observed, so the line says it on return.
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

/// What Settings knows before it is drawn: read by the thread as it opens
/// (`HomeAddChat`) and by its plate.
@MainActor enum SettingsStanding {
    /// Your account was started and not finished. `walkClosed` is read so the
    /// answer is asked again when the walk closes.
    static func setupPending(_ chrome: ShellChrome) -> Bool {
        YourAccountDemo.shownAddress.map { chrome.walkClosed >= 0 && YourAccountFirstOpen.setupPending($0) } ?? false
    }

    /// Whether this account is known not to be backed up: it leads then.
    static var needsBackup: Bool {
        #if DEBUG
        // `-homeBackupAsk YES`: the ask, in a demo that is backed up.
        if UserDefaults.standard.bool(forKey: "homeBackupAsk") { return true }
        #endif
        guard let account = YourAccountDemo.shownAddress, !YourAccountFirstOpen.setupPending(account) else { return false }
        return backedUp(account) == false
    }

    static func backedUp(_ account: String) -> Bool? {
        !DemoMode.isActive && !PrivateRootKey.iCloudSignedIn ? false : SettingsBackup.shared.last(account)
    }
}

/// **SETTINGS IS ONE PLATE IN THE + THREAD (owner, 2026-12-23: "in reality so
/// are settings and the plus menu", "we just have one block of settings
/// stuff", "embedded like how the other things in the plus menu are").** Five
/// lines and no headers under "What do you want to change?": Your accounts,
/// Security, Privacy, Data, App. Contacts, Savings and Notes left: each is a
/// row of the + itself. Notifications is App's. Only the question speaks: a
/// bubble a setting (2026-12-22) was nine bubbles of nine widths, and the
/// owner turned it down a day on, because a setting says nothing.
struct SettingsPlate: View {
    /// Where a line leads. The thread opens it, since it must leave first.
    enum Door {
        case page(WalletSection), data, createAccount
        #if DEBUG || TESTS
        case tests
        #endif
    }
    let open: (Door) -> Void
    @Environment(ShellChrome.self) private var chrome

    /// A mark on a setting's line.
    static let mark: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            accounts
            security
            line(WalletSection.settingsPrivacy.label,
                 Text("Tor \(Text(verbatim: TorFact.word(TorStatus.shared.state)).foregroundStyle(TorFact.ink(TorStatus.shared.state)))"),
                 to: .page(.settingsPrivacy))
            line(String(localized: "Data"),
                 Text(verbatim: UserDefaults.standard.bool(forKey: "icloud.sync")
                      ? String(localized: "Syncs with iCloud") : String(localized: "This iPhone")),
                 to: .data)
            line(WalletSection.settingsApp.label,
                 Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""),
                 marks: { CasberiAppIcon(size: Self.mark).accessibilityHidden(true) },
                 to: .page(.settingsApp))
            #if DEBUG || TESTS
            // Every way money moves, to try one by one. Never in a store build.
            line("Tests", Text(verbatim: PhoneTests.shared.fact), to: .tests)
            #endif
        }
        .settingsPlate()
        .environment(\.rowPressGlows, true)
    }

    private var accounts: some View {
        let places = FeedScreen.privatePlaces
        let account = YourAccountDemo.shownAddress
        let says = places.isEmpty ? (account != nil ? String(localized: "A Safe") : String(localized: "None yet"))
            : places.count == 1 ? String(localized: "1 private") : String(localized: "\(places.count) private")
        return line(WalletSection.settingsAccounts.label, Text(verbatim: says), marks: {
            HStack(spacing: -8) {
                if account != nil { ReceiveMark(image: "brand-safe", side: Self.mark) }
                // Two marks: a third shrank the line's name.
                ForEach(places.prefix(account != nil ? 1 : 2)) { place in
                    BridgeIcon(name: place.name, size: Self.mark).clipShape(Circle())
                }
            }
            .accessibilityHidden(true)
        }, to: .page(.settingsAccounts))
    }

    /// Security is the account's: with none it offers to make one.
    @ViewBuilder private var security: some View {
        let name = WalletSection.settingsSecurity.label
        if let account = YourAccountDemo.shownAddress {
            let pending = SettingsStanding.setupPending(chrome)
            let backedUp = SettingsStanding.needsBackup ? false : SettingsStanding.backedUp(account)
            let word = pending ? String(localized: "Finish setup")
                : backedUp == nil ? String(localized: "Check backup")
                : backedUp == true ? String(localized: "Backed up") : String(localized: "Not backed up")
            line(name, Text(verbatim: word).foregroundStyle(pending || backedUp == false ? DS.attentionInk
                                                            : backedUp == true ? DS.confirmInk : DS.textSecondary),
                 to: .page(.settingsSecurity))
        } else {
            line(name, Text(verbatim: String(localized: "Create account")).foregroundStyle(DS.pickInk), to: .createAccount)
        }
    }

    /// Its name, the marks of what it holds, what stands.
    /// **THE NAME IS WHITE, THE STATE GREY (owner, 2026-12-22: "the user is
    /// going to be looking for categories not statuses").** Only a state that
    /// needs you, or is good, keeps an ink of its own.
    private func line<Marks: View>(_ name: String, _ says: Text, @ViewBuilder marks: () -> Marks = { EmptyView() },
                                   to door: Door) -> some View {
        Button {
            DSHaptic.selection()
            open(door)
        } label: {
            HStack(spacing: DS.Space.s3) {
                Text(verbatim: name).dsText(.body20).foregroundStyle(DS.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                marks()
                says.dsText(.body20).foregroundStyle(DS.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Image(systemName: "chevron.right").dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                    .accessibilityHidden(true)
            }
            .settingsLine()
        }
        .buttonStyle(SettingsRowPress(alone: false))
        .accessibilityElement(children: .combine)
    }
}

extension FeedScreen {
    /// A page's group of lines on one plate.
    private func settingsGroup<Rows: View>(@ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0, content: rows)
            .settingsPlate()
    }

    /// One line of a settings page: its name and its state, one door.
    private func settingsRow(_ name: String, value: String, ink: Color = DS.textSecondary,
                             alone: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            action()
        } label: {
            HStack(alignment: .center, spacing: DS.Space.s3) {
                Text(verbatim: name).dsText(alone ? .heading20 : .body20).foregroundStyle(DS.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    // Never wider than the screen at large text: the words
                    // give a little, the name last.
                    .layoutPriority(1)
                Spacer(minLength: DS.Space.s2)
                if !value.isEmpty {
                    Text(verbatim: value).dsText(.body20).foregroundStyle(ink)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                Image(systemName: "chevron.right").dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                    .accessibilityHidden(true)
            }
            .modifier(SettingsRowShell(alone: alone))
        }
        .buttonStyle(SettingsRowPress(alone: alone))
        .accessibilityElement(children: .combine)
    }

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

    /// The app itself: its theme, language, notifications, support and licenses.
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
