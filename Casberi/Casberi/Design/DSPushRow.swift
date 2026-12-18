import SwiftUI

/// **THE PUSH ROW — a row that takes you somewhere, drawn once (prd §715,
/// 2026-09-13).**
///
/// `DSDoorRow` is the SHEET door (an 18pt icon column, no chevron). The row
/// with a chevron had no owner, so it was drawn by hand twenty-odd times at
/// seven glyph sizes (9, 10, 11, 12, 13, 14 and a text rung) on rows a person
/// moves between in two taps. This is the one anatomy: an optional leading
/// mark, a title, an optional quiet line under it, an optional trailing fact,
/// (the chevron is deleted, prd §1272).
///
/// It draws NO padding and NO background — a List row, a room card and a
/// sheet each own their own insets, and a template that guessed would be
/// overridden at every call site. It does hold ONE height: the feed row's
/// 44pt head (prd §1482), the tap minimum, so no push row is shorter than
/// the row beside it.
///
/// Titles are `Text`, never `String`, so a literal stays localizable and a
/// runtime string stays verbatim — the choice `DSSpecRow` made. A mark that
/// belongs to the words (a warning beside a name, a note glyph on the line)
/// rides inside them as `Text(Image(systemName:))`, not in a slot.
///
/// **THE TRAILING SLOT (2026-12-18, owner: "no hand rolls").** A row whose
/// end is a control of its own (the address book's star) puts it in
/// `trailing`, at the row's end after the fact. Empty by default, so every
/// row without one is the type it always was.
struct DSPushRowLabel<Leading: View, Trailing: View>: View {
    let title: Text
    var subtitle: Text? = nil
    var fact: Text? = nil
    /// The fact's ink — tertiary for a fact, the verb's own ink when the
    /// fact IS the row's verb (prd §746).
    var factTone: Color = DS.textTertiary
    var subtitleTone: Color = DS.textTertiary
    var tint: Color = DS.textPrimary
    /// A spinner stands where the chevron would.
    var busy = false
    /// `false` draws no chevron: the row is a fact, not a door (honesty rule —
    /// a chevron promises more behind the tap).
    var opens = true
    /// A short fact that must never truncate ("4m" beside a long preview):
    /// it takes its width before the words do.
    var factFits = false
    @ViewBuilder let leading: () -> Leading
    /// A control at the row's end, after the fact. Empty by default.
    @ViewBuilder let trailing: () -> Trailing
    /// Where rows are titles alone (Activity, prd §1497) a name is one line,
    /// as every row beside it is (§1818).
    @Environment(\.dsTitleOnly) private var titleOnly
    @Environment(\.dsThread) private var thread
    @Environment(\.dsThreadInside) private var inside
    @Environment(\.dsThreadInk) private var wordsInk
    @Environment(\.dsThreadTrailing) private var threadTrailing
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: Text, subtitle: Text? = nil, fact: Text? = nil,
         factTone: Color = DS.textTertiary,
         subtitleTone: Color = DS.textTertiary,
         tint: Color = DS.textPrimary, busy: Bool = false, opens: Bool = true,
         factFits: Bool = false,
         @ViewBuilder leading: @escaping () -> Leading,
         @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.fact = fact
        self.factTone = factTone
        self.subtitleTone = subtitleTone
        self.tint = tint
        self.busy = busy
        self.opens = opens
        self.factFits = factFits
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        if thread, !typeSize.isAccessibilitySize {
            // A thread's row (`DSThreadBubble`): the mark is the speaker,
            // the words and their fact stand in a bubble that hugs them.
            HStack(alignment: .bottom, spacing: DS.Space.s2) {
                if inside {
                    // Home: the mark inside, its app's name over the words
                    // (`DSThreadSpeaking`).
                    DSThreadSpeaking { leading() } words: { threadWords }
                        .modifier(DSThreadBubble())
                } else {
                    leading()
                    threadWords
                        .modifier(DSThreadBubble())
                }
            }
            // A margin, not a `Spacer`: a spacer took a share of the row and
            // wrapped a title that fit (`DSThreadBubble.lines`).
            .padding(threadTrailing ? .leading : .trailing, DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: threadTrailing ? .trailing : .leading)
            .contentShape(Rectangle())
        } else {
            plain
        }
    }

    /// A thread bubble's words and their fact.
    private var threadWords: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            title
                .lineSpacing(DSThreadBubble.leading)
                .dsText(.body20)
                .foregroundStyle(tint == DS.textPrimary ? wordsInk : tint)
                .lineLimit(DSThreadBubble.lines)
                .fixedSize(horizontal: false, vertical: true)
            DSPushRowTrail(fact: fact, factTone: factTone, busy: busy, opens: opens)
                .fixedSize()
            trailing()
        }
    }

    private var plain: some View {
        HStack(spacing: DS.Space.s3) {
            leading()
            VStack(alignment: .leading, spacing: 2) {
                title
                    .dsText(.body20)
                    .foregroundStyle(tint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    subtitle
                        .dsText(.subhead15)
                        .foregroundStyle(subtitleTone)
                        // One line under a one-line name (Activity's app
                        // rows, prd §1840).
                        .lineLimit(titleOnly ? 1 : nil)
                        .fixedSize(horizontal: false, vertical: !titleOnly)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: DS.Space.s2)
            DSPushRowTrail(fact: fact, factTone: factTone, busy: busy, opens: opens)
                // One line of name gives the fact its width first (prd §1818):
                // "+12" drew as an ellipsis beside a long name.
                .fixedSize(horizontal: factFits || titleOnly, vertical: false)
            trailing()
        }
        // **NO SHORTER THAN A FINGER (prd §1482):** the feed row's head
        // (`DSFeed.headHeight`), so a row with no line stands as tall as
        // one with, and a list of both keeps one pitch.
        // Where rows are titles alone (Home, Activity) the pitch is the
        // ledger's 40 (prd §1955, user: "make the rows on home be the same
        // height as those in holdings").
        .frame(minHeight: DSFeed.headHeight)
        .contentShape(Rectangle())
    }
}

