import SwiftUI

/// A token, as the all-tokens tray draws it — Holdings' row: its
/// mark, its symbol and how many you hold, the networks it sits on under them
/// (2026-11-25), then the day's move (or its share) beside the dollars, which
/// pin to the edge; Ethereum disagreeing takes the line in amber.
struct WalletTokenRowLabel: View {
    let position: WalletPortfolio.Position
    let total: Double
    let move: Double?

    /// A row with a line under it keeps the Wallet's 52pt pitch; a one-line
    /// row is the ledger's 40.
    var twoLine: Bool {
        HoldingsCheckStore.shared.mismatched(position) || HoldingsCheckStore.shared.unchecked(position) || position.networksLine != nil
    }

    /// How many you hold, then where it sits (user, 2026-11-25);
    /// Ethereum disagreeing takes the line in amber, and a
    /// check that could not run says so in grey (2026-12-08).
    private var line: String? {
        let status: String?
        if HoldingsCheckStore.shared.mismatched(position) {
            status = String(localized: "Doesn't match Ethereum")
        } else if HoldingsCheckStore.shared.unchecked(position) {
            status = String(localized: "Not checked against Ethereum")
        } else {
            status = position.networksLine
        }
        let parts = [position.amount.map { WalletValue.held($0) }, status]
            .compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The day's move, where a read has one; a move that rounds
    /// to nothing says nothing: a stablecoin's "0.0%" is
    /// dropped, not greyed. With no move, its share of the whole.
    private var under: (text: String, ink: Color)? {
        if let move {
            guard !TokenChartStyle.isFlat(move) else { return nil }
            return (TokenChartStyle.changeText(move), move > 0 ? DS.confirmInk : DS.destructiveInk)
        }
        guard total > 0 else { return nil }
        let pct = Int((position.usd / total * 100).rounded())
        return pct >= 1 ? ("\(pct)%", DS.textTertiary) : nil
    }

    var body: some View {
        // Home's and Move's token row (`TokenRowLabel`): the mark, the
        // symbol over its line, and the dollars over the day pinned to the
        // edge (user, 2026-09-26: "the dollar values
        // should be aligned").
        TokenRowLabel(symbol: position.symbol,
                      line: line,
                      lineInk: HoldingsCheckStore.shared.mismatched(position) ? DS.attentionInk : DS.textSecondary,
                      figure: WalletValue.exactMoney(position.usd),
                      under: under?.text,
                      underInk: under?.ink ?? DS.textTertiary)
        // Holdings' pitch, no air of its own.
        .frame(minHeight: twoLine ? DSFeed.headHeight : WalletCardStyle.ledgerHead)
    }
}

/// **EVERY TOKEN** — what Holdings' more row opens: by worth, dust
/// under a dollar folded into one row at the end, and a search field at the
/// foot once there are more than twenty. A row opens the token as the room's
/// row does, after this tray has closed (one sheet at a time).
struct WalletTokensSheet: View {
    let positions: [WalletPortfolio.Position]
    let total: Double
    let moves: [String: Double]
    /// The tokens you hid (`HiddenTokens`): out of the list and the total,
    /// named in one row at the foot that brings each back.
    var hidden: [WalletPortfolio.HiddenItem] = []
    let onOpen: (WalletPortfolio.Position) -> Void
    /// Hide (true) or show (false) a token or one contract of it, from a
    /// row's long press.
    var onHide: ((HiddenTokens.Target, Bool) -> Void)? = nil
    /// Send or Swap from a row's long press: Move with that token, raised
    /// once this tray has gone. Raised over it, Move could not rise, and
    /// rose late when the tray closed with its token already lost, on the
    /// menu instead (user, 2026-11-21: "walk all the move paths").
    var onMove: ((MoveSentence.Draft) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    /// What the tray was closed for, done as it leaves (one sheet at a time):
    /// a token to open, or Move to raise.
    @State private var opening: WalletPortfolio.Position?
    @State private var moving: MoveSentence.Draft?
    @State private var query = ""
    @State private var dustOpen = false
    @FocusState private var fieldFocused: Bool

    static let dustFloor = 1.0
    static let searchFrom = 20

    private var ordered: [WalletPortfolio.Position] {
        positions.sorted { $0.usd == $1.usd ? $0.symbol < $1.symbol : $0.usd > $1.usd }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        DSTray(title: String(localized: "\(positions.count) tokens"), height: 640, detents: [.large], scrollsItself: true) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if trimmed.isEmpty {
                        let dust = ordered.filter { $0.usd < Self.dustFloor }
                        ForEach(ordered.filter { $0.usd >= Self.dustFloor }) { row($0) }
                        if !dust.isEmpty {
                            if dustOpen {
                                ForEach(dust) { row($0) }
                            } else {
                                dustRow(dust)
                            }
                        }
                    } else {
                        let found = ordered.filter { $0.symbol.localizedCaseInsensitiveContains(trimmed) }
                        ForEach(found) { row($0) }
                    }
                    if !hidden.isEmpty, onHide != nil { hiddenRow }
                }
                .padding(.bottom, positions.count > Self.searchFrom ? 96 : DS.Space.s4)
            }
            .scrollDismissesKeyboard(.interactively)
            .dsFindField {
                if positions.count > Self.searchFrom {
                    DSTraySearchField(placeholder: String(localized: "Search \(positions.count) tokens"),
                                      text: $query, focus: $fieldFocused) { EmptyView() }
                        // The field brings its own margin, the tray's.
                        .padding(.horizontal, -DS.Space.s4)
                }
            }
        }
        .onDisappear {
            if let position = opening {
                opening = nil
                onOpen(position)
            } else if let draft = moving {
                moving = nil
                onMove?(draft)
            }
        }
    }

    private func row(_ position: WalletPortfolio.Position) -> some View {
        Button {
            DSHaptic.selection()
            opening = position
            dismiss()
        } label: {
            WalletTokenRowLabel(position: position, total: total,
                                move: moves[HoldingMoves.key(position.symbol)])
                .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .contextMenu {
            // Out of the list and the total (user: "when i open tokens i
            // should be able to long press and hide tokens").
            if let onHide {
                TokenHideMenu(position: position, onHide: onHide,
                              onMove: onMove == nil ? nil : { (draft: MoveSentence.Draft) in
                                  moving = draft
                                  dismiss()
                              })
            }
        }
        .padding(.horizontal, DS.Space.s4)
    }

    /// "Hidden · 3", what they are worth and that the total leaves them out;
    /// its menu brings each back.
    private var hiddenRow: some View {
        Menu {
            ForEach(hidden) { item in
                Button {
                    onHide?(item.target, false)
                } label: {
                    if let place = item.place {
                        Label(String(localized: "Show \(item.symbol) on \(place)"), systemImage: "eye")
                    } else {
                        Label(String(localized: "Show \(item.symbol)"), systemImage: "eye")
                    }
                }
            }
        } label: {
            HStack(spacing: DS.Space.s3) {
                Image(systemName: "eye.slash")
                    .dsGlyph(.body, weight: .medium)
                    .foregroundStyle(DS.textSecondary)
                    .frame(width: DS.Face.list, height: DS.Face.list)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Hidden · \(hidden.count)"))
                        .dsText(.body20).foregroundStyle(DS.textPrimary)
                    Text(String(localized: "\(WalletValue.money(hidden.reduce(0) { $0 + $1.usd })), not in the total"))
                        .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                }
                Spacer(minLength: DS.Space.s2)
            }
            // The Tokens rows' one pitch, as the dust row's.
            .walletRowPitch()
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .padding(.horizontal, DS.Space.s4)
    }

    /// "Under $1 · 19 tokens", opening them in place.
    private func dustRow(_ dust: [WalletPortfolio.Position]) -> some View {
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { dustOpen = true }
        } label: {
            HStack(spacing: DS.Space.s3) {
                ZStack {
                    Circle().fill(DS.fillFaint)
                    Text(verbatim: "+\(dust.count)")
                        .dsText(.label15)
                        .foregroundStyle(DS.textSecondary)
                        .monospacedDigit()
                }
                .frame(width: DS.Face.list, height: DS.Face.list)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Under $1")
                        .dsText(.body20).foregroundStyle(DS.textPrimary)
                    Text(dust.count == 1 ? String(localized: "1 token")
                                         : String(localized: "\(dust.count) tokens"))
                        .dsText(.subhead15).foregroundStyle(DS.textTertiary)
                }
                Spacer(minLength: DS.Space.s2)
                Text(WalletValue.money(dust.reduce(0) { $0 + $1.usd }))
                    .dsText(.price20).foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
            }
            .walletRowPitch()
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .padding(.horizontal, DS.Space.s4)
    }
}

