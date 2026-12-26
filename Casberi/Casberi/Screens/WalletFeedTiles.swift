import SwiftUI

extension EnvironmentValues {
    /// This Wallet row stands inside a place open on Home's holdings card,
    /// under its name: its fact goes on a second line.
    @Entry var walletNested = false
}

/// The Wallet feed's head tiles (2026-07-20, the surface split): the reads
/// that used to be scattered across the manage screen and each wallet's detail
/// page, gathered where you actually look at them.
///
/// FLAT BY LAW, not by preference. These sit at the head of an eager screen,
/// and §gotchas' render-depth lesson (paid three times: 2026-07-10/13/15) says
/// anything there draws in one shallow body — never through the generic
/// `Widget`/`Row` path. Each tile below is a plain VStack of Text; no erasure,
/// no mount, no per-row environment.
///
/// Colour follows the ruling that came out of the mockups: hue belongs to
/// identity and alarm, never chrome. The balance's green is a REAL delta
/// (`TokenChartStyle.accent` already refuses to colour a flat change), the
/// warning glyph is the one `DS.attention` mark, and nothing else is tinted.

/// **THE WALLET'S ONE ROW PITCH (user: "the spacing of text is
/// different on each screen in wallet").** Every list row on every Wallet
/// page — Home's doors, Your account's keys, Following's accounts, a threat,
/// a grant, a position, a token, a place — stands in one anatomy:
///
///     title     `body20`, its line `subhead15`, 2pt apart
///     head      `DSFeed.headHeight` (44) at least, the lead centred in it
///     air       `FeedScreen.rowAir` (4) above and below — a 52pt pitch
///     insets    `DSRoomChassis.rowInset` both sides
///
/// Before this the pages drew four pitches: a push row with no floor (30pt
/// with no line, 47 with one), the feed row's 52, a hand-drawn row's 55
/// (8pt padding, a 1pt gap) and Your account's 68 (a 60pt frame plus air),
/// and the groups inside one list row ended 15pt from the edge where every
/// other row ended 27. Read across screens that is the text column jogging
/// and the rhythm changing page to page, three fixes deep. A constant every
/// row must name is the fix a prose ruling never was (learned once already).
///
/// `rowInsets` is a list row of its own; `stackInsets` is a list row holding a
/// `VStack` of rows that each wear `walletRowPitch()`. `fill` and `pad` are
/// the balance card's, unchanged.
enum WalletCardStyle {
    static let fill = 0.82
    static let pad = DS.Space.s4
    /// **THE LEDGER'S HEAD.** Holdings and its Tokens list are
    /// read down, to compare, so a one-line row there stands 32pt with the
    /// list's air above and below: a 40pt pitch, against the 52 of a row
    /// you read on its own. The 30pt mark still fits.
    static let ledgerHead: CGFloat = DSFeed.ledgerHead
    /// A row of its own in the List: the air above and below is the row's.
    static var rowInsets: EdgeInsets {
        EdgeInsets(top: FeedScreen.rowAir, leading: DSRoomChassis.rowInset,
                   bottom: FeedScreen.rowAir, trailing: DSRoomChassis.rowInset)
    }
    /// A stack of rows in one List row: each row carries its own air.
    static var stackInsets: EdgeInsets {
        EdgeInsets(top: 0, leading: DSRoomChassis.rowInset, bottom: 0, trailing: DSRoomChassis.rowInset)
    }
}

extension View {
    /// A Wallet list row of its own: the one insets, bare, no
    /// separator. The row inside is a template (`DSPushRow`, `DSFeedRow`,
    /// `DSMoreRow`, `DSToggleRow`) and already holds the 44pt head.
    func walletListRow() -> some View {
        listRowInsets(WalletCardStyle.rowInsets)
            .feedRowBackground()
            .listRowSeparator(.hidden)
    }

    /// A Wallet list row holding a stack of rows that each wear
    /// `walletRowPitch()`.
    func walletStackRow() -> some View {
        self.listRowInsets(WalletCardStyle.stackInsets)
            .feedRowBackground()
            .listRowSeparator(.hidden)
    }

    /// A page's opening bubble where it is the list's first row: at the
    /// height the box's own stands, no row's air over it.
    func walletOpeningRow() -> some View {
        self.dsOpeningEdge()
            // A page with no box keeps the chrome's row over this one, which
            // stood it 4pt under every boxed page's opening (2026-12-15).
            .padding(.top, -DS.Space.s1)
            .walletStackRow()
    }

    /// What stands in a head's group, as its own row: the bubbles' edge and
    /// the group's one gap over it. Nothing under it: what follows owns the
    /// air over itself, a list this same gap and a named section its larger.
    func walletRepliesRow() -> some View {
        self.dsOpeningEdge()
            .padding(.top, DSRoomChassis.leadGap)
            .walletStackRow()
    }

