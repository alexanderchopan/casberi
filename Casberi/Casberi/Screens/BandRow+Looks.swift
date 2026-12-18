import SwiftUI

// **A SOURCE'S ROW LOOKS LIKE ITS APP (prd §1645).** `FeedLook` decides which
// look a row wears; this draws it, in the band's own lead, column and 44pt
// head, with Casberi's type and inks. A look carries its second line on
// purpose — a sender over a subject, a post's words, a repository — so the
// Feed's title-only rule (§1497) does not reach it.
extension BandRow {

    /// The table's answer for this row. Each source's fields are read only
    /// for that source, so a row of any other app pays nothing here, and
    /// `content` is touched only by the sources whose fact lives in it.
    var feedLook: FeedLook {
        guard !imageOnly, !moneyColumn else { return .plain }
        let source = thing.source
        let social = FeedLook.postSources.contains(source)
        let outcome = WorkStage.outcome(WorkStage.Row(
            source: source, sourceRef: thing.sourceRef, title: thing.title, tags: thing.tags,
            mark: thing.mark.rawValue, projectField: thing.authorHandle, hasPrice: thing.priceValue != nil))
        let isAgent = thing.kind == .chat && AgentSheet.assistant(for: source) != nil
        let calendar = source == "Calendar"
        let handled = FeedLook.handleSources.contains(source)
        // The facts list is a decode: read it only for the source whose look
        // needs one.
        let factList = calendar ? thing.factList : []
        var facts = FeedLook.Facts(
            source: source,
            kind: thing.kind.rawValue,
            title: source == "GitHub" ? TitleSeam.split(thing.title).name : thing.title,
            content: isAgent || FeedLook.contentSources.contains(source)
                || FeedLook.isCloudSession(thing.sourceRef) ? thing.content : "",
            tags: thing.tags,
            mark: thing.mark.rawValue,
            sourceRef: thing.sourceRef,
            isAgent: isAgent,
            postText: social ? thing.postText : nil,
            author: social ? SocialRoomSource.author(of: thing) : nil,
            socialContext: social ? thing.socialContext : nil,
            contextLabel: social ? SocialThread.contextLabel(for: thing) : nil,
            mailSender: FeedLook.mailSources.contains(source) ? mailSender : nil,
            workOutcome: outcome.map { FeedLook.Status(word: $0.0, tone: FeedLook.Tone(rawValue: $0.1.rawValue) ?? .neutral) },
            hasPrice: thing.priceValue != nil)
        if calendar {
            facts.start = thing.capturedAt
            facts.end = thing.endAt
            facts.allDay = factList.contains { $0.action == .allDay }
            facts.cancelled = factList.contains { $0.action == .state && $0.value == String(localized: "Cancelled") }
        }
        if handled {
            facts.authorHandle = thing.authorHandle
            facts.summary = thing.summary
            facts.dueAt = thing.dueAt
        }
        return FeedLook.of(facts)
    }

