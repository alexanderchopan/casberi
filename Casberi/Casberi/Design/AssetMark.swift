import SwiftUI

/// A small identity mark for a token or a counterparty — the real brand asset
/// where the app bundles one, an honestly-neutral monogram where it doesn't
/// (2026-08-01, user ruling: "reuse BridgeIcon where the name is a known app").
///
/// The rule is `TokenIcon`'s, kept deliberately (and was `TokenHue`'s too,
/// for color, before that file's 2026-08-10 retirement in favor of the
/// neutral ink ramp every treemap now shares): a name OUTSIDE the known set
/// gets no invented artwork and no invented colour. A
/// hashed hue would look exactly as confident as a real one while meaning
/// nothing — so an unknown counterparty wears the neutral fill every other
/// unnamed thing in this app wears, and half a row of real logos beside half a
/// row of neutral discs is the honest picture of what we actually know.
///
/// **Three rungs since prd §931** (user, 2026-09-26: *"we aren't fetching all
/// the icons and we have access to them"*, reversing the 2026-08-01 "nothing
/// here fetches"): the bundled mark first — offline, shipped, never wrong —
/// then the picture the holdings read itself named (`TokenIconBook`, Zerion's
/// `icon.url`, one declared host, no request made to LEARN it), then the
/// monogram. The 08-01 refusal was about per-row requests to a new host on a
/// scroll; what changed is that the URL now rides a read the wallet already
/// pays for, and the picture goes through `RemoteImageLoader`'s cache like
/// every avatar in the feed. The demo reaches nothing, so the demo draws
/// the first and last rungs only.
struct AssetMark: View {
    /// A token symbol ("ETH", "USDC") or a counterparty/protocol name
    /// ("Coinbase", "Aave").
    let name: String
    var size: CGFloat = 20
    /// Colours the MONOGRAM branch only — a real brand mark is the brand's own
    /// colours and never gets re-tinted. nil keeps the neutral disc.
    var tint: Color? = nil
    /// A small filled dot on the trailing edge, for a row whose mark used to
    /// carry its state in its tint (`WalletLendingCard`'s at-risk orange).
    /// Real artwork can't be tinted without lying about the brand, so the
    /// state moves to a badge — `WalletRow`'s own flagged-badge grammar.
    var badge: Color? = nil

    /// Whether a real brand asset exists for this name. `BridgeIcon` already
    /// resolves and falls back on its own; this is asked separately so the
    /// caller can pick the NEUTRAL branch deliberately rather than get
    /// `BridgeIcon`'s app-shaped glyph fallback, which reads as "this is an
    /// app we know" for a name we don't.
    /// Cash a bank or Wise holds, by its currency code.
    static let cashSign: [String: String] = ["USD": "$", "EUR": "€", "GBP": "£", "JPY": "¥",
                                             "CAD": "$", "AUD": "$", "SGD": "$"]

    static func hasAsset(_ name: String) -> Bool {
        BrandMark.image(for: name) != nil
    }

    /// One or two letters — enough to tell two lanes apart, never enough to
    /// pretend to be a logo.
    private var monogram: String {
        let cleaned = name.trimmingCharacters(in: .whitespaces)
        guard !cleaned.isEmpty else { return "?" }
        // A multi-word counterparty takes its initials ("Cold Wallet" → CW);
        // a single word takes its first two ("Rent" → Re), which reads better
        // than one lonely capital at this size.
        let words = cleaned.split(separator: " ")
        if words.count >= 2 {
            return words.prefix(2).compactMap { $0.first }.map(String.init)
                .joined().uppercased()
        }
        return String(cleaned.prefix(2)).uppercased()
    }

    /// The book's picture for this name — nil in the demo (it reaches
    /// nothing) and for every name the holdings read never named.
    private var remoteURL: String? {
        if DemoMode.isActive { return nil }
        return TokenIconBook.url(for: name)
    }

    /// **A PAIR IS ITS TWO MARKS (prd §1992):** "TAC/cETH", a liquidity
    /// pool, draws TAC's mark and ETH's, overlapping; Tacit's private "c"
    /// tokens take their underlying's mark (cETH is ETH, cBTC is BTC).
    static func pairSides(_ name: String) -> (String, String)? {
        let sides = name.split(separator: "/").map(String.init)
        guard sides.count == 2, sides.allSatisfy({ !$0.isEmpty }) else { return nil }
        let plain: (String) -> String = { s in
            s.count > 1 && s.first == "c" && s.dropFirst().allSatisfy(\.isUppercase) ? String(s.dropFirst()) : s
        }
        return (plain(sides[0]), plain(sides[1]))
    }

