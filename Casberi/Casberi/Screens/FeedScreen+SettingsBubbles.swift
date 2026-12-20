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

/// **SETTINGS IS BUBBLES (money only, 2026-12-19; owner: "ya this is good").**
/// Home's grammar: each section a bubble saying one fact, a door to its page;
/// Round-ups and Notifications bare lines. **SETTINGS IS ONE SCREEN (owner,
/// 2026-12-20: "it should all be on one screen. tighten it up").** The one
/// column of alternating sides scrolled, so the bubbles stand two to a row,
/// yours on the right and a step lower.
extension FeedScreen {
    @ViewBuilder
    var walletSettingsBubbles: some View {
        Section {
            VStack(spacing: HomeWidgetShape.gap) {
                settingsPair(settingsAccountsBubble, settingsContactsBubble)
                settingsRoundUpsLine
                settingsPair(settingsSecurityOrCreate, settingsDataBubble)
                settingsPair(settingsPrivacyBubble, settingsAppBubble)
                settingsNotificationsLine
            }
            // The corner marks' top half.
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

    /// Two bubbles on one row, the one on your side a step lower, so the pair
    /// reads as told then answered (owner, 2026-12-20: "stagger these a tiny
    /// bit so it's more clearly like a chat"). From Dynamic Type's larger
    /// sizes each takes the whole row, unstepped.
    private func settingsPair<Told: View, Yours: View>(_ told: Told, _ yours: Yours) -> some View {
        let beside = typeSize <= .xLarge
        let step = beside ? DS.Space.s4 : 0
        let layout = beside
            ? AnyLayout(HStackLayout(spacing: HomeWidgetShape.gap))
            : AnyLayout(VStackLayout(spacing: HomeWidgetShape.gap))
        return layout {
            told.padding(.bottom, step)
            yours.padding(.top, step)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - The bubbles, top to bottom

    /// Your accounts, with the places that hold them as its tapbacks.
    @ViewBuilder
    private var settingsAccountsBubble: some View {
        let privately = homePrivatePlaces
        let account = YourAccountDemo.shownAddress
        settingsBubble(String(localized: "Your accounts"), tall: true, opens: .settingsAccounts) {
            VStack(alignment: .leading, spacing: 2) {
                Text(privately.isEmpty ? String(localized: "None yet")
                        : privately.count == 1 ? String(localized: "1 private")
                        : String(localized: "\(privately.count) private"))
                    .dsText(.price20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                if account != nil {
                    Text("Safe · public").dsText(.label15).foregroundStyle(DS.textSecondary)
                }
            }
        }
        .homeTapback {
            HStack(spacing: HomeWidgetShape.tapbackOverlap) {
                if account != nil {
                    ReceiveMark(image: "brand-safe", side: HomeWidgetShape.tapback)
                        .homeTapbackRing()
                }
                ForEach(privately.prefix(4)) { place in
                    BridgeIcon(name: place.name, size: HomeWidgetShape.tapback)
                        .clipShape(Circle())
                        .homeTapbackRing()
                }
            }
            .accessibilityHidden(true)
        }
    }

    /// Contacts, their first two faces as its tapbacks.
    @ViewBuilder
    private var settingsContactsBubble: some View {
        let people = AddressBook.shared.all
        Button {
            DSHaptic.selection()
            route.push(.contacts(""))
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Contacts").dsText(.label15).foregroundStyle(DS.textSecondary)
                if !people.isEmpty {
                    Text(verbatim: "\(people.count)").dsText(.price20).fontWeight(.medium)
                        .monospacedDigit().foregroundStyle(DS.textPrimary)
                }
            }
            .padding(.vertical, DS.Space.s3)
            .homeWidget(yours: true)
            .homeTapback {
                HStack(spacing: HomeWidgetShape.tapbackOverlap) {
                    ForEach(people.prefix(2)) { entry in
                        WalletFace(address: entry.address, size: DS.Face.ledger, circular: true)
                            .clipShape(Circle())
                            .homeTapbackRing()
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .buttonStyle(PressSpring())
    }

    /// Round-ups, centred. It is the account's: with none there is no page.
    @ViewBuilder
    private var settingsRoundUpsLine: some View {
        if YourAccountDemo.shownAddress != nil {
            homeDoorLine(String(localized: "Round-ups"),
                         figure: RoundUps.setting.on ? "$\(RoundUps.setting.step)" : String(localized: "Off")) {
                chrome.walletSection = .settingsSaving
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Security is the account's too: with none it offers to make one.
    @ViewBuilder
    private var settingsSecurityOrCreate: some View {
        if let account = YourAccountDemo.shownAddress {
            settingsSecurityBubble(account)
        } else {
            Button {
                DSHaptic.selection()
                chrome.moveTray = true
            } label: {
                VStack(alignment: .leading, spacing: DS.Space.s2) {
                    Text("Security").dsText(.label15).foregroundStyle(DS.textSecondary)
                    Text("Create account").dsText(.heading24).foregroundStyle(DS.pickInk)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.vertical, HomeSlipPaper.pad)
                .frame(minHeight: HomeWidgetShape.tall)
                .homeWidget()
            }
            .buttonStyle(PressSpring())
        }
    }

    /// Where your data lives.
    private var settingsDataBubble: some View {
        Button {
            DSHaptic.selection()
            route.push(.settingsPage(.data))
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Data").dsText(.label15).foregroundStyle(DS.textSecondary)
                Text(UserDefaults.standard.bool(forKey: "icloud.sync") ? "Syncs with iCloud" : "This iPhone")
                    .dsText(.body20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, DS.Space.s3)
            .homeWidget(yours: true)
        }
        .buttonStyle(PressSpring())
    }

    /// The app, its icon as its tapback.
    private var settingsAppBubble: some View {
        Button {
            DSHaptic.selection()
            chrome.walletSection = .settingsApp
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("App").dsText(.label15).foregroundStyle(DS.textSecondary)
                Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    .dsText(.price20).fontWeight(.medium).monospacedDigit().foregroundStyle(DS.textPrimary)
            }
            .padding(.vertical, DS.Space.s3)
            .homeWidget(yours: true)
            .homeTapback {
                CasberiAppIcon(size: HomeWidgetShape.tapback)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(PressSpring())
    }

    /// Notifications, centred.
    private var settingsNotificationsLine: some View {
        homeDoorLine(String(localized: "Notifications"),
                     figure: Notifications.settings.anyOn ? String(localized: "On") : String(localized: "Off")) {
            DSHaptic.selection()
            route.push(.settingsPage(.notifications))
        }
        .frame(maxWidth: .infinity)
    }

    private var settingsPrivacyBubble: some View {
        settingsBubble(String(localized: "Privacy"), opens: .settingsPrivacy) {
            Text(verbatim: "Tor \(TorFact.word(TorStatus.shared.state))")
                .dsText(.price20).fontWeight(.medium).foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder
    private func settingsSecurityBubble(_ account: String) -> some View {
        let backedUp = !DemoMode.isActive && !PrivateRootKey.iCloudSignedIn ? false
            : SettingsBackup.shared.last(account)
        let pending = homeSetupPending
        settingsBubble(String(localized: "Security"), tall: true, opens: .settingsSecurity) {
            VStack(alignment: .leading, spacing: 2) {
                Text(pending ? String(localized: "Finish setup")
                        : backedUp == nil ? String(localized: "Check backup")
                        : backedUp == true ? String(localized: "Backed up") : String(localized: "Not backed up"))
                    .dsText(.heading24)
                    .foregroundStyle(pending || backedUp == false ? DS.attentionInk
                                        : backedUp == true ? DS.confirmInk : DS.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if backedUp == true, !pending {
                    Text("iCloud Keychain").dsText(.label15).foregroundStyle(DS.textSecondary)
                }
            }
        }
    }

    /// One section's bubble: its name over its one fact, a door to its page.
    private func settingsBubble<Fact: View>(_ name: String, tall: Bool = false, opens page: WalletSection,
                                            @ViewBuilder fact: () -> Fact) -> some View {
        Button {
            DSHaptic.selection()
            chrome.walletSection = page
        } label: {
            VStack(alignment: .leading, spacing: tall ? DS.Space.s2 : 2) {
                Text(verbatim: name).dsText(.label15).foregroundStyle(DS.textSecondary)
                fact()
            }
            .padding(.vertical, tall ? HomeSlipPaper.pad : DS.Space.s3)
            .frame(minHeight: tall ? HomeWidgetShape.tall : nil)
            .homeWidget()
        }
        .buttonStyle(PressSpring())
        .accessibilityElement(children: .combine)
    }

    // MARK: - Your accounts' other two

    /// Linked apps and watched tokens, under your own accounts: Settings is
    /// where you set up what Casberi reads (money only, 2026-12-19).
    @ViewBuilder
    var walletSettingsLinked: some View {
        let linked = homeLinkedSources
        let watched = Watchlist.shared.tokens.count
        Section {
            AccountPlate(name: String(localized: "Linked and watched"), glyph: "") {
                AccountLine(label: String(localized: "Linked accounts"),
                            value: linked.isEmpty ? nil : "\(linked.count)",
                            end: linked.isEmpty ? .acts(String(localized: "Link")) : .opens,
                            action: {
                                route.present(.apps)
                            })
                AccountLine(label: String(localized: "Watched tokens"),
                            value: watched == 0 ? nil : "\(watched)",
                            end: watched == 0 ? .acts(String(localized: "Watch")) : .opens,
                            action: {
                                if watched == 0 { feedSheet = .watchToken } else { chrome.walletSection = .watchlist }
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
