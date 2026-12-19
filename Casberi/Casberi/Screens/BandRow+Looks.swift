import SwiftUI

// **A SOURCE'S ROW LOOKS LIKE ITS APP (prd §1645).** `FeedLook` decides which
// look a row wears; this draws it, in the band's own lead, column and 44pt
// head, with Casberi's type and inks.
extension BandRow {

    /// The table's answer for this row. `authorHandle` is read only for the
    /// sources whose look needs it.
    var feedLook: FeedLook {
        guard !imageOnly, !moneyColumn else { return .plain }
        let source = thing.source
        let outcome = WorkStage.outcome(WorkStage.Row(
            source: source, sourceRef: thing.sourceRef, title: thing.title, tags: thing.tags,
            mark: thing.mark.rawValue, projectField: thing.authorHandle, hasPrice: thing.priceValue != nil))
        var facts = FeedLook.Facts(
            source: source,
            title: thing.title,
            tags: thing.tags,
            workOutcome: outcome.map { FeedLook.Status(word: $0.0, tone: FeedLook.Tone(rawValue: $0.1.rawValue) ?? .neutral) },
            hasPrice: thing.priceValue != nil)
        if FeedLook.handleSources.contains(source) {
            facts.authorHandle = thing.authorHandle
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
            HStack(alignment: .center, spacing: DS.Space.s3) {
                if groupedSource == nil { lookLead(look) }
                lookBody(look)
            }
            .foregroundStyle(DS.textPrimary)
            .frame(minHeight: DSFeed.headHeight)
            .accessibilityElement(children: .combine)
        }
    }

    private func lookLead(_ look: FeedLook) -> some View {
        leaderView
            .frame(width: DS.Mark.row, height: DS.Mark.row)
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
            case let .status(title, status):
                threadLine(Text(verbatim: underAsk(title, status.word).seamBound))
                if threadName?.asks != true { statusWord(status) }
            case let .review(title, _, _):
                threadLine(Text(verbatim: title.seamBound))
            case let .figure(title, figure, style):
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
        case let .status(title, status):
            Text(verbatim: Self.saidOnce(title, status.word))
                .dsText(.body20)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            statusWord(status)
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
        case let .figure(title, figure, style):
            Text(verbatim: title)
                .dsText(.body20)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            figureText(figure, style: style)
        }
    }

    @ViewBuilder
    private func figureText(_ figure: String, style: FeedLook.FigureStyle) -> some View {
        switch style {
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
