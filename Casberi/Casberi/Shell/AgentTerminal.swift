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
            .frame(width: compact ? height : nil,
                   height: height)
            .background(wash, in: shape)
            .contentShape(shape)
            .dsHover()
        }
        .buttonStyle(PressSpring())
        .accessibilityLabel(title ?? spoken ?? (glyph.map { _ in String(localized: "Record a voice note") } ?? ""))
    }

    private var height: CGFloat { slim ? Self.slimSide : Self.side }
    static let slimSide: CGFloat = 56

    private var shape: AnyShape {
        compact ? AnyShape(Circle()) : AnyShape(Capsule(style: .continuous))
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

// MARK: - The paper

/// YOUR QUESTION, AS A BUBBLE.
///
/// An earlier pass folded it to a 12pt "You asked" caption on the reasoning that you
/// wrote it and already know what it says. True, and beside the point: what a
/// caption cannot do is say WHOSE WORDS THESE ARE. Reported 2026-09-03 — "it is
/// confusing what text is what" — over a screen holding a grey question, a
/// grey destination line and a grey reply, none of which announced its author.
///
/// A bubble is the one convention every person on a phone already reads
/// without being taught, and using it HERE costs nothing that the caption was
/// protecting: the surface is still not a chat, because there is exactly one
/// bubble and it is always yours. The agent's words never take one — they are
/// set on the paper, at the display rung, which is what keeps the answer the
/// subject and the question the label.
///
/// Trailing-aligned and raised, so authorship reads from the SHAPE before a
/// word is read.
struct AgentAskedCaption: View {
    let question: String

    var body: some View {
        HStack {
            Spacer(minLength: DS.Space.s6)
            Text(question)
                .dsText(.body20)
                .foregroundStyle(DS.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DS.Space.s3)
                .padding(.vertical, DS.Space.s2)
                .background(DS.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.sheet,
                                                                   style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("You asked: \(question)")
    }
}

/// The agent's written reply, in a bubble of its own.
///
/// An earlier pass set a reply as the SCREEN — first sentence at the display rung, the
/// rest below it — and the device verdict was that the question, the
/// destination line and the reply were three greys with nothing saying whose
/// words were whose ("it is confusing what text is what", 2026-09-03). The
/// answer is the same one the question got: **a bubble**, the one convention
/// every person on a phone already reads without being taught.
///
/// LEADING, where the question's is trailing. That single mirror is what makes
/// authorship legible before a word is read, and it is why both sides needed
/// one — a lone bubble says "somebody said this" and not who.
///
/// The lead/rest split survives INSIDE it and still earns its harness: the
/// first sentence is white and heavier, what follows is secondary and a rung
/// down. What changed is the scale — a 40pt headline inside a bubble is a
/// poster in an envelope, and the bubble is now what separates the voices, so
/// the type no longer has to do that job alone.
struct AgentProseAnswer: View {
    let text: String
    /// A failure is an answer and wears this same anatomy, with one colour
    /// swapped. Amber, never red: a refused key and an unreachable host are
    /// things to fix, not damage that has been done.
    var attention = false

    var body: some View {
        let parts = AgentReply.split(text)
        HStack {
            VStack(alignment: .leading, spacing: DS.Space.s2) {
                if !parts.lead.isEmpty {
                    Text(parts.lead)
                        .dsText(.heading24)
                        .foregroundStyle(attention ? DS.attentionInk : DS.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !parts.rest.isEmpty {
                    Text(parts.rest)
                        .dsText(.reading20)
                        .foregroundStyle(DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, DS.Space.s3)
            .padding(.vertical, DS.Space.s3)
            .background(DS.surfaceRaised,
                        in: RoundedRectangle(cornerRadius: DS.Radius.sheet, style: .continuous))
            .textSelection(.enabled)
            Spacer(minLength: DS.Space.s8)
        }
    }
}
