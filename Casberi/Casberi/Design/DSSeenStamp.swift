import SwiftUI

/// **A FINDING YOU PUT AWAY IS STAMPED, THEN LEAVES (prd §1919, user: "i
/// think so but couldn't tell what it actually did").** Mark all as seen
/// turned rows grey and nothing else; now each row on screen takes the word
/// "Seen" on its trailing edge, one after another with a tick each, and the
/// rows leave together once the last has landed. `order` is the row's place
/// in that run; a row put away alone is 0.
struct DSSeenStamp: View {
    /// The gap between one stamp landing and the next.
    static let beat = 0.095
    /// Past this many the rest land together: a long list is not a drum roll.
    static let longestRun = 12

    let order: Int
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DSStamp(word: String(localized: "Seen"))
            .scaleEffect(landed ? 1 : 1.8)
            .opacity(landed ? 1 : 0)
            .onAppear {
                let delay = Double(min(order, Self.longestRun)) * Self.beat
                if reduceMotion {
                    landed = true
                } else {
                    withAnimation(DS.Motion.press.delay(delay)) { landed = true }
                }
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(delay))
                    DSHaptic.tap()
                }
            }
    }
}
