import os
import SwiftUI

/// Hex → Color, plus an adaptive (dark, light) builder.
///
/// This is the ONLY place raw hex strings are allowed to live. Every token in
/// `DS` is built from these helpers; components downstream reference tokens by
/// name and never touch a hex literal (build brief §8 — "components hold zero
/// raw hex").
extension Color {

    /// Accepts `#RGB`, `#RRGGBB`, `#RRGGBBAA` (with or without leading `#`).
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)

        let r, g, b, a: Double
        switch s.count {
        case 3: // RGB
            r = Double((value >> 8) & 0xF) / 15
            g = Double((value >> 4) & 0xF) / 15
            b = Double(value & 0xF) / 15
            a = 1
        case 6: // RRGGBB
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
            a = 1
        case 8: // RRGGBBAA
            r = Double((value >> 24) & 0xFF) / 255
            g = Double((value >> 16) & 0xFF) / 255
            b = Double((value >> 8) & 0xFF) / 255
            a = Double(value & 0xFF) / 255
        default:
            r = 0; g = 0; b = 0; a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    /// Builds a single token that resolves to `dark` or `light` per the active
    /// interface style. Backed by a dynamic `UIColor` so it composes with
    /// SwiftUI materials, strokes, and shadows without an asset catalog.
    ///
    /// One pair is one colour, kept: two dynamic `UIColor`s made apart are
    /// never equal, so `ink == DS.attentionInk` was false for the same token
    /// and a foot that asks it drew a grey hold in place of its reason.
    static func adaptive(dark: String, light: String) -> Color {
        adapted.withLock { kept in
            if let made = kept[dark + light] { return made }
            let made = Color(uiColor: UIColor { traits in
                let hex = traits.userInterfaceStyle == .light ? light : dark
                return UIColor(Color(hex: hex))
            })
            kept[dark + light] = made
            return made
        }
    }
    private static let adapted = OSAllocatedUnfairLock<[String: Color]>(initialState: [:])

    /// A token whose value does not change across light/dark (e.g. the tint).
    static func fixed(_ hex: String) -> Color { Color(hex: hex) }
}

/// The greys of the dark theme, darkest first. A surface takes one of these
/// six and never a hex of its own: eleven had gathered, several a step
/// apart, because each card brought its own. Light has its own five
/// (`DSPale`).
enum DSGrey {
    /// Under a key, and the farthest strip of a pocket.
    static let base = "#0e0e10"
    /// Lists, a page's opening, the farthest card of a stack.
    static let well = "#121214"
    /// The card behind the one in front.
    static let behind = "#18181b"
    /// A card in front, what is said to you, paper.
    static let card = "#1c1c1e"
    /// A bar's key standing on a card, where a key's own grey is the card's.
    static let keyOnCard = "#262628"
    /// Your reply, a press, a slip.
    static let lifted = "#2c2c2e"
    /// The picked key of a bar that stands on a card.
    static let pickedOnCard = "#343436"
    /// A button that stands among bubbles, a step over your reply's grey.
    static let key = "#3a3a3c"
}

/// What a card is multiplied by when it steps back: on Receive, one that does
/// not answer what was asked. Darker, never see-through, and still a card.
enum DSDim {
    static let stepsBack = Color(white: 0.42)
}

/// The greys of the light theme, lightest first. The page is white and every
/// surface is a breath off it: on a grey page with grey cards the theme read
/// as stock. What has thickness (a card, a key) is found by its shade and its
/// base, so it can stand nearest to white; what is flat (a bubble) takes the
/// step after.
enum DSPale {
    /// A list's card, a card you hold, a page's opening, paper.
    static let well = "#f5f5f7"
    /// A key's face, what is said to you.
    static let card = "#f0f0f3"
    /// Your reply, the field you're in.
    static let lifted = "#e9e9ec"
    /// The picked key of a bar.
    static let key = "#e2e2e7"
    /// A key's base.
    static let base = "#d6d6dc"
}
