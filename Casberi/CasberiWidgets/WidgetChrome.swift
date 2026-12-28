import SwiftUI
import WidgetKit

/// The pieces every Casberi tile is built from (2026-08-14).
///
/// Until this file there was one widget, so its chrome lived inside it as
/// private types. There are four now, and the parts that must not drift between
/// them — the field behind the content, the accent they tint with, the way a
/// stale reading is stamped — live here instead. `Design/` is app-target only
/// (the widget syncs `Shared/` and `CasberiWidgets/` and nothing else), so this
/// is the widget's design system: `dsText`/`dsGlyph` out of `Shared/Typography`
/// and these.
enum WidgetChrome {
    /// The recording tone, and the only red a tile draws: the app's
    /// `DS.destructive` on a dark ground (`#ff453a`), spelled here because
    /// `Design/` is app-side. It marks one state — a voice note recording.
    static let recording = Color(red: 255 / 255, green: 69 / 255, blue: 58 / 255)

    /// A change's direction, the app's `DS.confirm` / `DS.destructive` on a dark
    /// ground (`#30d158`, `#ff453a`), spelled once so no tile picks its own
    /// green or red. A flat change takes neither.
    ///
    /// They are WORDS on the tile, so they take the app's status INKS:
    /// the hue in dark, the darker ink on the white ground in light
    /// (`DS.confirmInk` / `destructiveInk`, `#1f7936` / `#c62e25`).
    static let gain = adaptive(dark: (48, 209, 88), light: (31, 121, 54))
    static let loss = adaptive(dark: (255, 69, 58), light: (198, 46, 37))

    /// The page a tile's things stand on: Home's black, and its light grey.
    static let page = adaptive(dark: (0, 0, 0), light: (242, 242, 247))
    /// What is said to you, and a card that holds slips (`DSGrey.card`).
    static let card = adaptive(dark: (28, 28, 30), light: (255, 255, 255))
    /// A slip in that card (`NotePocket.slip`).
    static let slip = adaptive(dark: (44, 44, 46), light: (242, 242, 247))
    /// The words on a bright card, in both themes (`DSGrey.well`).
    static let darkInk = Color(red: 18 / 255, green: 18 / 255, blue: 20 / 255)

    /// `#rrggbb`, as the app hands a card's face over.
    static func hex(_ dark: String, _ light: String) -> Color {
        func parts(_ s: String) -> (Int, Int, Int) {
            let v = Int(s.dropFirst(), radix: 16) ?? 0
            return ((v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff)
        }
        return adaptive(dark: parts(dark), light: parts(light))
    }

    static func adaptive(dark: (Int, Int, Int), light: (Int, Int, Int)) -> Color {
        func ui(_ c: (Int, Int, Int)) -> UIColor {
            UIColor(red: CGFloat(c.0) / 255, green: CGFloat(c.1) / 255,
                    blue: CGFloat(c.2) / 255, alpha: 1)
        }
        return Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? ui(dark) : ui(light)
        })
    }

    /// The app accent, carried across the app group by `ThemeStore` (falls back
    /// to Casberi blue before the app has ever written it — the same
    /// `ThemeStore.accentHex` that `DS.tint` draws). The Live Activities' only;
    /// the Home Screen tiles are black and white with a pink header.
    static var accent: Color {
        let hex = UserDefaults(suiteName: SharedStore.appGroup)?
            .string(forKey: "theme.tint.hex") ?? "#1673e6"
        var value: UInt64 = 0
        Scanner(string: String(hex.dropFirst())).scanHexInt64(&value)
        return Color(red: Double((value >> 16) & 0xff) / 255,
                     green: Double((value >> 8) & 0xff) / 255,
                     blue: Double(value & 0xff) / 255)
    }
}

/// **A TILE IS A PIECE OF HOME.** Its ground is Home's page, black in dark, and
/// what stands on it is made of Home's materials: cards for what you hold,
/// bubbles for what is said, slips for notes, marks and figures for a list.
/// (It was one grey card with a pink name, from when Home was a grey card.)
///
/// `.accented` and `.vibrant` (a tinted Home Screen, StandBy, glass) mean the
/// system provides the backing and re-renders your content over it. A tile
/// that paints its own slab there wins that fight and stands black among
/// tinted ones, so those modes get nothing here.
struct WidgetField: View {
    var fill = WidgetChrome.page
    @Environment(\.widgetRenderingMode) private var mode
    var body: some View { mode == .fullColor ? fill : Color.clear }
}

