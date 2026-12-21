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

/// **SETTINGS IS A RUN OF BUBBLES, ONE PER SETTING (owner, 2026-12-20: "i
/// like E w/ F", then "they don't have to be pairs ... the statement and
/// fact can be in one bubble").** Name on the left, state on the right,
/// tapbacks on the corner (the marks of what it holds): names read down one
/// edge, states down the other. When the account is not backed up, Casberi says
/// so first and "Back up" is the reply, and the Security answer turns orange.
/// Home keeps its offset bubbles for what is happening; this is where you
/// look something up.
extension FeedScreen {
    @ViewBuilder
    var walletSettingsBubbles: some View {
        Section {
            // A tapback stands two thirds above its answer, so each pair keeps
            // that much air from the one over it (owner, 2026-12-20: "their
            // reply bubbles are all jammed on each other").
            VStack(alignment: .leading, spacing: HomeWidgetShape.gap + DS.Space.s6) {
                settingsProblem
                settingsAccountsRow
                settingsContactsRow
                settingsRoundUpsRow
                settingsSecurityRow
                settingsDataRow
                settingsPrivacyRow
                settingsNotificationsRow
                settingsAppRow
            }
            // The tapbacks' top half.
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

    /// The one thing that needs you, said first: told, and answered by the
    /// act. Only an account that is not backed up speaks here.
    @ViewBuilder
    private var settingsProblem: some View {
        if let account = YourAccountDemo.shownAddress, !homeSetupPending,
           (!DemoMode.isActive && !PrivateRootKey.iCloudSignedIn
            ? true : SettingsBackup.shared.last(account) == false) {
            VStack(alignment: .trailing, spacing: DS.Space.s2) {
                Text("Your account isn’t backed up yet.")
                    .dsText(.body20).foregroundStyle(DS.textPrimary)
                    .padding(.horizontal, HomeWidgetShape.side).padding(.vertical, DS.Space.s3)
                    .background(HomeSlipPaper.fill, in: DSBubble.told(HomeWidgetShape.corner))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    DSHaptic.selection()
                    chrome.walletSection = .settingsSecurity
                } label: {
                    Text("Back up").dsText(.heading20).foregroundStyle(DS.pickInk)
                        .padding(.horizontal, DS.Space.s3).frame(minHeight: DS.Hit.min)
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
    }

    // MARK: - The rows, top to bottom

    /// One pair: the name told, the state answered, a step lower, the
    /// tapbacks on the answer's corner. The whole pair is one door.
    private func settingsRow<Marks: View>(_ name: String, line: String? = nil, value: String,
                                          ink: Color = DS.textSecondary,
                                          @ViewBuilder marks: () -> Marks = { EmptyView() },
                                          action: @escaping () -> Void) -> some View {
        return Button {
            DSHaptic.selection()
            action()
        } label: {
            // ONE BUBBLE HOLDS THE STATEMENT AND ITS FACT (owner, 2026-12-20:
            // "they don't have to be pairs of question and reply ... the
            // statement and fact can be in one bubble, e.g. the list names").
            HStack(alignment: .center, spacing: DS.Space.s3) {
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
            .padding(.horizontal, HomeWidgetShape.side).padding(.vertical, DS.Space.s3)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(HomeSlipPaper.fill, in: DSBubble.told(HomeWidgetShape.corner))
            .homeTapback(marks)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .combine)
    }

    /// A tapback with a glyph where the thing has no mark of its own.
    private func settingsGlyphTapback(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .dsGlyph(.tick).foregroundStyle(DS.textSecondary)
            .frame(width: HomeWidgetShape.tapback, height: HomeWidgetShape.tapback)
            .background(Circle().fill(DS.fillFaint))
            .homeTapbackRing()
            .accessibilityHidden(true)
    }

    private var settingsAccountsRow: some View {
        let privately = homePrivatePlaces
        let account = YourAccountDemo.shownAddress
        return settingsRow(String(localized: "Your accounts"),
                           line: account != nil ? String(localized: "Safe · public") : nil,
                           value: privately.isEmpty ? String(localized: "None yet")
                                : privately.count == 1 ? String(localized: "1 private")
                                : String(localized: "\(privately.count) private"),
                           marks: {
            HStack(spacing: HomeWidgetShape.tapbackOverlap) {
                if account != nil {
                    ReceiveMark(image: "brand-safe", side: HomeWidgetShape.tapback).homeTapbackRing()
                }
                ForEach(privately.prefix(4)) { place in
                    BridgeIcon(name: place.name, size: HomeWidgetShape.tapback)
                        .clipShape(Circle()).homeTapbackRing()
                }
            }
            .accessibilityHidden(true)
        }) {
            chrome.walletSection = .settingsAccounts
        }
    }

    private var settingsContactsRow: some View {
        let count = AddressBook.shared.all.count
        let people = AddressBook.shared.all
        return settingsRow(String(localized: "Contacts"), value: count == 0 ? String(localized: "None yet") : "\(count)",
                           marks: {
            HStack(spacing: HomeWidgetShape.tapbackOverlap) {
                ForEach(people.prefix(2)) { entry in
                    WalletFace(address: entry.address, size: DS.Face.ledger, circular: true)
                        .clipShape(Circle()).homeTapbackRing()
                }
            }
            .accessibilityHidden(true)
        }) {
            route.push(.contacts(""))
        }
    }

    /// Round-ups is the account's: with none there is no page.
    @ViewBuilder
    private var settingsRoundUpsRow: some View {
        if YourAccountDemo.shownAddress != nil {
            settingsRow(String(localized: "Round-ups"),
                        value: RoundUps.setting.on ? "$\(RoundUps.setting.step)" : String(localized: "Off"),
                        marks: {
                BridgeIcon(name: "Privacy Pools", size: HomeWidgetShape.tapback)
                    .clipShape(Circle()).homeTapbackRing().accessibilityHidden(true)
            }) {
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
                            : backedUp == true ? DS.confirmInk : DS.textSecondary,
                        marks: { settingsGlyphTapback("lock.fill") }) {
                chrome.walletSection = .settingsSecurity
            }
        } else {
            settingsRow(String(localized: "Security"), value: String(localized: "Create account"), ink: DS.pickInk,
                        marks: { settingsGlyphTapback("lock.fill") }) {
                chrome.moveTray = true
            }
        }
    }

    private var settingsDataRow: some View {
        settingsRow(String(localized: "Data"),
                    value: UserDefaults.standard.bool(forKey: "icloud.sync") ? String(localized: "Syncs with iCloud") : String(localized: "This iPhone"),
                    marks: { settingsGlyphTapback(UserDefaults.standard.bool(forKey: "icloud.sync") ? "icloud.fill" : "iphone") }) {
            route.push(.settingsPage(.data))
        }
    }

    private var settingsPrivacyRow: some View {
        settingsRow(String(localized: "Privacy"), value: "Tor \(TorFact.word(TorStatus.shared.state))",
                    marks: { settingsGlyphTapback("shield.fill") }) {
            chrome.walletSection = .settingsPrivacy
        }
    }

    private var settingsNotificationsRow: some View {
        settingsRow(String(localized: "Notifications"),
                    value: Notifications.settings.anyOn ? String(localized: "On") : String(localized: "Off"),
                    marks: { settingsGlyphTapback("bell.fill") }) {
            route.push(.settingsPage(.notifications))
        }
    }

    private var settingsAppRow: some View {
        settingsRow(String(localized: "App"),
                    value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                    marks: { CasberiAppIcon(size: HomeWidgetShape.tapback).accessibilityHidden(true) }) {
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
