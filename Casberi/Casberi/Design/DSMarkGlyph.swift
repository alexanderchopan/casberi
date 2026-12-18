import SwiftUI
import UIKit

/// A glyph or letters drawn at a size set by the mark they sit in, not by the
/// text ramp: an initial in a face, a play triangle on a video, the photo
/// glyph standing in for a picture that could not be had. The ramp sizes
/// words; these are part of a drawing, so they scale with it.
///
/// One place for the ratios, which were written out by hand in eleven views
/// (2026-12-18, `handrolled-audit.py`).
enum DSMarkScale {
    /// Letters or a glyph inside a face or tile.
    static let letter: CGFloat = 0.42
    /// The person silhouette, which reads small at `letter`.
    static let silhouette: CGFloat = 0.44
    /// The play triangle on a video.
    static let play: CGFloat = 0.46
    /// The glyph standing in for a picture or artwork that isn't there.
    static let placeholder: CGFloat = 0.34
}

extension View {
    /// Sizes this glyph or text to a mark `size` points across.
    func dsMarkGlyph(_ size: CGFloat, scale: CGFloat = DSMarkScale.letter,
                     weight: Font.Weight = .semibold, rounded: Bool = false) -> some View {
        font(.system(size: size * scale, weight: weight, design: rounded ? .rounded : .default))
    }
}

/// The art that stands where a picture could not be had: a quiet ground and
/// one glyph at `DSMarkScale.placeholder` of the art's shorter side.
struct DSPlaceholderArt: View {
    var glyph: String = "photo"
    let size: CGFloat
    var ground: Color = DS.fillFaint
    var ink: Color = DS.textTertiary

    var body: some View {
        ZStack {
            ground
            Image(systemName: glyph)
                .accessibilityHidden(true)
                .dsMarkGlyph(size, scale: DSMarkScale.placeholder, weight: .medium)
                .foregroundStyle(ink)
        }
    }
}

extension UIFont {
    /// Letters drawn into a UIKit mark `size` points across (a menu's token image).
    static func dsMark(_ size: CGFloat, weight: UIFont.Weight = .semibold) -> UIFont {
        .systemFont(ofSize: size * DSMarkScale.letter, weight: weight)
    }
    /// A ramp rung as UIKit draws it, at an already scaled size: Figtree, or
    /// the system face where the rung is monospaced or the font is missing.
    static func dsRung(_ size: CGFloat, weight: Font.Weight, monospaced: Bool = false) -> UIFont {
        if monospaced { return .monospacedSystemFont(ofSize: size, weight: .regular) }
        return UIFont(name: DSFont.name(for: weight), size: size) ?? .systemFont(ofSize: size)
    }
    /// The system face at a size derived from a rung's (a circled numeral
    /// beside reading text, which Figtree does not draw).
    static func dsSystem(_ size: CGFloat) -> UIFont { .systemFont(ofSize: size) }
}