/// A card's face: flat, its top edge lit, shading the card behind it
/// (`CardThickness`, spelled here because `Design/` is app-side). Where the
/// system draws the colours every opaque shape comes out one flat tone and
/// would swallow its words, so a face there is a thin wash.
struct WidgetCardFace: ViewModifier {
    var fill: Color
    var corner: CGFloat = 14
    /// The last card lies loose, so its foot is round too.
    var last = false
    /// How brightly the edge is lit: more on a colour than on grey.
    var light = 0.45
    var shades = true
    /// How much of its foot lies under the next card. A wash shows through,
    /// so there it stops short of the next one and is round all over.
    var under: CGFloat = 0
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let foot = last ? corner : 0
        let shape = UnevenRoundedRectangle(topLeadingRadius: corner, bottomLeadingRadius: foot,
                                           bottomTrailingRadius: foot, topTrailingRadius: corner, style: .continuous)
        let full = mode == .fullColor
        content
            .background {
                if full {
                    shape.fill(fill)
                        .shadow(color: .black.opacity(!shades ? 0 : scheme == .dark ? 0.55 : 0.12), radius: 4, y: -2)
                } else {
                    RoundedRectangle(cornerRadius: min(corner, 9), style: .continuous)
                        .fill(Color.primary.opacity(0.14))
                        .padding(.bottom, under > 0 ? under + 2 : 0)
                }
            }
            .overlay {
                shape.strokeBorder(Color.white.opacity(full ? light : 0), lineWidth: 1)
                    .mask(alignment: .top) {
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 10)
                    }
            }
    }
}

/// A mark as the app drew it into the app group (`WidgetPublish.drawMark`),
/// round as every mark at a list's size is; a blank circle while it has not.
struct WidgetMark: View {
    let name: String?
    var size: CGFloat = 20
    /// A group's marks stand two by two: cut to a circle, they lose their corners.
    var group = false

    var body: some View {
        if let name, let image = Self.image(name) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor)
                .scaledToFit().frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: group ? 0 : size / 2))
        } else {
            Circle().fill(.secondary.opacity(0.3)).frame(width: size, height: size)
        }
    }

    static func image(_ name: String) -> UIImage? {
        guard let dir = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedStore.appGroup)?
            .appendingPathComponent(WidgetFeedTile.marksFolder, isDirectory: true)
        else { return nil }
        return UIImage(contentsOfFile: dir.appendingPathComponent(WidgetFeedTile.markFile(name)).path)
    }
}

/// A tile's own name, over its content, so three tiles tell apart. White, as
/// every word is: pink is Move and what is new. The Wallet tile wears none, as
/// Home's balance wears none.
struct WidgetLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .dsText(.widgetTitle14)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .widgetAccentable()
    }
}

/// How a figure is drawn when "Hide wallet balances" is on.
///
/// The hide-balances rule 2: a hidden value must read as HIDDEN — never as zero and never
/// as blank. Both of those readings are already spent elsewhere in the wallet
/// (0 means a grant that genuinely reaches nothing; blank means we couldn't
/// know), so borrowing either here would turn a privacy setting into a false
/// statement about somebody's money.
enum WidgetMask {
    static let figure = "••••"
}

/// "as of 5h ago", or nothing at all.
///
/// A reading that is merely a few hours old is the NORMAL cadence — wallet
/// sampling is throttled to one point per four hours — so stamping every tile
/// all day would cry wolf and teach people to ignore the stamp on the one day
/// it matters. Past that, the stamp is the difference between two different
/// claims: "$12,480" and "$12,480, as of yesterday afternoon".
enum WidgetStamp {
    static func text(for date: Date, now: Date = .now,
                     after threshold: TimeInterval) -> String? {
        let age = now.timeIntervalSince(date)
        guard age > threshold else { return nil }
        let hours = Int(age / 3600)
        if hours < 24 {
            return String(localized: "as of \(hours)h ago")
        }
        let days = hours / 24
        return days == 1 ? String(localized: "as of yesterday")
                         : String(localized: "as of \(days) days ago")
    }
}
