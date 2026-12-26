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

extension View {
    /// **ROWS ON A PLATE (owner, 2026-12-22: "Tidy them").** Names in one
    /// weight at the card's pitch, each step of Settings on one plate.
    func settingsPlate() -> some View {
        padding(.vertical, DS.Space.s2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HomeSlipPaper.fill,
                        in: RoundedRectangle(cornerRadius: HomeWidgetShape.corner, style: .continuous))
            .cardEdge(RoundedRectangle(cornerRadius: HomeWidgetShape.corner, style: .continuous))
    }

    /// A + thread's rows on Settings' plate; nothing anywhere else, where a
    /// tray's rows stand bare. `bleed` is how far the plate runs out past
    /// rows that bring no margin of their own.
    func threadPlate(bleed: CGFloat = 0) -> some View { modifier(ThreadPlate(bleed: bleed)) }

    /// One line of a Settings plate.
    func settingsLine() -> some View {
        // A bubble's own inset, so a plate's words start where the question
        // above it starts.
        padding(.horizontal, DSThreadBubble.padH)
            .frame(maxWidth: .infinity, minHeight: HomeHoldingPitch.line, alignment: .leading)
            .contentShape(Rectangle())
    }
}

extension EnvironmentValues {
    /// Standing in a + thread, where every list is on a plate.
    @Entry var threadPlates = false
}

/// **EVERY LIST IN THE + STANDS ON ONE PLATE.** Contacts and Settings did,
/// and Watchlist, Subscriptions, Linked accounts and Followed wallets ran
/// straight down the black, so one menu opened onto two kinds of page.
struct ThreadPlate: ViewModifier {
    let bleed: CGFloat
    @Environment(\.threadPlates) private var on

    func body(content: Content) -> some View {
        if on {
            let shape = RoundedRectangle(cornerRadius: HomeWidgetShape.corner, style: .continuous)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.vertical, DS.Space.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { shape.fill(HomeSlipPaper.fill).cardEdge(shape).padding(.horizontal, -bleed) }
                .padding(.bottom, DS.Space.s2)
        } else {
            content
        }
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
/// are settings and the plus menu").** Five lines under "What do you want to
/// change?", one plain word each: You, Security, Privacy, Data, App. "Privacy
/// and data" was one line for an hour ("sounds like we can't decide"). Your
/// accounts left it: Move lists them, and copies and explains each; Following
/// and the Safes you sign for are the +'s Wallets, linked apps its Linked.
struct SettingsPlate: View {
    /// The step a line opens, and the bubble you say it with.
    let go: (SettingsAsk, String) -> Void
    /// Security with no account: the walk that makes one.
    let createAccount: () -> Void
    #if DEBUG || TESTS
    let tests: () -> Void
    #endif
    @Environment(ShellChrome.self) private var chrome

    /// A mark on a setting's line.
    static let mark: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsLine(name: SettingsAsk.you.words, says: ProfileStore.shared.name.map { Text(verbatim: $0) } ?? Text("Add your name"),
                         opens: false, act: { step(.you) }) {
                YouFace(size: Self.mark).accessibilityHidden(true)
                AccountLine<EmptyView>.chevron
            }
            security
            SettingsLine(name: SettingsAsk.privacy.words,
                         says: Text("Tor \(Text(verbatim: TorFact.word(TorStatus.shared.state)).foregroundStyle(TorFact.ink(TorStatus.shared.state)))")) {
                step(.privacy)
            }
            SettingsLine(name: SettingsAsk.data.words,
                         says: Text(verbatim: UserDefaults.standard.bool(forKey: "icloud.sync")
                                    ? String(localized: "Syncs with iCloud") : String(localized: "This iPhone"))) {
                step(.data)
            }
            SettingsLine(name: SettingsAsk.app.words,
                         says: Text(verbatim: SettingsAbout.version)) {
                step(.app)
            }
            #if DEBUG || TESTS
            // Every way money moves, to try one by one. Never in a store build.
            SettingsLine(name: "Tests", says: Text(verbatim: PhoneTests.shared.fact), act: tests)
            #endif
        }
        .settingsPlate()
        .environment(\.rowPressGlows, true)
    }

    private func step(_ ask: SettingsAsk) { go(ask, ask.words) }

    /// Security is the account's: with none it offers to make one.
    @ViewBuilder private var security: some View {
        let name = SettingsAsk.security.words
        if let account = YourAccountDemo.shownAddress {
            let pending = SettingsStanding.setupPending(chrome)
            let backedUp = SettingsStanding.needsBackup ? false : SettingsStanding.backedUp(account)
            let word = pending ? String(localized: "Finish setup")
                : backedUp == nil ? String(localized: "Check backup")
                : backedUp == true ? String(localized: "Backed up") : String(localized: "Not backed up")
            SettingsLine(name: name,
                         says: Text(verbatim: word).foregroundStyle(pending || backedUp == false ? DS.attentionInk
                                                                    : backedUp == true ? DS.confirmInk : DS.textSecondary)) {
                step(.security)
            }
        } else {
            SettingsLine(name: name, says: Text(verbatim: String(localized: "Create account")).foregroundStyle(DS.pickInk),
                         act: createAccount)
        }
    }
}
