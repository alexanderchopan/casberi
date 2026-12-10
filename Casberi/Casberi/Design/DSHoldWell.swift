import SwiftUI
import UIKit

/// **THE ACT THAT MOVES MONEY HAS A SHAPE (round 3 of the Move canvas, user
/// 2026-12-08: "yes").** The hold was a line of words beside a grey "+ Add
/// another", with nothing saying it was held or for how long. Now it is a
/// well across the foot, the only filled shape on the page, that fills as
/// you hold and says "Keep holding"; let go early and it empties.
///
/// **TWO TAPS, FOR A HAND THAT CANNOT HOLD.** With Switch Control or
/// VoiceOver running, or the switch in Account › App on, the first tap
/// fills it ("Tap again to …") and a second within four seconds acts.
enum DSHold {
    /// Account › App's switch, for anyone who would rather tap twice.
    static let twoTapsKey = "move.twoTaps"

    static var twoTaps: Bool {
        UIAccessibility.isSwitchControlRunning || UIAccessibility.isVoiceOverRunning
            || UserDefaults.standard.bool(forKey: twoTapsKey)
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

/// The well behind the hold's word: a capsule in the well's grey, filled
/// from the leading edge to `fill` in the act's ink.
struct DSHoldWell: View {
    let fill: CGFloat
    let ink: Color
    var enabled = true

    var body: some View {
        // **THE ACT IS YOUR REPLY (2026-12-10, the B1 polish):** the menu's
        // Send and Swap are replies, round but the corner nearest the thumb;
        // the foot's act is the same bubble, so the page ends where it began.
        GeometryReader { geo in
            let shape = DSBubble.reply(geo.size.height / 2)
            ZStack(alignment: .leading) {
                shape.fill(DS.fillLine)
                Rectangle()
                    .fill(enabled ? ink : DS.surfaceWell)
                    .frame(width: max(geo.size.height, geo.size.width * fill))
                    .opacity(fill > 0 ? 1 : 0)
            }
            .clipShape(shape)
        }
        .accessibilityHidden(true)
    }
}

/// Account › App's line for the hold: "Hold" or "Tap twice". With Switch
/// Control or VoiceOver running it is two taps whatever this says, and the
/// line says so.
struct DSHoldModeLine: View {
    @AppStorage(DSHold.twoTapsKey) private var twoTaps = false

    var body: some View {
        let forced = UIAccessibility.isSwitchControlRunning || UIAccessibility.isVoiceOverRunning
        AccountLine(label: String(localized: "Confirm a move"), value: nil) {
            AccountSwitch(words: (String(localized: "Hold"), String(localized: "Tap twice")),
                          second: twoTaps || forced, disabled: forced) { twoTaps = $0 }
        }
    }
}
