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
}

/// **SETTINGS IS ONE LIST (owner, 2026-12-20: "settings looks better as one
/// list"; "if the app is hard to scan it means the design isn't working").**
/// One card of rows, every setting the same shape: its name, a grey line
/// where it has one, its state at the trailing edge, a chevron. A state keeps
/// its ink (Backed up is green). Home keeps its offset bubbles: it is the
/// chat, and this is where you look something up.
extension FeedScreen {
    @ViewBuilder
    var walletSettingsBubbles: some View {
        Section {
            VStack(spacing: 0) {
                settingsAccountsRow
                settingsContactsRow
                settingsRoundUpsRow
                settingsSecurityRow
                settingsDataRow
                settingsPrivacyRow
                settingsNotificationsRow
                settingsAppRow
            }
            .background(DSBubble.news, in: RoundedRectangle(cornerRadius: DSBubble.radius, style: .continuous))
            .padding(.top, DS.Space.s4)
            .listRowInsets(.init(top: 0, leading: HomeSlipPaper.margin, bottom: DS.Space.s6,
                                 trailing: HomeSlipPaper.margin))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            // The nudge's landing (`ShellChrome.openYourAccount`).
            .id(ShellChrome.settingsAnchor)
        }
        .environment(\.rowPressGlows, true)
    }

    // MARK: - The rows, top to bottom

    /// One row: name (and a grey line), the state, a chevron.
    private func settingsRow(_ name: String, line: String? = nil, value: String, ink: Color = DS.textSecondary,
                             action: @escaping () -> Void) -> some View {
        Button {
            DSHaptic.selection()
            action()
        } label: {
            HStack(spacing: DS.Space.s3) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name).dsText(.heading20).foregroundStyle(DS.textPrimary)
                    if let line {
                        Text(verbatim: line).dsText(.subhead15).foregroundStyle(DS.textTertiary)
                    }
                }
                Spacer(minLength: DS.Space.s2)
                Text(verbatim: value).dsText(.body20).foregroundStyle(ink)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.right").dsGlyph(.subhead).foregroundStyle(DS.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.vertical, DS.Space.s2)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .accessibilityElement(children: .combine)
    }

    private var settingsAccountsRow: some View {
        let privately = homePrivatePlaces
        let account = YourAccountDemo.shownAddress
        return settingsRow(String(localized: "Your accounts"),
                           line: account != nil ? String(localized: "Safe · public") : nil,
                           value: privately.isEmpty ? String(localized: "None yet")
                                : privately.count == 1 ? String(localized: "1 private")
                                : String(localized: "\(privately.count) private")) {
            chrome.walletSection = .settingsAccounts
        }
    }

    private var settingsContactsRow: some View {
        let count = AddressBook.shared.all.count
        return settingsRow(String(localized: "Contacts"), value: count == 0 ? "" : "\(count)") {
            route.push(.contacts(""))
        }
    }

    /// Round-ups is the account's: with none there is no page.
    @ViewBuilder
    private var settingsRoundUpsRow: some View {
        if YourAccountDemo.shownAddress != nil {
            settingsRow(String(localized: "Round-ups"),
                        value: RoundUps.setting.on ? "$\(RoundUps.setting.step)" : String(localized: "Off")) {
                chrome.walletSection = .settingsSaving
            }
        }
    }

    /// Security is the account's too: with none it offers to make one.
    @ViewBuilder
    private var settingsSecurityRow: some View {
        if let account = YourAccountDemo.shownAddress {
            let backedUp = !DemoMode.isActive && !PrivateRootKey.iCloudSignedIn ? false
                : SettingsBackup.shared.last(account)
            let pending = homeSetupPending
            settingsRow(String(localized: "Security"),
                        line: backedUp == true && !pending ? String(localized: "iCloud Keychain") : nil,
                        value: pending ? String(localized: "Finish setup")
                            : backedUp == nil ? String(localized: "Check backup")
                            : backedUp == true ? String(localized: "Backed up") : String(localized: "Not backed up"),
                        ink: pending || backedUp == false ? DS.attentionInk
                            : backedUp == true ? DS.confirmInk : DS.textSecondary) {
                chrome.walletSection = .settingsSecurity
            }
        } else {
            settingsRow(String(localized: "Security"), value: String(localized: "Create account"), ink: DS.pickInk) {
                chrome.moveTray = true
            }
        }
    }

    private var settingsDataRow: some View {
        settingsRow(String(localized: "Data"),
                    value: UserDefaults.standard.bool(forKey: "icloud.sync") ? String(localized: "Syncs with iCloud") : String(localized: "This iPhone")) {
            route.push(.settingsPage(.data))
        }
    }

    private var settingsPrivacyRow: some View {
        settingsRow(String(localized: "Privacy"), value: "Tor \(TorFact.word(TorStatus.shared.state))") {
            chrome.walletSection = .settingsPrivacy
        }
    }

    private var settingsNotificationsRow: some View {
        settingsRow(String(localized: "Notifications"),
                    value: Notifications.settings.anyOn ? String(localized: "On") : String(localized: "Off")) {
            route.push(.settingsPage(.notifications))
        }
    }

    private var settingsAppRow: some View {
        settingsRow(String(localized: "App"),
                    value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") {
            chrome.walletSection = .settingsApp
        }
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
            AccountPlate(name: String(localized: "Linked"), glyph: "") {
                AccountLine(label: String(localized: "Linked accounts"),
                            value: linked.isEmpty ? nil : "\(linked.count)",
                            end: linked.isEmpty ? .acts(String(localized: "Link")) : .opens,
                            action: {
                                route.present(.apps)
                            })
            }
            // Air over the plate: the Following plate above ends flush with
            // this row's top, so the two touched.
            .padding(.top, DS.Space.s3)
            .walletStackRow()
        }
        .environment(\.feedSectionPanelFilled, false)
    }

    // MARK: - Privacy and App

    /// How you are seen: Tor, where you read from, what the screen shows and
    /// every host the app reaches.
    @ViewBuilder
    var walletSettingsPrivacy: some View {
        Section {
            AccountPlate(name: String(localized: "Privacy"), glyph: "") {
                AccountLine(label: String(localized: "Tor"), value: TorFact.word(TorStatus.shared.state),
                            ink: TorFact.ink(TorStatus.shared.state), end: .states)
                AccountLine(label: String(localized: "Nodes"), value: nil, end: .opens,
                            action: { feedSheet = .ownNodes })
                DSToggleRow(title: Text("Hide balances"),
                            isOn: Binding(get: { BalancePrivacy.shared.hidden },
                                          set: { on in
                                              if on != BalancePrivacy.shared.hidden { BalancePrivacy.shared.toggleByHand() }
                                          }))
                    .walletRowPitch()
                HidePreviewsRow()
                    .walletRowPitch()
                AccountLine(label: String(localized: "Who sees what"), end: .opens,
                            action: { route.push(.reach) })
            }
            .walletStackRow()
        }
        .environment(\.feedSectionPanelFilled, false)
    }

    /// The app itself: its theme, language, support and licenses.
    @ViewBuilder
    var walletSettingsApp: some View {
        Section {
            AccountPlate(name: String(localized: "App"), glyph: "") {
                SettingsRows(style: .lines, appOnly: true)
            }
            .walletStackRow()
            SettingsRows(style: .colophon)
                .padding(.bottom, DS.Space.s6)
                .walletStackRow()
        }
        .environment(\.feedSectionPanelFilled, false)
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
