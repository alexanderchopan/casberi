import SwiftUI

/// WHAT SOMEONE ELSE CAN STILL MOVE — the wallet room's approvals card
/// (2026-08-03, ruled from `design/wallet-viz/approval-exposure-mocks.html`).
///
/// The room has listed approvals already, as rows in the stream and as a
/// tray line counting them. This is the first surface that ORDERS them, by the
/// only measure that orders them honestly: what each spender can move right
/// now (`WalletApprovalExposure`). A count says four things are true; this says
/// which one to look at.
///
/// ## The form, and what survived the rulings
///
/// Uber's receipt anatomy, ruled in over Cash App's and Apple's: a heavy
/// two-line headline that states the whole finding as a sentence, rows ranked
/// by money, and ONE full-width action. Three things were then ruled OUT of
/// the mock in review and are not to be reinstated without a new ruling:
///
/// - **No coloured rail down the side of each row** (user: "it is too AI"). It
///   was also redundant — the state word sat two millimetres away.
/// - **No hue on the amounts, and no green/red anywhere.** Nothing here is a
///   gain or a loss; it's a reading.
/// - **One hue on the whole card**, and it is YELLOW (user ruling): the card's
///   own name, and the word `Unlimited`. Everything else is the text ramp.
///
/// ## Why unlimited is the one thing worth marking
///
/// It's the only fact on a row that changes what you'd do about it. A capped
/// grant can only ever reach its cap; an unlimited one reaches whatever you
/// hold, today and every day after, including tokens you haven't bought yet.
/// The chip is deliberately NOT an alarm colour — an unlimited approval to
/// Uniswap is ordinary, nearly every wallet with history has several, and a
/// card that painted them all red would be ignored inside a week (and would
/// leave nothing louder for the day something is genuinely wrong).
///
/// ## Not black
///
/// The mock's card is pure black, which is Uber's field and not this app's.
/// The card uses the room's own surface like every sibling — a card that
/// hard-coded black would be unreadable in light mode, which is the exact bug
/// the cover's white ink shipped as once already. What was chosen here is the
/// ANATOMY; the theme still owns the page.
///
/// FLAT BY LAW like its neighbours — a plain VStack, no generic `Widget`/`Row`
/// mount (the render-depth lesson, paid three times).
///
/// Liveness: this view stores no `Thing` at all, only value types out of
/// `WalletApprovalExposure`, so corollary 5 has nothing to guard here. The
/// `Thing` lookup happens at the tap, in the section that owns the sheet.
struct WalletApprovalExposureCard: View {
    let exposure: WalletApprovalExposure
    /// **FIVE ROWS, THEN ONE DOOR.** `cap` holds the list to that
    /// many until `open`; the door under the rows (`DSMoreRow`) calls `more`.
    /// Nil draws every grant, for a caller with no fold.
    var cap: Int? = nil
    var open = false
    var more: (() -> Void)? = nil
    /// Opens a grant's own prepare card (live allowance, revoke calldata, fee
    /// quote, Revoke.cash door). Reads and previews only.
    /// **REVOKE IN THE APP.** The grants your own account can take
    /// back here, by thing; `revoke` takes one;
    /// every one at once is a reply under the list (`walletApprovalReplies`). While
    /// one runs, `revoking` names the grants in flight and the stage's word
    /// they wear; every other Revoke waits.
    var revocable: Set<UUID> = []
    var revoking: (ids: Set<UUID>, word: String)? = nil
    var revoke: ((WalletApprovalExposure.Grant) -> Void)? = nil
    var onOpen: (WalletApprovalExposure.Grant) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The card's one hue (user ruling, 2026-08-03). `#ffd60a` already exists
    /// in the tree as `KindGlyph`'s note yellow rather than being a new colour
    /// in the system, and it is NOT `DS.attention` (#ff9f0a): that orange was
    /// tried first and read as an alarm on a state that isn't one.
    ///
    /// Fixed rather than adaptive because it always carries black text on
    /// itself — the chip is a filled block in both themes, and the pair
    /// measures far past the 4.5:1 bar either way.
    var body: some View {
        if !exposure.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                // Enumerated for the entrance stagger only (2026-08-03). `exposure.all` is already ranked by what's at stake,
                // so the grant worth revoking first is also the row that lands
                // first — the treemap's largest-first rule, and the exact
                // instruction the subhead above gives ("Start at the top").
                let all = exposure.all
                let folded = cap.map { all.count > $0 } ?? false
                let shown = (folded && !open) ? Array(all.prefix(cap ?? all.count)) : all
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, grant in
                    row(grant)
                        .chartArrival(index: index, reduceMotion: reduceMotion)
                }
                if folded, let more {
                    DSMoreRow(title: open ? Text("Show fewer")
                                          : Text(verbatim: String(localized: "See all \(all.count)")),
                              opens: !open, action: more)
                }
            }
        }
    }

    /// One grant. The whole row is the tap target — a row is a read with ONE
    /// gesture (ruling 2026-07-16), and it carries no presentation of its own
    /// (the half-open-then-close lesson, 2026-07-28).
    /// **ONE ROW, THE WALLET LIST'S ANATOMY.** Mark, name, one
    /// line — the grant's word, red only when it has no limit, then the token
    /// — and the amount at stake trailing. The row is its own door
    /// (no chevron); the delegations above have none. An unpriced grant
    /// states no amount at all; the note under the list says why it is not
    /// in the total.
    private func row(_ grant: WalletApprovalExposure.Grant) -> some View {
        Button {
            DSHaptic.selection()
            onOpen(grant)
        } label: {
            HStack(spacing: DS.Space.s3) {
                AssetMark(name: grant.spender, size: DS.Face.list)
                // On the name's line, as every list's figure (`WalletRow`).
                HStack(alignment: .firstTextBaseline, spacing: DS.Space.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(grant.spender)
                        .dsText(.body20)
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    line(grant)
                        .dsText(.subhead15)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: DS.Space.s2)
                if let usd = grant.usd {
                    Text(WalletValue.exactMoney(usd))
                        .dsText(.price20)
                        .foregroundStyle(DS.textPrimary)
                        .monospacedDigit()
                }
                if revocable.contains(grant.thingID), let revoke {
                    revokeWord(grant, revoke)
                }
                }
            }
            .walletRowPitch()
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
    }

    /// The verb at the row's trailing edge, in the pick's ink; in flight it
    /// wears the stage's word and every other one waits.
    private func revokeWord(_ grant: WalletApprovalExposure.Grant,
                            _ revoke: @escaping (WalletApprovalExposure.Grant) -> Void) -> some View {
        let inFlight = revoking?.ids.contains(grant.thingID) == true
        return Button {
            DSHaptic.selection()
            revoke(grant)
        } label: {
            Text(verbatim: inFlight ? revoking?.word ?? "" : String(localized: "Revoke"))
                .dsText(.body20)
                .foregroundStyle(revoking == nil ? DS.pickInk : DS.textTertiary)
                .lineLimit(1)
                .fixedSize()
                // A finger's height to press, the word's own to lay out.
                .padding(.vertical, DS.Space.s3)
                .contentShape(Rectangle())
                .padding(.vertical, -DS.Space.s3)
        }
        .buttonStyle(RowPress())
        .disabled(revoking != nil)
        .layoutPriority(1)
        .accessibilityLabel(Text("Revoke \(grant.spender)'s access"))
    }

    /// "No limit · USDC", "Capped · USDT", "All Field Notes", "#4021 · Field Notes".
    private func line(_ grant: WalletApprovalExposure.Grant) -> Text {
        if let number = grant.tokenNumber {
            return Text(verbatim: number).foregroundStyle(DS.textSecondary)
                + Text(" · \(grant.symbol)").foregroundStyle(DS.textTertiary)
        }
        if grant.forAll {
            return Text(String(localized: "All")).foregroundStyle(DS.attentionInk)
                + Text(" \(grant.symbol)").foregroundStyle(DS.textTertiary)
        }
        if grant.unlimited {
            return Text(String(localized: "No limit")).foregroundStyle(DS.attentionInk)
                + Text(" · \(grant.symbol)").foregroundStyle(DS.textTertiary)
        }
        return Text(String(localized: "Capped · \(grant.symbol)")).foregroundStyle(DS.textTertiary)
    }

}

enum WalletApprovalAge {
    static func text(_ date: Date, now: Date = .now) -> String {
        let days = Calendar.current.dateComponents([.day], from: date, to: now).day ?? 0
        if days <= 0 { return String(localized: "today") }
        if days == 1 { return String(localized: "yesterday") }
        if days < 14 { return String(localized: "\(days) days ago") }
        return monthYear.string(from: date)
    }

    /// ONE formatter, not one per call (PERF): this is read from the
    /// card's own `detail(_:)`, so it ran per approval per render.
    /// Thread-safe for formatting since iOS 7, never mutated after this.
    private static let monthYear: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMM y")
        return f
    }()
}