    /// A hand-drawn row's height inside a stack: the feed row's
    /// head, then the list's air above and below. Applied INSIDE a `Button`'s
    /// label, so the air is part of the hit.
    func walletRowPitch() -> some View {
        modifier(WalletRowPitch())
    }

}

/// The row's air: `rowAir`, or twice it on a larger Wallet page (owner,
/// 2026-12-10: "make the rows in transactions larger too more airy … look
/// how it is on home").
struct WalletRowPitch: ViewModifier {
    @Environment(\.dsAiryRows) private var larger
    func body(content: Content) -> some View {
        // **ONE PITCH, ONE LINE OR TWO (owner, 2026-12-10: "apply the
        // spacing rhythm to every wallet page").** The larger air was padded
        // AROUND the row, so a two-line row (Permissions, Round-ups) stood
        // 72pt against the 54 of Transactions and Fees. It is room the row
        // grows INTO now: a name alone and a name over its line end at the
        // same pitch.
        // A two-line feed row's own height (owner, 2026-12-15): Positions and
        // Permissions stood 60 against the 52 of Fees and Subscriptions.
        let extra: CGFloat = larger ? 12 : 0
        content.frame(minHeight: DSFeed.headHeight + extra)
            .padding(.vertical, FeedScreen.rowAir)
    }
}

// `WalletTile` (the caption-plus-chevron tile shell) retired here 2026-07-25
// — its only two users were the Aave and Morpho cards, and the
// whole point of the pass is that those reads are ROWS, not tiles. The room's
// shared anatomy now lives in `WalletRow.swift`.

/// LENDING — Aave, Spark and Morpho, in ONE card as rows (
/// 2026-07-25; Spark joined 2026-07-30).
///
/// They used to be two full cards, each with its own caption ("DeFi · Aave on
/// Base") and its own three-stat layout — the clearest case in the room of a
/// component picking its container. Aave and Morpho were never two subjects;
/// they're two providers of one subject, and a wallet that uses both got two
/// identical parcels arguing for the same attention as the balance above them.
/// Spark rides `WalletDeFi.positions` beside Aave (same type, a `protocolName`
/// field distinguishes them) rather than a third full card for the same
/// reason.
///
/// The stats survive, re-ranked. What a lending position is actually asking
/// you is "how much, and is it safe" — so the money leads on the trailing edge
/// and the health factor rides the subline where it can be read as a sentence
/// ("Health 1.82 · Base"). Collateral moves behind the row rather than
/// disappearing: it's the denominator of the health factor, which is already
/// stated, so printing it a second time was the stat that earned its seat
/// least.
///
/// Still no chevron on any row — acting on a position happens on Aave, Spark
/// or Morpho, never in here, and a chevron promises a page that doesn't
/// exist. The card renders only when at least one provider has something to
/// say.
struct WalletLendingCard: View {
    /// Both Aave and Spark positions — `protocolName` tells them apart.
    let aave: [WalletDeFi.Position]
    let morpho: MorphoDeFi.Book
    /// How far each borrowing protocol's closest position can fall before
    /// liquidation, by protocol name ("can fall 24%"): Risk's
    /// sentence, on the row it is about, now that Risk is not a tile.
    var falls: [String: String] = [:]
    /// The health line a borrow notifies under (`DeFiRisk.alertLine`), offered from a borrowing row's long press.
    var lineMenu: (() -> AnyView)? = nil

    /// The shared liquidation margin, borrowed by every row: under this a
    /// position is worth worrying about, and the mark goes `DS.attention`
    /// while the subline says "at risk" in words — orange alone means
    /// nothing to anyone who doesn't know where the margin sits (the
    /// 2026-07-21 ruling, kept).
    static let riskMargin: Double = 1.5

