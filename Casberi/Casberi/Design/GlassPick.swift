import SwiftUI

/// **A PICK IS GLASS WHILE IT MOVES (owner, of the canvas "Skeuomorphism in
/// Casberi", board 8: "yes to the picker").** Apple's guide to adopting
/// Liquid Glass says of sliders and toggles that the knob turns to glass
/// during interaction. The track of a switch or a range bar sits in the
/// content, so it stays solid; only the pick changes. Lifted, it is the
/// system's glass and a little larger, and both words show through it; set
/// down, it is the pick's own fill again.
///
/// It keeps `matchedGeometryEffect` for its travel: the system's own glass
/// morph would replace that slide on a shape that is not glass at rest.
struct GlassPick: View {
    let fill: Color
    /// Lifted: between two places.
    let up: Bool
    /// How much larger it is while lifted. A bar that clips its picks to
    /// its own capsule grows less.
    var grow = CGSize(width: 1.14, height: 1.24)

    var body: some View {
        Capsule(style: .continuous)
            .fill(fill)
            .opacity(up ? 0 : 1)
            .background { lens }
            .scaleEffect(x: up ? grow.width : 1, y: up ? grow.height : 1)
    }

    @ViewBuilder
    private var lens: some View {
        if #available(iOS 26.0, *) {
            Color.clear.glassEffect(up ? .regular.interactive() : .identity,
                                    in: Capsule(style: .continuous))
        }
    }
}

/// When a pick is lifted: from the tap that moves it until it has landed.
/// A second tap before it lands keeps it up for its own travel.
@MainActor @Observable
final class PickLift {
    private(set) var up = false
    private var turn = 0

    /// `still` keeps it down: Reduce Motion, Reduce Transparency, or a
    /// system before the glass, where a lifted pick would be an empty hole.
    func moved(still: Bool) {
        guard !still, Self.hasGlass else { return }
        turn += 1
        let mine = turn
        withAnimation(.easeOut(duration: 0.12)) { up = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(380))
            guard mine == turn else { return }
            withAnimation(DS.Motion.standard) { up = false }
        }
    }

    private static var hasGlass: Bool {
        if #available(iOS 26.0, *) { true } else { false }
    }
}
