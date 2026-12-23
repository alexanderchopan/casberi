import SwiftUI

/// **A NOTE IS SOMETHING YOU SAID (owner, 2026-12-22: the Notes page
/// "looks dated and like not part of the app").** On the phone each note is
/// a bubble on your side, as Home's own are: it hugs its words, in the app's
/// type, a voice note led by its wave. This retires New York for the list
/// (`dsYourWords`, which the open note keeps) and the lead box that drew the
/// newest note as a headline over the rest. No day and no age, as before
/// (prd §969, 2026-12-05): newest first says the order.
struct NoteBubbleRow: View {
    let thing: Thing

    /// How far a bubble stays from the other side, so it reads as yours.
    static let otherSide: CGFloat = DS.Space.s8

    private var length: String? {
        guard thing.kind == .voice,
              let seconds = VoiceLength.seconds(from: thing.capturedAt, to: thing.endAt)
        else { return nil }
        return VoiceLength.label(seconds)
    }

    private var said: String? {
        NotePreview.line(title: thing.title, content: thing.content,
                         isVoice: thing.kind == .voice,
                         isLocked: NoteLock.isLocked(thing),
                         from: Highlight.originTitle(of: thing),
                         length: length)
    }

    var body: some View {
        if thing.isLive { live }
    }

    private var live: some View {
        VStack(alignment: .leading, spacing: DS.Space.hair) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                if thing.kind == .voice {
                    Image(systemName: "waveform")
                        .dsGlyph(.body, weight: .medium)
                        .foregroundStyle(DS.textSecondary)
                        .accessibilityHidden(true)
                }
                Text(verbatim: StoredTitle.said(thing.title))
                    .lineSpacing(0)
                    .dsText(.body20)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(DSThreadBubble.lines)
                    .multilineTextAlignment(.leading)
            }
            if let said {
                Text(verbatim: said)
                    .dsText(.subhead15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
            if thing.previewImageData != nil {
                PhotoWell(thing: thing, size: DS.Mark.tile)
                    .padding(.top, DS.Space.s1)
            }
        }
        .noteBubble()
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The bubble a note stands in on the Notes page, on your side: a note of
    /// its own (`NoteBubbleRow`) and a note on a thing (`AttachedNoteRows`).
    func noteBubble() -> some View {
        padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            // A step under the page's own acts (Record, New note), which are
            // `lifted`: what you said is quieter than what you can do.
            .background(DSBubble.quiet, in: DSBubble.says(DSThreadBubble.radius, yours: true, run: .init()))
            .padding(.leading, NoteBubbleRow.otherSide)
            // To the bar's edge, which stands at the cards' margin.
            .padding(.trailing, HomeSlipPaper.margin - DSRoomChassis.rowInset)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
