import SwiftUI

/// A DELEGATION, OPENED FROM PERMISSIONS (user: "how would someone
/// be able to know what they delegated to … and how would they be able to
/// revoke the delegation").
///
/// Every sheet's anatomy: its mark and name on one line from the left, what
/// it can do and where under them, then Details, and its acts at the foot.
///
/// **Revoke is a door, never a signature.** Only the account's own key can
/// undo an EIP-7702 delegation (a new authorization pointing at nothing), and
/// Casberi holds no key for a wallet it watches; your own account is a Safe,
/// which carries no delegation. So Revoke opens the wallet app that set it,
/// where it is undone, and is drawn only while that app is on this phone.
/// An unknown contract has no app to name, so its sheet says what to
/// do instead, in the one sentence it carries (the money line).
struct WalletDelegationSheet: View {
    let delegation: WalletDelegation

    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                head
                    .padding(.top, DS.Space.s8 - DS.Space.s4)
                    .settleIn(delay: 0.06)
                if delegation.isUnknown {
                    Text("If you didn’t sign this, move your money to a new account.")
                        .dsText(.body20)
                        .foregroundStyle(DS.destructiveInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, DSRoomChassis.leadInset - DS.Space.s4)
                }
                SheetCard(name: String(localized: "Details")) {
                    DSSpecTable {
                        ForEach(facts, id: \.label) { fact in
                            DSSpecRow(label: Text(verbatim: fact.label), value: Text(verbatim: fact.value))
                        }
                    }
                }
                DSReplyActs(acts: acts, line: true)
                    .settleIn(delay: 0.08)
            }
            .padding(DS.Space.s4)
        }
        .pageFitSheet()
        // A copy wears a checkmark for a beat, as the thing sheet's does.
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .milliseconds(1200))
            copied = false
        }
    }

    // MARK: The head

    private var head: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(spacing: DS.Space.s3) {
                AssetMark(name: delegation.name ?? "", size: DS.Face.shelf)
                Text(verbatim: delegation.name ?? AddressTail.short(delegation.delegate))
                    .dsText(.heading24)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(verbatim: WalletPermissions.Power.actsAsWallet.short)
                .dsText(.body20)
                .foregroundStyle(delegation.isUnknown ? DS.destructiveInk : DS.attentionInk)
            Text(verbatim: networks)
                .dsText(.label15)
                .foregroundStyle(DS.textSecondary)
        }
        .padding(.horizontal, DSRoomChassis.leadInset - DS.Space.s4)
        .accessibilityElement(children: .combine)
    }

    private var networks: String {
        delegation.networks
            .map { WalletIngest.displayName(forNetwork: $0) ?? $0 }
            .joined(separator: " · ")
    }

    // MARK: The acts

    private var appURL: URL? {
        guard let app = delegation.app,
              HandOffState.installedSchemes.contains(app.scheme) else { return nil }
        return URL(string: "\(app.scheme)://")
    }

    private var explorerURL: URL? {
        delegation.networks.first
            .flatMap { WalletIngest.explorerAddressURL(forNetwork: $0, address: delegation.delegate) }
            .flatMap(URL.init(string:))
    }

    /// The likeliest last: Revoke while its app is here, else the explorer.
    private var acts: [DSReplyActs.Act] {
        var out: [DSReplyActs.Act] = [
            .init(copied ? String(localized: "Copied") : String(localized: "Copy"), id: "copy", quiet: true) {
                DSPasteboard.copy(delegation.delegate)
                copied = true
            },
        ]
        if let explorerURL {
            out.append(.init(String(localized: "Explorer"), id: "explorer") { UIApplication.shared.open(explorerURL) })
        }
        if let appURL {
            out.append(.init(String(localized: "Revoke"), id: "revoke") { UIApplication.shared.open(appURL) })
        }
        return out
    }

    // MARK: Details

    private var facts: [(label: String, value: String)] {
        let watched = WalletStore.shared.addresses
        let names = delegation.accounts.map { WalletScopeRail.caption(for: $0, in: watched).name }
        return [
            (String(localized: "Status"),
             delegation.isUnknown ? String(localized: "Unknown") : String(localized: "Active")),
            (delegation.accounts.count > 1 ? String(localized: "Accounts") : String(localized: "Account"),
             ListFormatter.localizedString(byJoining: names)),
            (String(localized: "Contract"), AddressTail.short(delegation.delegate)),
        ]
    }
}

extension FeedScreen {
    /// `-delegationSheet YES|unknown|<0x…>` — with `-openRoom Wallet -openSection
    /// permissions`, raise the first delegation's sheet (or the named
    /// contract's) once the read has landed (DEBUG; NSLogs `delegationSheet:`
    /// with every delegation), because a `simctl`-launched capture has no tap.
    func delegationSheetProbe() {
        #if DEBUG
        guard !Self.delegationSheetProbed,
              let raw = UserDefaults.standard.string(forKey: "delegationSheet"), !raw.isEmpty else { return }
        let all = WalletDelegation.all(walletLive.acting)
        guard !all.isEmpty else { return }
        Self.delegationSheetProbed = true
        NSLog("[Casberi] delegationSheet: %@ (%d: %@)", raw, all.count,
              all.map { "\($0.name ?? "unknown") \($0.delegate) \($0.networks.joined(separator: ",")) app=\($0.app?.scheme ?? "-")" }
                .joined(separator: " | "))
        // `unknown` draws the red sheet over the first one's accounts: the
        // demo's only delegate is MetaMask's, and nothing names this contract.
        if raw == "unknown" {
            feedSheet = .delegation(WalletDelegation(delegate: "0x5e1d0c7a2b9f4e3d8c6a1b0f7e2d9c4a3b8f9f2c",
                                                     name: nil, vendor: nil,
                                                     networks: all[0].networks, accounts: all[0].accounts))
            return
        }
        feedSheet = .delegation(all.first { $0.delegate == raw.lowercased() } ?? all[0])
        #endif
    }
}