    var body: some View {
        Group {
            if let (a, b) = Self.pairSides(name) {
                ZStack(alignment: .topLeading) {
                    AssetMark(name: a, size: size * 0.66, tint: tint)
                    AssetMark(name: b, size: size * 0.66, tint: tint)
                        .offset(x: size * 0.34, y: size * 0.34)
                }
                .frame(width: size, height: size, alignment: .topLeading)
            } else if name.uppercased() == "WETH" {
                // **WRAPPED IS ETH, WRAPPED (owner, 2026-12-16):** its own
                // picture is ETH's again, so the two stood one over the other
                // as one token twice. ETH's mark inside a grey disc.
                Circle()
                    .fill(DS.fillStrong)
                    .frame(width: size, height: size)
                    .overlay(AssetMark(name: "ETH", size: size * 0.64))
            } else if let ui = BrandMark.image(for: name) {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else if let sign = Self.cashSign[name.uppercased()] {
                // Cash is its currency's sign on green, USDC's mark in money's
                // hue (user, 2026-11-02: "a green dollar sign like usdc but
                // green"), never "US" as a monogram.
                Circle()
                    .fill(DS.confirm)
                    .frame(width: size, height: size)
                    .overlay(
                        Text(verbatim: sign)
                            .font(.custom(DSFont.semibold, fixedSize: size * 0.56))
                            .foregroundStyle(.white)
                    )
            } else if let remoteURL {
                RemoteAssetMark(urlString: remoteURL, size: size, monogram: monogram,
                                tint: tint)
            } else {
                Circle()
                    .fill(tint.map { $0.opacity(0.16) } ?? DS.fillStrong)
                    .frame(width: size, height: size)
                    .overlay(
                        Text(monogram)
                            .font(.custom(DSFont.semibold, fixedSize: size * 0.40))
                            .foregroundStyle(tint ?? DS.textSecondary)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                    )
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let badge {
                Circle()
                    .fill(badge)
                    .frame(width: size * 0.3, height: size * 0.3)
                    // The page showing through, not a stroke — a hairline by
                    // another name is still a hairline.
                    .overlay(Circle().stroke(DS.page, lineWidth: size * 0.06))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The book's picture, arriving over the monogram (prd §931): the monogram
/// draws at once, the picture crossfades in when the loader answers, and a
/// dead or failed URL leaves the monogram standing — never a blank disc.
struct RemoteAssetMark: View {
    let urlString: String
    let size: CGFloat
    let monogram: String
    var tint: Color?
    /// A disc under a picture drawn on a clear ground (prd §1929): Arc's
    /// black mark vanished on the dark list.
    var backing: Color?
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.map { $0.opacity(0.16) } ?? DS.fillStrong)
                .overlay(
                    Text(monogram)
                        .font(.custom(DSFont.semibold, fixedSize: size * 0.40))
                        .foregroundStyle(tint ?? DS.textSecondary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                )
                .opacity(image == nil ? 1 : 0)
            if let image {
                if let backing { Circle().fill(backing) }
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
        .task(id: urlString) {
            guard !RemoteImageLoader.isDead(urlString) else { return }
            if case .image(let ui, let fresh) = await RemoteImageLoader.load(urlString: urlString,
                                                                              targetSide: size * 3) {
                if fresh { withAnimation(DS.Motion.standard) { image = ui } } else { image = ui }
            }
        }
    }
}

/// Which bundled `brand-*` image a token symbol or protocol name resolves to —
/// the ONE resolver, shared by `AssetMark` (which falls back to a monogram)
/// and `TokenIcon` (which falls back to nothing).
///
/// It was two tables until 2026-08-04, and they disagreed: `AssetMark` aliased
/// wrapped forms while `TokenIcon` aliased only `btc`, so the holdings treemap
/// drew nothing at all for wstETH and cbBTC while the same symbol wore a real
/// mark one card below. One table means a mark added for either surface lands
/// on both.
enum BrandMark {
    /// Wrapped, bridged and staked forms wear their underlying asset's mark —
    /// the wrapper-shares-identity rule ("a wrapper is a representation, not
    /// a different identity", first stated for `TokenHue`'s color table)
    /// applied to artwork. Only forms whose target asset is actually bundled
    /// are listed; anything else falls through honestly.
    ///
    /// stETH and wstETH are NOT here: they have their own bundled marks now,
    /// and Lido's mark is a different thing from Ethereum's.
    private static let alias: [String: String] = [
        "usdbc": "usdc", "usdce": "usdc", "usdte": "usdt",
        // USDT0 is Tether's own omnichain USDT (LayerZero OFT) — Plasma One's
        // card money (prd §1311), and a dollar like the rest of the family.
        "usdt0": "usdt",
        "cbbtc": "wbtc", "btc": "wbtc", "sats": "wbtc",
        "wsol": "sol", "msol": "sol", "jitosol": "sol",
        "pol": "matic",
        // A protocol's token and the protocol share one mark — `HYPE` is
        // Hyperliquid's own logo, and the composition strip names the venue
        // "ether.fi Cash" where the roster names it "ether.fi".
        "hype": "hyperliquid", "aave-token": "aave", "tac": "tacit",
        // Tacit's farms are Tacit's (user, 2026-11-27: "for tacit farms use
        // tacit icon"): Earn's row wears its mark, never a monogram.
        "tacit-farms": "tacit",
        "etherfi-cash": "etherfi", "etherfi-liquid": "etherfi",
        // A network named whole wears its own mark: Ethereum's is ETH's, and
        // Robinhood's is the one the Wallet's network rows already draw
        // (`MoveSentence.networkMark`). Tacit's map tiles are networks.
        "ethereum": "eth", "robinhood": "l2b-robinhood",
    ]

    static func slug(for name: String) -> String {
        let cleaned = name.lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: ".", with: "")
        return alias[cleaned] ?? cleaned
    }

    static func image(for name: String) -> UIImage? {
        if let own = UIImage(named: "brand-" + slug(for: name)) { return own }
        // MetaMask's contracts (its EIP-7702 delegator, "MetaMask Delegator")
        // wear MetaMask's own mark, the one Walletbeat's snapshot bundles; a
        // name with a mark of its own (MetaMask Card) took it above.
        if name.range(of: "metamask", options: .caseInsensitive) != nil {
            return UIImage(named: "brand-wb-metamask")
        }
        return nil
    }
}

/// A liquidity pair's two assets, overlapped the way every exchange draws a
/// pair (2026-08-01). The second disc carries a page-coloured ring so the two
/// read as two even when their brand colours are close — the page showing
/// through, not a stroke, so the no-hairlines rule stands.
struct AssetPairMark: View {
    let first: String
    let second: String
    var size: CGFloat = 22

    /// How far the second disc sits behind the first — enough to read as a
    /// pair, not so far that the row's title has to move.
    private var overlap: CGFloat { size * 0.34 }

    var body: some View {
        HStack(spacing: -overlap) {
            AssetMark(name: first, size: size)
                .zIndex(1)
            AssetMark(name: second, size: size)
                .overlay(Circle().stroke(DS.page, lineWidth: 1.5))
        }
        .accessibilityElement()
        .accessibilityLabel("\(first) and \(second)")
    }
}

/// **A PROTOCOL'S MARK ON THE CORNER OF A ROW'S LEAD (prd §1685).** The
/// glyph says what the row did; this says who carried it. 14pt, the inline
/// rung, ringed by the page showing through as `AssetPairMark`'s second disc
/// is, so it reads as a second thing and draws no line. A name with no
/// bundled mark draws nothing: `ProtocolMark` only names venues whose mark
/// ships.
struct ProtocolBadge: ViewModifier {
    let mark: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomTrailing) {
            if let mark, let image = BrandMark.image(for: mark) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: DS.Mark.inline, height: DS.Mark.inline)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(DS.page, lineWidth: 1.5))
                    .offset(x: 3, y: 3)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// **A FACE WEARS ITS APP ON ACTIVITY (prd §1810).** Activity is one row per
/// app, and a row led by a person's face did not say which app it was; the
/// app's mark rides the face's corner at `ProtocolBadge`'s size and ring. Only
/// where a row is its title alone (`\.dsTitleOnly`): an app's own page, a
/// category's page and a sheet already say the app.
///
/// **HOME'S ACTIVITY TOO (prd §1865):** a row there is one app's newest thing,
/// and a thing by a person leads with their face, so `always` draws the corner
/// whatever the row's environment says.
struct AppCorner: ViewModifier {
    let source: String?
    var always = false
    @Environment(\.dsTitleOnly) private var titleOnly
    @Environment(\.dsGroupedSource) private var groupedSource

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottomTrailing) {
            if always || (titleOnly && groupedSource == nil), let source {
                // An app is a rounded square, a person a circle (prd §1122).
                BridgeIcon(name: source, size: DS.Mark.inline)
                    .overlay(RoundedRectangle(cornerRadius: DS.Radius.appIcon(DS.Mark.inline), style: .continuous)
                        .stroke(DS.page, lineWidth: 1.5))
                    .offset(x: 3, y: 3)
                    .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// The app's mark on a face's corner, on Activity only (`AppCorner`).
    func appCorner(_ source: String?, always: Bool = false) -> some View {
        modifier(AppCorner(source: source, always: always))
    }

    /// A protocol's mark on this lead's corner, or nothing (`ProtocolBadge`).
    func protocolBadge(_ mark: String?) -> some View {
        modifier(ProtocolBadge(mark: mark))
    }
}

/// A protocol's mark against a row's meta line (prd §1685): the inline rung,
/// before the words that say what it pays. Nothing when no mark ships.
struct ProtocolInlineMark: View {
    let mark: String

    var body: some View {
        if let image = BrandMark.image(for: mark) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: DS.Mark.inline, height: DS.Mark.inline)
                .clipShape(Circle())
                .accessibilityHidden(true)
        }
    }
}
