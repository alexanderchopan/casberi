import SwiftUI

/// **READY'S PAPER COMES UP FROM THE FOOT, AND IS HANDED OVER.** One place
/// for how the Ready paper (`MoveReadyPaper`) arrives, leaves and is picked
/// up, so every deck that lays it does the same thing:
///
/// - The keys leave first, quickly, a little way down (`MoveKeysTransition`).
/// - The paper rises behind the answers on `DS.Motion.slip`, three ticks as
///   it feeds (`MovePaperFeed`). Crossing over with the keys, their digits
///   were read through the paper for half a dozen frames.
/// - Going back, the paper goes down the way it came, and the keys wait for
///   it to pass where they stand.
/// - Once the hold is done and the move is on its way, the paper is picked
///   up off the page and stays up until it ends (`MovePaperHeld`). Stopped
///   or refused, it is put back down.
///
/// Reduce Motion keeps the fades: nothing travels, and one tick is felt.
enum MovePaperHand {
    /// How far the keys go down as they leave ahead of the paper.
    static let keysDrop: CGFloat = 14
    /// How far a paper is picked up off the page.
    static let rise: CGFloat = 7
    /// Its turn in the hand, in degrees: anticlockwise, as a right thumb
    /// lifts the near corner.
    static let turn: Double = -1.1
    /// Where it is held: a third of the way along its top edge.
    static let grip: CGFloat = 1.0 / 3
    /// How far paper gives under its stamp before it comes back.
    static let give: CGFloat = 3
}

extension EnvironmentValues {
    /// The Ready paper is going back down in this change: what comes in
    /// where it stood waits for it (`MovePaperFeed`).
    @Entry var movePaperFell: Bool = false
    /// The move ended and its receipt prints: the Ready paper was taken, so
    /// it lets go where it is and never goes back down to the foot.
    @Entry var movePaperTaken: Bool = false
}

/// A deck says here whether its Ready paper is up. The change crosses over
/// on `standard` as it did; the paper's own travel is its transition's
/// (`MoveReadyPaper`), and the ticks are felt only when it feeds up on a
/// page already standing, never as a page opens with its paper laid.
struct MovePaperFeed: ViewModifier {
    let paper: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The paper was up at the last pass. In the pass it goes, the keys read
    /// that it fell and wait for it.
    @State private var stood = false

    func body(content: Content) -> some View {
        content
            .environment(\.movePaperFell, stood && !paper)
            .animation(DS.Motion.standard, value: paper)
            .onChange(of: paper, initial: true) { was, up in
                stood = up
                if up, !was { feed() }
            }
    }

    /// A tick a line as the paper comes up, as a printed receipt's are; one
    /// where it only fades in.
    private func feed() {
        guard !reduceMotion else {
            DSHaptic.selection()
            return
        }
        Task { @MainActor in
            var waited = 0.0
            for tick in DS.Motion.slipTicks {
                // The paper starts once the keys have left.
                let at = DS.Motion.handOverTime + tick
                try? await Task.sleep(for: .seconds(at - waited))
                waited = at
                // Gone back down before it was all out: no more ticks.
                guard stood else { return }
                DSHaptic.selection()
            }
        }
    }
}

/// The keys' coming and going. They leave on a quick fade, a little way
/// down, so they are gone before the paper passes where they stood. They
/// come in as they always did, except as the paper goes back down: then
/// they wait until it has passed.
struct MoveKeysTransition: ViewModifier {
    @Environment(\.movePaperFell) private var paperFell
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transition(.asymmetric(insertion: arrival, removal: leaving))
    }

    private var arrival: AnyTransition {
        let waits = paperFell && !reduceMotion
        return AnyTransition.opacity.animation(waits ? DS.Motion.standard.delay(DS.Motion.duration) : DS.Motion.standard)
    }

    private var leaving: AnyTransition {
        if reduceMotion { return AnyTransition.opacity }
        return AnyTransition.opacity.combined(with: .offset(y: MovePaperHand.keysDrop)).animation(DS.Motion.handOver)
    }
}

