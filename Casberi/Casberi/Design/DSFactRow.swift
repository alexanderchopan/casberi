import SwiftUI

/// **THE FACT ROW — a fact with a sentence under it (2026-12-18, owner: "no
/// hand rolls").**
///
/// Three screens drew this by hand, one card from each other: Check's
/// reading row, Walletbeat's attribute row and L2BEAT's risk row. Each was a
/// name, a tag trailing on the name's baseline (a reading, a verdict, a
/// sentiment), and the source's own sentence under it, at three spacings
/// (2, 6 and 6) with two line caps (3 and none). This is the one anatomy:
///
///     name      body20 primary, wraps · tag on its first baseline, trailing
///     sentence  subhead15, secondary by default, wraps: never cut
///     below     anything the row adds after its sentence (a second reading,
///               a revision, a fold): the caller's, in the same column
///
/// The sentence is never capped. It is someone else's reasoning (L2BEAT's,
/// Walletbeat's), and a cut one ends mid-argument.
///
/// Like `DSPushRowLabel` it draws NO padding and NO background: a card, a
/// section and a sheet each own their insets. It holds the feed's head
/// (`DSFeed.headHeight`) so a name with no sentence is still a finger tall.
///
/// `name` and `sentence` are `Text`, never `String` — `DSSpecRow`'s choice:
/// a literal localizes, a source's words stay verbatim.
struct DSFactRow<Tag: View, Below: View>: View {
    let name: Text
    var sentence: Text? = nil
    /// The sentence's ink: secondary for the source's reasoning, tertiary
    /// where it is only the question asked (an unrated attribute).
    var sentenceTone: Color = DS.textSecondary
    /// `.heading20` where the fact heads a section of its own.
    var nameRung: DSTextStyle = .body20
    @ViewBuilder var tag: () -> Tag
    @ViewBuilder var below: () -> Below

    init(name: Text, sentence: Text? = nil,
         sentenceTone: Color = DS.textSecondary,
         nameRung: DSTextStyle = .body20,
         @ViewBuilder tag: @escaping () -> Tag,
         @ViewBuilder below: @escaping () -> Below) {
        self.name = name
        self.sentence = sentence
        self.sentenceTone = sentenceTone
        self.nameRung = nameRung
        self.tag = tag
        self.below = below
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s1) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
                name
                    .dsText(nameRung)
                    .foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: DS.Space.s2)
                tag()
            }
            if let sentence {
                sentence
                    .dsText(.subhead15)
                    .foregroundStyle(sentenceTone)
                    .fixedSize(horizontal: false, vertical: true)
            }
            below()
        }
        .frame(maxWidth: .infinity, minHeight: DSFeed.headHeight, alignment: .leading)
    }
}

extension DSFactRow where Below == EmptyView {
    /// A fact, its tag and its sentence: nothing under them.
    init(name: Text, sentence: Text? = nil,
         sentenceTone: Color = DS.textSecondary,
         nameRung: DSTextStyle = .body20,
         @ViewBuilder tag: @escaping () -> Tag) {
        self.init(name: name, sentence: sentence, sentenceTone: sentenceTone,
                  nameRung: nameRung, tag: tag) { EmptyView() }
    }
}

/// A fact row's tag when the tag is a word: the reading in its own ink
/// ("Falls short" in attention, a pass in secondary). Two lines at most,
/// set against the trailing edge, so a long reading wraps beside the name
/// rather than pushing it.
struct DSFactReading: View {
    let text: Text
    var ink: Color = DS.textSecondary

    var body: some View {
        text
            .dsText(.subhead15)
            .foregroundStyle(ink)
            .multilineTextAlignment(.trailing)
            .lineLimit(2)
    }
}
