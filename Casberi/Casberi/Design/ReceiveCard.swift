import SwiftUI

/// **RECEIVE IS A WALLET OF CARDS (user, 2026-12-09, of the canvas "Receive
/// as a wallet of cards": "A! i LOVE IT").** Each place is a card in its own
/// colour; in a stack one stands open with every line it had as a list, and
/// the others show their name and their rule, a tap bringing one up. The
/// second exception to "no plates" (prd §782), after Account's (§1937), and
/// the one place a colour names where money is: on this page a place is what
/// you are choosing, so its colour is the choice, not decoration.
struct ReceiveCard<Content: View>: View {
    let id: String
    let name: String
    let mark: String
    /// What a shut card says under its name: who can pay it, or what it takes.
    let line: String
    var tail: String? = nil
    let tint: Color
    /// A pale card: its words take the light theme's inks.
    var light = false
    /// The stack's open card. Nil: the card stands alone, always open.
    var front: Binding<String>? = nil
    /// The stack's first card overlaps nothing.
    var first = true
    @ViewBuilder var content: () -> Content

    /// How far a card lies over the one before it.
    static var overlap: CGFloat { DS.Space.s3 }

    private var open: Bool { front.map { $0.wrappedValue == id } ?? true }

    var body: some View {
        Group {
            if open {
                content()
            } else {
                Button {
                    withAnimation(DS.Motion.standard) { front?.wrappedValue = id }
                    DSHaptic.selection()
                } label: {
                    HStack(spacing: DS.Space.s2) {
                        ReceiveMark(image: mark)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: name)
                                .dsText(.heading17)
                                .foregroundStyle(DS.textPrimary)
                                .lineLimit(1)
                            Text(verbatim: line)
                                .dsText(.fact15)
                                .foregroundStyle(DS.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        Spacer(minLength: DS.Space.s2)
                        if let tail {
                            Text(verbatim: tail)
                                .dsText(.fact15).monospacedDigit()
                                .foregroundStyle(DS.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(minHeight: DS.Hit.min)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text(verbatim: name + ", " + line))
                .accessibilityHint(Text("Shows its lines"))
            }
        }
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s3)
        // Room for the next card to lie over this one's foot.
        .padding(.bottom, Self.overlap + (open ? 0 : DS.Space.s2))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint, in: RoundedRectangle(cornerRadius: DS.Radius.widget, style: .continuous))
        .environment(\.colorScheme, light ? .light : .dark)
        .environment(\.receiveOnCard, true)
        .padding(.top, first ? 0 : -Self.overlap)
    }
}

/// A card's colour, from its place's own mark. Fixed in both themes: the
/// card sets its words' theme itself (`light`).
enum ReceiveCardTint {
    static let aztec = Color(hex: "#2a1f47")
    static let pools = Color(hex: "#f2f1ec")
    static let railgun = Color(hex: "#2c2c2e")
    /// Tacit's orange, deep enough that grey words still read on it.
    static let tacit = Color(hex: "#4f2c0a")
    static let account = Color(hex: "#12392a")
}

private struct ReceiveOnCardKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// On a Receive card a verb takes the card's own ink: the pick's pink
    /// does not read on every colour.
    var receiveOnCard: Bool {
        get { self[ReceiveOnCardKey.self] }
        set { self[ReceiveOnCardKey.self] = newValue }
    }
}