extension DSPushRowLabel where Trailing == EmptyView {
    init(title: Text, subtitle: Text? = nil, fact: Text? = nil,
         factTone: Color = DS.textTertiary,
         subtitleTone: Color = DS.textTertiary,
         tint: Color = DS.textPrimary, busy: Bool = false, opens: Bool = true,
         factFits: Bool = false,
         @ViewBuilder leading: @escaping () -> Leading) {
        self.init(title: title, subtitle: subtitle, fact: fact, factTone: factTone,
                  subtitleTone: subtitleTone, tint: tint,
                  busy: busy, opens: opens, factFits: factFits,
                  leading: leading) { EmptyView() }
    }
}

extension DSPushRowLabel where Leading == EmptyView, Trailing == EmptyView {
    init(title: Text, subtitle: Text? = nil, fact: Text? = nil,
         factTone: Color = DS.textTertiary,
         subtitleTone: Color = DS.textTertiary,
         tint: Color = DS.textPrimary, busy: Bool = false, opens: Bool = true,
         factFits: Bool = false) {
        self.init(title: title, subtitle: subtitle, fact: fact, factTone: factTone,
                  subtitleTone: subtitleTone, tint: tint,
                  busy: busy, opens: opens, factFits: factFits) { EmptyView() }
    }
}

/// **The trailing end of a row: its fact, then the chevron (or a spinner).**
///
/// Public since prd §746, so a row with its own leading anatomy (the
/// catalogue's app row, a vibenet sub-account) ends exactly the way every push
/// row does. `init(verb:)` is where a verb that used to be a capsule lands:
/// the word in its own ink, then the chevron when it goes somewhere.
struct DSPushRowTrail: View {
    var fact: Text? = nil
    var factTone: Color = DS.textTertiary
    var busy = false
    var opens = true
    /// A mark in place of the chevron, for a row whose destination is worth
    /// naming — `arrow.up.right` for a door out of the app (prd §449's
    /// "am I leaving?"). Drawn in the fact's ink.
    var glyph: String? = nil