/// What lies on a paper that is picked up goes with it: the same lift, and
/// the same turn about the paper's own grip, so the sheet and its lines stay
/// one thing. A turn about each part's own middle slid the lines across the
/// paper. The foot is not on the paper and stays where it is.
struct MovePaperHeld: ViewModifier {
    let held: Bool
    /// The deck's space, where the paper lies.
    let space: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where this part stands in the deck, read outside its own lift.
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        let up = held && !reduceMotion
        content
            .animation(DS.Motion.lift) { sheet in
                sheet
                    .rotationEffect(.degrees(up ? MovePaperHand.turn : 0), anchor: grip)
                    .offset(y: up ? -MovePaperHand.rise : 0)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { frame = $0 }
    }

    /// The paper's grip, in this part's own bounds. Every part on the paper
    /// is as wide as it, so only the height differs.
    private var grip: UnitPoint {
        guard frame.height > 0 else { return UnitPoint(x: MovePaperHand.grip, y: 0) }
        return UnitPoint(x: MovePaperHand.grip, y: (MoveReadyPaper.top - frame.minY) / frame.height)
    }
}

/// Paper gives under its stamp and comes back: `progress` runs 0 to 1 once,
/// and the paper is furthest down half-way.
struct MovePaperGive: ViewModifier, Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.offset(y: MovePaperHand.give * sin(.pi * min(1, max(0, progress))))
    }
}

extension View {
    /// A deck's Ready paper is up (`MovePaperFeed`).
    func movePaperFeed(_ paper: Bool) -> some View {
        modifier(MovePaperFeed(paper: paper))
    }

    /// The keys' way in and out (`MoveKeysTransition`).
    func moveKeysTransition() -> some View {
        modifier(MoveKeysTransition())
    }

    /// A part of the page that lies on the Ready paper (`MovePaperHeld`).
    func movePaperHeld(_ held: Bool, in space: String) -> some View {
        modifier(MovePaperHeld(held: held, space: space))
    }
}

extension AnyTransition {
    /// What is printed on the Ready paper comes once the paper is under it,
    /// and goes as the paper starts down. Coming in with the keys' going,
    /// the amount stood on the bare page before its paper had arrived.
    static var movePaperWords: AnyTransition {
        .asymmetric(insertion: AnyTransition.opacity.animation(DS.Motion.swap.delay(DS.Motion.handOverTime + DS.Motion.slipTicks[1])),
                    removal: AnyTransition.opacity.animation(DS.Motion.handOver))
    }

    /// The pad's answers leave ahead of the paper and come back once it has
    /// gone down past them.
    static var movePadWords: AnyTransition {
        .asymmetric(insertion: AnyTransition.opacity.animation(DS.Motion.standard.delay(DS.Motion.handOverTime)),
                    removal: AnyTransition.opacity.animation(DS.Motion.handOver))
    }

    /// **ONE WORD OUT, THEN THE NEXT.** The foot's word leaves on a quick
    /// fade and the next comes in after it. Crossing over, "Choose an
    /// amount" and "Next" were drawn on top of each other and for a few
    /// frames the foot read as neither. No slower than the crossing was.
    static var moveFootWord: AnyTransition {
        .asymmetric(insertion: AnyTransition.opacity.animation(DS.Motion.swap.delay(DS.Motion.handOverTime)),
                    removal: AnyTransition.opacity.animation(DS.Motion.handOver))
    }
}

/// How the Ready paper leaves. It goes back down the way it came, unless the
/// move ended: then it was taken, and it lets go where it is, quickly, to
/// the receipt that prints in its place. It reads why as it leaves, since
/// the stage is cleared before the receipt is set and the paper drawn last
/// no longer knew it had been held.
struct MovePaperLeaves: ViewModifier {
    let gone: Bool
    @Environment(\.movePaperTaken) private var taken

    func body(content: Content) -> some View {
        content
            .opacity(gone && taken ? 0 : 1)
            .offset(y: gone && !taken ? MoveReceiptPaperMetrics.travel : 0)
            .animation(taken ? DS.Motion.handOver : DS.Motion.slip, value: gone)
    }
}
