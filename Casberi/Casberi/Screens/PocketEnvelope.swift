import SwiftUI
import UIKit

/// **PUT IT IN THE PRIVATE POCKET (owner, 2026-12-23: "the envelope").** On
/// Move's screen the two pockets are already drawn, so making a token private
/// is moving it from one to the other: your tokens stand on Public's front as
/// their marks; hold one, carry it up to Private and let go. It opens Make
/// private with that token answered, which asks where it goes. A tap does the
/// same, so nobody has to know about the drag, and VoiceOver reads each mark
/// as the button it is. Nothing moves until you hold to send, as ever.
@MainActor @Observable final class PocketEnvelope {
    /// One of your public tokens a private place takes.
    struct Token: Identifiable, Equatable {
        let id: String
        let symbol: String
        let network: YourAccountOp.Network
        let withID: String
        let usd: Double
        static func == (a: Token, b: Token) -> Bool { a.id == b.id && a.usd == b.usd }
    }

    private(set) var tokens: [Token] = []
    /// The mark in the hand, and how far it was carried.
    private(set) var held: String?
    private(set) var carried: CGSize = .zero
    /// It is over Private: letting go puts it in.
    private(set) var over = false
    /// Private's pocket on the screen. Plain: reporting it redraws nothing.
    @ObservationIgnored var pocket: CGRect = .zero
    @ObservationIgnored private var from: CGPoint = .zero

    /// When the last one was let go.
    @ObservationIgnored private(set) var droppedAt = Date.distantPast

    /// As many marks as sit beside the verb.
    static let most = 4

    /// Your richest tokens a private place can take, one for each symbol: the
    /// network it goes in from soonest, Ethereum or one it crosses from, first.
    func load(_ account: String, held: [Int: [YourAccountTokens.Held]]) {
        var best: [String: (token: Token, straight: Bool)] = [:]
        for net in YourAccountOp.networks where !net.isTest {
            for h in held[net.chainId] ?? [] {
                guard let usd = h.usd, usd >= MoneyArrival.floor, Self.known(h, on: net) else { continue }
                let symbol = h.token.symbol
                let rides = MoveSentence.rides(h.token, from: net, account: account)
                let dollar = h.token.contract?.lowercased() == YourAccountOp.dollar(on: net).contract?.lowercased()
                guard rides || dollar || MoveSentence.takesPrivately(symbol.uppercased()) else { continue }
                let straight = rides || net == YourAccountOp.ethereum
                let mine = Token(id: "\(net.chainId)|\(h.id)", symbol: symbol, network: net, withID: h.id, usd: usd)
                if let had = best[symbol.uppercased()], (had.straight, had.token.usd) >= (straight, usd) { continue }
                best[symbol.uppercased()] = (mine, straight)
            }
        }
        tokens = Array(best.values.map(\.token).sorted { $0.usd > $1.usd }.prefix(Self.most))
    }

    /// Never a stranger's airdrop: the network's own coin, its dollar, or a
    /// token Casberi lists.
    private static func known(_ h: YourAccountTokens.Held, on net: YourAccountOp.Network) -> Bool {
        guard let contract = h.token.contract?.lowercased() else { return true }
        return contract == YourAccountOp.dollar(on: net).contract?.lowercased()
            || (YourAccountTokens.appTokens[net.chainId] ?? []).contains { $0.id == h.id }
    }

    func lift(_ token: Token, at point: CGPoint) {
        held = token.id
        from = point
        carried = .zero
        over = false
    }

    /// Returns true when it has just come over the pocket, or left it.
    func carry(to point: CGPoint) -> Bool {
        carried = CGSize(width: point.x - from.x, height: point.y - from.y)
        let now = pocket.contains(point)
        defer { over = now }
        return now != over
    }

    func drop() {
        droppedAt = .now
        held = nil
        carried = .zero
        over = false
    }
}

/// `held` first by whether it goes straight in, then by what it is worth.
private func >= (a: (Bool, Double), b: (Bool, Double)) -> Bool {
    a.0 == b.0 ? a.1 >= b.1 : a.0
}

/// Your tokens on Public's front, to tap or to carry up.
struct PocketTokens: View {
    let envelope: PocketEnvelope
    let put: (PocketEnvelope.Token) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: DS.Space.s1) {
            ForEach(envelope.tokens) { token in
                let held = envelope.held == token.id
                Button {
                    // The finger that carried it is not a tap.
                    guard envelope.held == nil, Date.now.timeIntervalSince(envelope.droppedAt) > 0.3 else { return }
                    put(token)
                } label: {
                    AssetMark(name: token.symbol, size: DS.Mark.row)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Make \(token.symbol) private"))
                .scaleEffect(held && !reduceMotion ? 1.25 : 1)
                .offset(held ? envelope.carried : .zero)
                .zIndex(held ? 1 : 0)
                .gesture(PocketCarry { phase, point in carry(token, phase, point) })
            }
        }
        // The marks end on the card's edges, not their tap targets.
        .padding(.horizontal, (DS.Mark.row - 44) / 2)
    }

    private func carry(_ token: PocketEnvelope.Token, _ phase: UIGestureRecognizer.State, _ point: CGPoint) {
        switch phase {
        case .began:
            DSHaptic.selection()
            withAnimation(reduceMotion ? nil : DS.Motion.standard) { envelope.lift(token, at: point) }
        case .changed:
            var crossed = false
            // Under the finger, never behind it: no animation on the mark.
            if envelope.held == token.id { crossed = envelope.carry(to: point) }
            if crossed { DSHaptic.selection() }
        case .ended:
            let into = envelope.over
            withAnimation(reduceMotion ? nil : DS.Motion.standard) { envelope.drop() }
            if into {
                DSHaptic.success()
                put(token)
            }
        default:
            withAnimation(reduceMotion ? nil : DS.Motion.standard) { envelope.drop() }
        }
    }
}

/// A hold, then a drag. UIKit's, so the deck still scrolls under a finger
/// that only passes over a mark: a child `DragGesture` takes the scroll.
private struct PocketCarry: UIGestureRecognizerRepresentable {
    let moved: (UIGestureRecognizer.State, CGPoint) -> Void

    /// The mark's own button holds the touch from the first moment, and shut
    /// the hold out (measured 2026-12-23): they run together. A scroll does
    /// not: once held, the page stays still under the token.
    final class Beside: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            !(other is UIPanGestureRecognizer)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Beside { Beside() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let hold = UILongPressGestureRecognizer()
        hold.minimumPressDuration = 0.2
        hold.delegate = context.coordinator
        return hold
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        moved(recognizer.state, context.converter.location(in: .global))
    }
}