    var body: some View {
        HStack(spacing: DS.Space.s3) {
            if let fact {
                fact
                    .dsText(.subhead15)
                    .foregroundStyle(factTone)
                    // Never cut (owner, 2026-12-16): a long fact wraps.
                    .lineLimit(2)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if busy {
                DSSpinner()
            } else if let glyph {
                Image(systemName: glyph)
                    .dsGlyph(.caption)
                    .foregroundStyle(factTone)
                    .accessibilityHidden(true)
            }
            // NO CHEVRON (prd §1272, user: "lets continue going through the
            // list"): a Feed row is its own door, so a row in any list draws
            // none; `opens` stays the row's meaning for VoiceOver and its
            // callers. A door OUT of the app still names itself with its
            // glyph (`arrow.up.right`), above.
        }
    }
}

extension DSPushRowTrail {
    init(verb: RowVerb, busy: Bool = false) {
        self.init(fact: Text(LocalizedStringKey(verb.label)), factTone: verb.ink,
                  busy: busy, opens: verb.opens)
    }
}

/// `DSPushRowLabel` as a `Button`: whole-width target, a tap haptic, hover.
/// A `NavigationLink` site uses the label directly.
struct DSPushRow<Leading: View>: View {
    let title: Text
    var subtitle: Text? = nil
    var fact: Text? = nil
    var factTone: Color = DS.textTertiary
    var subtitleTone: Color = DS.textTertiary
    var tint: Color = DS.textPrimary
    var busy = false
    var opens = true
    let action: () -> Void
    @ViewBuilder let leading: () -> Leading

    init(title: Text, subtitle: Text? = nil, fact: Text? = nil,
         factTone: Color = DS.textTertiary,
         subtitleTone: Color = DS.textTertiary,
         tint: Color = DS.textPrimary, busy: Bool = false, opens: Bool = true,
         action: @escaping () -> Void, @ViewBuilder leading: @escaping () -> Leading) {
        self.title = title
        self.subtitle = subtitle
        self.fact = fact
        self.factTone = factTone
        self.subtitleTone = subtitleTone
        self.tint = tint
        self.busy = busy
        self.opens = opens
        self.action = action
        self.leading = leading
    }

    var body: some View {
        Button {
            DSHaptic.tap()
            action()
        } label: {
            DSPushRowLabel(title: title, subtitle: subtitle, fact: fact, factTone: factTone,
                           subtitleTone: subtitleTone,
                           tint: tint, busy: busy, opens: opens, leading: leading)
        }
        .buttonStyle(RowPress())
        .dsHover()
    }
}

extension DSPushRow where Leading == EmptyView {
    init(title: Text, subtitle: Text? = nil, fact: Text? = nil,
         factTone: Color = DS.textTertiary,
         subtitleTone: Color = DS.textTertiary,
         tint: Color = DS.textPrimary, busy: Bool = false, opens: Bool = true,
         action: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, fact: fact, factTone: factTone,
                  subtitleTone: subtitleTone, tint: tint,
                  busy: busy, opens: opens, action: action) { EmptyView() }
    }
}


/// A count-link: "See all 128 ›" beside a section label or under a list.
/// Eight hand-drawn copies at five chevron sizes before §715. A door is grey
/// with its chevron (prd §1385): the tint it wore read as a pick.
struct DSMoreLink: View {
    let title: Text
    var tint: Color = DS.textSecondary
    /// `false` draws no chevron: "Show fewer" folds in place, it goes nowhere.
    var opens = true
    let action: () -> Void

    var body: some View {
        Button {
            DSHaptic.selection()
            action()
        } label: {
            HStack(spacing: 3) {
                title
                    .dsText(.label15)
                    .monospacedDigit()
                    .lineLimit(1)
                if opens {
                    Image(systemName: "chevron.right")
                        .dsGlyph(.tick, weight: .bold)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(tint)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .dsHover()
    }
}