    var body: some View {
        if !aave.isEmpty || !morpho.isEmpty {
            // The group's name is the room's `DSGroupHeader`; the
            // second headline ("1 position near its floor") is gone — the one
            // row that needs you says so in amber.
            // **CLOSEST TO LIQUIDATION FIRST**, the order Risk's
            // rows kept; a protocol with no debt follows, in the given order.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rowOrder, id: \.self) { name in
                    switch name {
                    case "Aave":  aaveRow
                    case "Spark": sparkRow
                    default:      morphoRow
                    }
                }
            }
        }
    }

    /// The rows that draw, the lowest health first; no debt (nil) last.
    private var rowOrder: [String] {
        var rows: [(String, Double?)] = []
        if !aavePositions.isEmpty { rows.append(("Aave", aavePositions.compactMap(\.healthFactor).min())) }
        if !sparkPositions.isEmpty { rows.append(("Spark", sparkPositions.compactMap(\.healthFactor).min())) }
        if !morpho.isEmpty { rows.append(("Morpho", morphoHealth)) }
        return rows.enumerated().sorted { a, b in
            switch (a.element.1, b.element.1) {
            case let (x?, y?): return x == y ? a.offset < b.offset : x < y
            case (_?, nil):    return true
            case (nil, _?):    return false
            case (nil, nil):   return a.offset < b.offset
            }
        }.map(\.element.0)
    }

    /// A borrowing row's long press: the health line it notifies under.
    @ViewBuilder
    private func withLineMenu<V: View>(_ row: V, borrowing: Bool) -> some View {
        if borrowing, let lineMenu {
            row.contextMenu { lineMenu() }
        } else {
            row
        }
    }

    // MARK: - Aave / Spark (same shape, one row each, filtered by protocol)

    private var aavePositions: [WalletDeFi.Position] { aave.filter { $0.protocolName == "Aave" } }
    private var sparkPositions: [WalletDeFi.Position] { aave.filter { $0.protocolName == "Spark" } }

    private func lendingRow(_ positions: [WalletDeFi.Position], title: String) -> some View {
        let collateral = positions.reduce(0) { $0 + $1.totalCollateralUSD }
        let debt = positions.reduce(0) { $0 + $1.totalDebtUSD }
        // The riskiest health factor across positions — nil when nothing is
        // borrowed anywhere (the protocol's no-debt sentinel), which is not
        // a zero.
        let health = positions.compactMap(\.healthFactor).min()
        let atRisk = (health ?? .infinity) < Self.riskMargin
        let borrowing = debt > 0
        // The protocol's own mark — Aave ships one, Spark doesn't, and the
        // fallback says so honestly rather than inventing artwork.
        return withLineMenu(
            WalletRow(mark: .asset(title, tint: atRisk ? DS.attention : DS.brandInk),
                      title: title,
                      subtitleText: Self.line(borrowing: borrowing, health: health, atRisk: atRisk,
                                              fall: borrowing ? falls[title] : nil)) {
                WalletRowValue(value: WalletValue.exactMoney(borrowing ? debt : collateral))
            },
            borrowing: borrowing)
    }

    private var aaveRow: some View {
        lendingRow(aavePositions, title: "Aave")
    }

    private var sparkRow: some View {
        lendingRow(sparkPositions, title: "Spark")
    }

    // MARK: - Morpho

    /// Vault deposits + market-side lending, the earn total.
    private var morphoDeposits: Double {
        morpho.vaults.reduce(0) { $0 + $1.usd }
            + morpho.positions.reduce(0) { $0 + $1.supplyUSD }
    }
    private var morphoDebt: Double { morpho.positions.reduce(0) { $0 + $1.borrowUSD } }
    /// The riskiest market — Morpho markets are isolated, so the worst one is
    /// the one that liquidates first; nil when nothing is borrowed.
    private var morphoHealth: Double? { morpho.positions.compactMap(\.healthFactor).min() }
    private var morphoRow: some View {
        let atRisk = (morphoHealth ?? .infinity) < Self.riskMargin
        let borrowing = morphoDebt > 0
        // Morpho's two faces differ in one word: borrowing says how far it
        // can fall, earning says it earns (one fact a row).
        let subtitle = borrowing
            ? Self.line(borrowing: true, health: morphoHealth, atRisk: atRisk, fall: falls["Morpho"])
            : Text("Earning").foregroundStyle(DS.textTertiary)
        return withLineMenu(
            WalletRow(mark: .asset("Morpho", tint: atRisk ? DS.attention : DS.brandInk),
                      title: "Morpho", subtitleText: subtitle) {
                WalletRowValue(value: WalletValue.exactMoney(borrowing ? morphoDebt : morphoDeposits))
            },
            borrowing: borrowing)
    }

    // MARK: - Sublines

    /// **ONE FACT A ROW (user: "don't need the subtext").** A
    /// borrow says how far it can fall ("can fall 24%", the distance that can
    /// act), its health where that is not known, amber only at risk; a supply
    /// says so. The chain, the trend and the health number went: the
    /// figure on the right is the debt, and the sheet carries the rest.
    private static func line(borrowing: Bool, health: Double?, atRisk: Bool, fall: String?) -> Text {
        guard borrowing else { return Text("Supplied").foregroundStyle(DS.textTertiary) }
        // Amber, as Holdings' door to this row says it (2026-12-15).
        let ink = atRisk ? DS.attentionInk : DS.textTertiary
        // "Borrowed" first (2026-12-15): the figure beside it is owed, and
        // under "In positions" it read as money you have.
        if let fall {
            return Text("Borrowed · ").foregroundStyle(DS.textTertiary) + Text(fall).foregroundStyle(ink)
        }
        if let health {
            return Text(String(localized: "Health \(WalletIngest.format(health))")).foregroundStyle(ink)
        }
        return Text("Borrowed").foregroundStyle(DS.textTertiary)
    }
}

