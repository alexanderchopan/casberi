import SwiftUI
import UIKit

/// **THE ACT THAT MOVES MONEY HAS A SHAPE (round 3 of the Move canvas, user
/// 2026-12-08: "yes").** The hold was a line of words beside a grey "+ Add
/// another", with nothing saying it was held or for how long. Now it is a
/// well across the foot, the only filled shape on the page, that fills as
/// you hold and says "Keep holding"; let go early and it empties.
///
/// **TWO TAPS, FOR A HAND THAT CANNOT HOLD.** With Switch Control or
/// VoiceOver running the first tap fills it ("Tap again to …") and a second within four seconds acts.
enum DSHold {
    /// Only where a hold does not work. Account's "Hold | Tap twice" switch
    /// went (owner, 2026-12-15: "it's too nerdy").
    static var twoTaps: Bool {
        UIAccessibility.isSwitchControlRunning || UIAccessibility.isVoiceOverRunning
    }

    /// How long the armed well waits for its second tap.
    static let armedFor: Double = 4

    /// "Hold to send" becomes "Tap again to send"; a word that does not
    /// start with the hold says "Tap again".
    static func tapAgain(_ word: String) -> String {
        let hold = String(localized: "Hold to ")
        if word.hasPrefix(hold) { return String(localized: "Tap again to \(String(word.dropFirst(hold.count)))") }
        return String(localized: "Tap again")
    }
}

/// The well behind the hold's word: a capsule of the foot's glass, filled
/// from the leading edge to `fill` in the act's ink. It floats between the
/// round back and + over the page, so it is the material they are.
struct DSHoldWell: View {
    let fill: CGFloat
    let ink: Color
    var enabled = true
    @Environment(\.footOnCard) private var onCard

    var body: some View {
        // Round at both ends, as every button is.
        GeometryReader { geo in
            let shape = DSBubble.list(geo.size.height / 2)
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(enabled ? ink : DS.surfaceWell)
                    .frame(width: max(geo.size.height, geo.size.width * fill))
                    .opacity(fill > 0 ? 1 : 0)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
            .clipShape(shape)
            .modifier(FootGround(corner: geo.size.height / 2, onCard: onCard))
        }
        .accessibilityHidden(true)
    }
}

/// What a foot's disc and its word stand on: glass, or on a card the app's
/// lighter grey, solid (`footOnCard`).
struct FootGround: ViewModifier {
    let corner: CGFloat
    let onCard: Bool

    func body(content: Content) -> some View {
        if onCard {
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
            content.background { shape.fill(HomePlaceBand.group.fill) }.cardEdge(shape)
        } else {
            content.dsGlass(cornerRadius: corner, tint: PlaceTabBar.lens)
        }
    }
}