/// A token's Hide, from a long press: the Tokens list's rows and
/// Holdings' own. A row made of one source hides by its symbol, as before. A
/// row made of more (a spam token wearing the real one's symbol, or a wallet
/// beside an exchange) lists each contract with its place and worth, so the
/// spam goes and the real money stays, and "Every <symbol>" hides them all.
/// A holding's long press: Send and Swap where it is your own account's,
/// then Hide.
struct TokenHideMenu: View {
    let position: WalletPortfolio.Position
    let onHide: (HiddenTokens.Target, Bool) -> Void
    /// Where Move is raised from, when the row stands in a sheet that must
    /// close first (the Tokens tray); nil raises it here, over a page.
    var onMove: ((MoveSentence.Draft) -> Void)? = nil
    @Environment(ShellChrome.self) private var chrome

    /// Contracts, plus one for any exchange, bank or app holding the symbol.
    static func sources(_ position: WalletPortfolio.Position) -> Int {
        position.contracts.count + (position.holders.contains { WalletPortfolio.isVenue($0.address) } ? 1 : 0)
    }

    var body: some View {
        // Opened in Move with the token picked on the network you hold most
        // of it on, the amount yours to type; nothing for a holding Move
        // cannot spend (a watched wallet, an exchange, an app).
        let account = YourAccountDemo.shownAddress
        if let send = MoveSentence.holdingDraft(.send, symbol: position.symbol, parts: position.parts, account: account) {
            Button { move(send) } label: { Label(String(localized: "Send \(position.symbol)"), systemImage: "arrow.up.right") }
        }
        if let swap = MoveSentence.holdingDraft(.swap, symbol: position.symbol, parts: position.parts, account: account) {
            Button { move(swap) } label: { Label(String(localized: "Swap \(position.symbol)"), systemImage: "arrow.left.arrow.right") }
        }
        if let hide = MoveSentence.anyPrivateDraft(symbol: position.symbol, parts: position.parts, account: account) {
            Button { move(hide) } label: { Label(String(localized: "Make private"), systemImage: "eye.slash") }
        }
        // Earn, opened with this token picked, where a place pays on it.
        if let from = MoveSentence.holdingDraft(.send, symbol: position.symbol, parts: position.parts, account: account),
           let earn = MoveSentence.earnDraft(position.symbol, near: from.network) {
            Button { move(earn) } label: { Label(MoveMenu.Verb.earn.label, systemImage: MoveMenu.Verb.earn.glyph) }
        }
        hide
    }

    private func move(_ draft: MoveSentence.Draft) {
        if let onMove { onMove(draft); return }
        chrome.moveDraft = draft
        chrome.moveTray = true
    }

    @ViewBuilder private var hide: some View {
        if Self.sources(position) > 1 {
            Menu {
                ForEach(position.contracts, id: \.key) { contract in
                    Button {
                        onHide(.contract(contract.key), true)
                    } label: {
                        Text(verbatim: line(contract))
                    }
                }
                Button {
                    onHide(.symbol(position.symbol), true)
                } label: {
                    Text("Every \(position.symbol)")
                }
            } label: {
                Label(String(localized: "Hide \(position.symbol)"), systemImage: "eye.slash")
            }
        } else {
            Button {
                onHide(.symbol(position.symbol), true)
            } label: {
                Label(String(localized: "Hide \(position.symbol)"), systemImage: "eye.slash")
            }
        }
    }

    /// "Base · ...e07a · $512", the worth left out under Hide balances.
    private func line(_ contract: (key: String, usd: Double)) -> String {
        let place = HiddenTokens.place(contract.key)
        return BalancePrivacy.shared.withheld ? place : "\(place) · \(WalletValue.money(contract.usd))"
    }
}