    @ViewBuilder
    func lookRow(_ look: FeedLook) -> some View {
        if thread, !typeSize.isAccessibilitySize {
            // A thread's row (Home, `dsThread`): the lead outside, one line
            // in a told bubble that hugs it, as `DSFeedRow`'s thread branch.
            HStack(alignment: .bottom, spacing: DS.Space.s2) {
                if threadInside, groupedSource == nil {
                    // Home: the mark inside, its app's name over the words
                    // (`DSThreadSpeaking`).
                    DSThreadSpeaking { lookLead(look) } words: { threadBody(look) }
                        .modifier(DSThreadBubble())
                } else {
                    if groupedSource == nil { lookLead(look) }
                    threadBody(look)
                        .modifier(DSThreadBubble())
                }
            }
            // A margin, not a `Spacer`: a spacer took a share of the row and
            // wrapped a title that fit (`DSThreadBubble.lines`).
            .padding(.trailing, DS.Space.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(DS.textPrimary)
            .accessibilityElement(children: .combine)
        } else {
            HStack(alignment: look.isTall ? .top : .center, spacing: DS.Space.s3) {
                if groupedSource == nil { lookLead(look) }
                lookBody(look)
            }
            .foregroundStyle(DS.textPrimary)
            .frame(minHeight: DSFeed.headHeight)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func lookLead(_ look: FeedLook) -> some View {
        if case let .file(_, type, _) = look {
            FileTypeMark(type: type)
        } else if case let .session(_, _, state?) = look {
            SessionStateMark(tone: state.tone)
                .frame(width: DS.Mark.row, height: DS.Mark.row)
        } else {
            leaderView
                .frame(width: DS.Mark.row, height: DS.Mark.row)
        }
    }

    /// A look's one line, for a thread's bubble: its title, and the state
    /// or figure the look carries at the edge. The second line stays on the
    /// thing's sheet (Home is titles, prd §1497).
    @ViewBuilder
    private func threadBody(_ look: FeedLook) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Space.s2) {
            switch look {
            case .plain:
                EmptyView()
            case .agentAsk(let question):
                threadLine(Text(verbatim: question))
            case let .session(title, _, state):
                threadLine(Text(verbatim: title.seamBound))
                if let state, groupedSource != nil { statusWord(state) }
            case let .post(name, _, words):
                threadLine(Text(verbatim: name + ": " + words.seamBound))
            case let .mail(who, what), let .byline(who, what):
                threadLine(Text(verbatim: who + ": " + what.seamBound))
            case let .code(title, _, state):
                threadLine(Text(verbatim: underAsk(title, state?.word).seamBound))
                if let state, threadName?.asks != true { statusWord(state) }
            case let .file(name, _, _):
                threadLine(Text(verbatim: name))
                    .truncationMode(.middle)
            case let .status(title, status):
                threadLine(Text(verbatim: underAsk(title, status.word).seamBound))
                if threadName?.asks != true { statusWord(status) }
            case let .event(title, _, _, _, _, cancelled):
                threadLine(Text(verbatim: title.seamBound))
                    .foregroundStyle(cancelled ? DS.textTertiary : DS.textPrimary)
                    .strikethrough(cancelled, color: DS.textTertiary)
            case let .review(title, _, _):
                threadLine(Text(verbatim: title.seamBound))
            case let .figure(title, _, figure, style):
                // An ask whose title is only its state says it once.
                threadLine(Text(verbatim: threadName?.asks == true && threadName?.name == title ? "" : title.seamBound))
                figureText(figure, style: style)
            }
        }
    }

    /// A title under a name that already says what it asks gives up the
    /// clause that repeats it; anywhere else, only the state's own word.
    private func underAsk(_ title: String, _ word: String?) -> String {
        let once = Self.saidOnce(title, word)
        guard let threadName, threadName.asks else { return once }
        return HomeMessage.under(threadName.name, once)
    }

    private func threadLine(_ text: Text) -> some View {
        text
            .lineSpacing(DSThreadBubble.leading)
            .dsText(.body20)
            .lineLimit(DSThreadBubble.lines)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func lookBody(_ look: FeedLook) -> some View {
        switch look {
        case .plain:
            EmptyView()
        case .agentAsk(let question):
            DSChatBubble(feedText: question, fromSelf: true)
        case let .session(title, line, state):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .dsText(.body20)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if !line.isEmpty, !titleOnly {
                    Text(verbatim: line)
                        .dsText(.body20)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Said once: where the row leads with the state's glyph (and its
            // page heads it with the state's word) the edge stays empty; under
            // an app header, which draws no lead, the word says it.
            if let state, groupedSource != nil { statusWord(state) }
        case let .post(name, context, words):
            VStack(alignment: .leading, spacing: 2) {
                (Text(verbatim: name).fontWeight(.semibold)
                 + Text(verbatim: context.map { " · " + $0 } ?? "").foregroundStyle(DS.textSecondary))
                    .dsText(.body20)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: words)
                    .dsText(.body20)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case let .mail(who, what), let .byline(who, what):
            // A publication over its headline is mail's look (prd §1648).
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: who)
                    .dsText(.body20).fontWeight(.semibold)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: what)
                    .dsText(.body20)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case let .code(title, place, state):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: Self.saidOnce(title, state?.word))
                    .dsText(.body20)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                // Activity is titles (prd §1497, §1818): the place stood
                // under this one row and no other.
                if !titleOnly {
                    Text(verbatim: place)
                        .dsText(.subhead15).monospaced()
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let state { statusWord(state) }
        case let .file(name, _, size):
            Text(verbatim: name)
                .dsText(.body20)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let size {
                Text(verbatim: size)
                    .dsText(.subhead15).monospacedDigit()
                    .foregroundStyle(DS.textSecondary)
            }
        case let .status(title, status):
            Text(verbatim: Self.saidOnce(title, status.word))
                .dsText(.body20)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            statusWord(status)
        case let .event(title, start, end, allDay, place, cancelled):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .dsText(.body20)
                    .foregroundStyle(cancelled ? DS.textTertiary : DS.textPrimary)
                    .strikethrough(cancelled, color: DS.textTertiary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                eventLine(start: start, end: end, allDay: allDay, place: place, cancelled: cancelled)
                    .dsText(.subhead15)
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case let .review(title, by, stars):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .dsText(.body20)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let by {
                    Text(verbatim: by)
                        .dsText(.subhead15)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 1) {
                ForEach(0..<5, id: \.self) { i in
                    Image(systemName: "star.fill")
                        .dsGlyph(.caption, weight: .regular)
                        .foregroundStyle(i < stars ? DS.textPrimary : DS.fillStrong)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(stars) of 5 stars"))
        case let .figure(title, line, figure, style):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .dsText(.body20)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let line {
                    Text(verbatim: line)
                        .dsText(.subhead15)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            figureText(figure, style: style)
        }
    }

    /// "14:00–15:00 · Studio 3", "All day", or "Cancelled · 12:30" with the
    /// word in its ink. The hours are the time the row is about, so they
    /// stand in the primary ink, the place after them in the line's.
    private func eventLine(start: Date, end: Date?, allDay: Bool, place: String?, cancelled: Bool) -> Text {
        let clock = Date.FormatStyle(date: .omitted, time: .shortened)
        let hours: String = allDay ? String(localized: "All day")
            : end.map { "\(start.formatted(clock))–\($0.formatted(clock))" } ?? start.formatted(clock)
        var out = cancelled
            ? Text(String(localized: "Cancelled")).fontWeight(.semibold).foregroundStyle(DS.destructiveInk)
                + Text(verbatim: " · " + hours)
            : Text(verbatim: hours).fontWeight(.semibold).foregroundStyle(DS.textPrimary)
        if let place { out = out + Text(verbatim: " · " + place) }
        return out
    }

    @ViewBuilder
    private func figureText(_ figure: String, style: FeedLook.FigureStyle) -> some View {
        switch style {
        case .bold:
            Text(verbatim: figure)
                .dsText(.body20).fontWeight(.semibold).monospacedDigit()
                .lineLimit(1)
        case .code:
            Text(verbatim: figure)
                .dsText(.body20).monospaced()
                .lineLimit(1)
        case .quiet:
            Text(verbatim: figure)
                .dsText(.subhead15).monospacedDigit()
                .foregroundStyle(DS.textSecondary)
                .lineLimit(1)
        case .attention:
            Text(verbatim: figure)
                .dsText(.subhead15).fontWeight(.semibold).monospacedDigit()
                .foregroundStyle(DS.attentionInk)
                .lineLimit(1)
        }
    }

    /// A status WORD takes its ink (§1004): red broke, amber waits on you,
    /// green landed, a word with no verdict stays grey.
    private func statusWord(_ status: FeedLook.Status) -> some View {
        Text(verbatim: status.word)
            .dsText(.label15)
            .foregroundStyle(Self.ink(status.tone))
            // "Subscription cancelled" is wider than its slot: it wraps.
            .lineLimit(2)
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// **A STATE IS SAID ONCE (prd §1818).** A bridge leads its title with
    /// the state so a clamp cannot cut it ("Regressed · quillmark-web"), and
    /// the row draws the same word at the right. Where the two match, the
    /// title gives its clause up. Display only: the stored title is unchanged.
    static func saidOnce(_ title: String, _ word: String?) -> String {
        FeedLook.saidOnce(title, word)
    }

    static func ink(_ tone: FeedLook.Tone) -> Color {
        switch tone {
        case .failed:  DS.destructiveInk
        case .waiting: DS.attentionInk
        case .landed:  DS.confirmInk
        case .neutral: DS.textSecondary
        }
    }
}

extension FeedLook {
    /// A look whose words run past one line stands its lead at the top.
    var isTall: Bool {
        switch self {
        case .post, .mail, .code, .byline, .session: true
        default: false
        }
    }
}

/// A live Claude Code session leads with its state, not the app's mark: the
/// page already names the app, and what you need to know is whether it waits
/// on you, is working, or broke. A finished session keeps the app's mark.
struct SessionStateMark: View {
    let tone: FeedLook.Tone

    var body: some View {
        switch tone {
        case .neutral:
            DSSpinner(size: .small)
        case .waiting:
            Image(systemName: "exclamationmark.bubble.fill")
                .dsGlyph(.body)
                .foregroundStyle(DS.attention)
        case .failed:
            Image(systemName: "xmark.octagon.fill")
                .dsGlyph(.body)
                .foregroundStyle(DS.destructive)
        case .landed:
            Image(systemName: "checkmark.circle")
                .dsGlyph(.body)
                .foregroundStyle(DS.textSecondary)
        }
    }
}

/// A file's type as Finder shows it (prd §1645): a page with its extension,
/// at the row lead's size. Drawn, never an app's artwork.
struct FileTypeMark: View {
    let type: String

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: DS.Radius.mark, style: .continuous)
                .fill(DS.fillStrong)
                .frame(width: DS.Mark.row * 0.8, height: DS.Mark.row)
            Text(verbatim: type)
                .dsText(.dockCaption10).fontWeight(.heavy)
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.bottom, DS.Space.s1)
                .frame(width: DS.Mark.row * 0.8)
        }
        .frame(width: DS.Mark.row, height: DS.Mark.row)
        .accessibilityHidden(true)
    }
}
