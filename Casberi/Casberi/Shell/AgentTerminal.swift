import SwiftUI

/// The one wide slot in the foot, wearing whatever verb is available.
///
/// **The slot never moves and never changes shape** — it is the rule
/// applied to the verb rather than to the field: Record, Find, Ask, Send, Stop
/// and a failure's own fix are one capsule at one height in one position, so
/// the thing under your thumb is always the thing that acts.
///
/// A dim Send with nothing to send was a dead control; at rest the slot carries
/// the verb that IS available, which is Record — the voice-note capture path,
/// a real thing that enters the corpus rather than dictation. That is how the
/// mic keeps its door without taking a key.
struct AgentWideKey: View {
    /// 88pt: a key you press without looking, and the foot's one height.
    static let side: CGFloat = 88

    enum Tone { case tint, ink, quiet }

    var title: String?
    var glyph: String?
    var tone: Tone = .ink
    /// Icon-only keys are round, so Find beside Ask reads as a sibling of the
    /// destination keys rather than as a squashed button.
    var compact = false
    /// The note's bar (2026-12-24): 56pt, the foot's own disc height, the
    /// word and glyph a rung down. 88 over a keyboard was the tallest thing
    /// on the page.
    var slim = false
    /// What a glyph-only key says to VoiceOver. The default is the
    /// wording a bare mic has always carried; a key whose glyph means
    /// something else — dictating, keeping — names it.
    var spoken: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Space.s2) {
                // ONE KEY, MORPHING (the one-key rule): a host draws a
                // single key whose verb changes, so a glyph that changes —
                // waveform to stop, stop to check — travels instead of
                // hard-cutting, and a word arriving or leaving fades.
                if let glyph {
                    Image(systemName: glyph)
                        .dsGlyph(slim ? .title : .feature, weight: .regular)
                        .dsSymbolSwap(glyph)
                }
                if let title {
                    Text(title)
                        .dsText(slim ? .heading20 : .heading24)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(ink)
            // A MINIMUM, not just a maximum. The keys beside this sit in a
            // greedy `ScrollView`, so without a floor of its own the verb is
            // the thing that gets squeezed — and the verb is the one control
            // on the surface that must always be pressable.
            .frame(minWidth: compact ? nil : height,
                   maxWidth: compact ? nil : .infinity)
            // A wide key's base is part of its height, so it stands level
            // with the discs beside it.
            .frame(width: compact ? height : nil,
                   height: compact ? height : height - KeyFace.depth)
            .background { if compact { Circle().fill(wash) } }
            .contentShape(shape)
            .dsHover()
        }
        .buttonStyle(WideKeyPress(disc: compact, fill: wash))
        .accessibilityLabel(title ?? spoken ?? (glyph.map { _ in String(localized: "Record a voice note") } ?? ""))
    }

    private var height: CGFloat { slim ? Self.slimSide : Self.side }
    static let slimSide: CGFloat = 56

    private var shape: AnyShape {
        compact ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
    }

    private var ink: Color {
        switch tone {
        // What stands on a `pickInk` fill (#646): white drew a blank key
        // once the pick became the page's own ink (2026-12-15).
        case .tint:  return DS.onPickInk
        case .ink:   return DS.textPrimary
        case .quiet: return DS.textTertiary
        }
    }

    private var wash: Color {
        switch tone {
        case .tint:         return DS.pickInk
        case .ink, .quiet:  return DS.surfaceRaised
        }
    }
}

/// A wide one is a key, as every verb is; a round one dips, as every disc does.
private struct WideKeyPress: ButtonStyle {
    let disc: Bool
    let fill: Color
    func makeBody(configuration: Configuration) -> some View {
        if disc { PressSpring().makeBody(configuration: configuration) }
        else { PressKey(fill: fill, under: fill == DS.pickInk ? DS.pickInk.opacity(0.5) : KeyFace.base).makeBody(configuration: configuration) }
    }
}

// MARK: - The paper
