import SwiftUI

/// **MAKE SOMETHING PRIVATE, AS A THREAD (owner, 2026-12-17: "in move if you
/// click make something private its like a question of what you want to make
/// private"; spec `docs/specs/make-private-chat-spec.md`).** Casberi asks what
/// you want to make private; your tap on a public token is your answer; the
/// places that take it answer what each earns, side by side; each question
/// you tap after (How soon? What does it cost?) is answered the same way, one
/// figure per place. A tap on a place opens its own page, the token in hand.
///
/// No model writes these lines: they are `PrivatePlaces`' facts and the rates
/// read live. Nothing is picked or called best; places stand A–Z.
struct MakePrivateChat: View {
    /// One public token, as Move's From lists it.
    struct Token: Identifiable, Equatable {
        let id: String
        let symbol: String
        let network: String
        let onEthereum: Bool
        /// "$120", or the amount where there is no price.
        let figure: String
    }

    let tokens: [Token]
    /// Holdings are still being read: the question waits with a typing bubble.
    let reading: Bool
    /// The token answered, by id; nil asks.
    @Binding var chosen: String?
    let open: PrivatePlaces.Open
    let read: PrivatePlaces.Read
    /// Your answer: the token goes in hand (Send's `with`).
    let pick: (Token) -> Void
    let go: (PrivatePlaces.Place, Token) -> Void
    /// To Swap, the token in hand: off Ethereum, or a token no place takes.
    let swap: (Token) -> Void
    let leave: () -> Void
    /// The rates are still being asked for.
    var ratesReading = false

    @State private var asked: [PrivatePlaces.Question] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var token: Token? { chosen.flatMap { id in tokens.first { $0.id == id } } }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Make private"), inTray: true, back: leave, lines: { EmptyView() }, content: {
            ScrollViewReader { reader in
                MoveDeckScroll(spacing: DSBubble.gap) {
                    told(String(localized: "What do you want to make private?"))
                    if let token {
                        yours(token.onEthereum ? token.symbol : String(localized: "\(token.symbol) on \(token.network)")) {
                            withAnimation(DS.Motion.standard) { chosen = nil; asked = [] }
                        }
                        .accessibilityHint(Text("Choose another token"))
                        answers(for: token)
                    } else if reading && tokens.isEmpty {
                        DSTypingBubble()
                    } else if tokens.isEmpty {
                        told(String(localized: "Your public account holds nothing yet."))
                    } else {
                        tokenReplies
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .onChange(of: asked.count) { _, _ in
                    withAnimation(reduceMotion ? nil : DS.Motion.standard) { reader.scrollTo("end", anchor: .bottom) }
                }
                .onChange(of: chosen) { _, _ in
                    withAnimation(reduceMotion ? nil : DS.Motion.standard) { reader.scrollTo("end", anchor: .bottom) }
                }
            }
        }, word: { EmptyView() })
        .animation(reduceMotion ? nil : DS.Motion.standard, value: chosen)
        .animation(reduceMotion ? nil : DS.Motion.standard, value: asked)
    }

    // MARK: - The thread

    /// Your public tokens as answers, largest first, each on your side.
    private var tokenReplies: some View {
        VStack(alignment: .trailing, spacing: DS.Space.s2) {
            ForEach(tokens) { t in
                DSBubbleChip(words: t.onEthereum ? t.symbol : String(localized: "\(t.symbol) on \(t.network)"),
                             figure: t.figure, on: false) {
                    chosen = t.id
                    asked = []
                    pick(t)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .transition(arrives)
    }

    @ViewBuilder private func answers(for token: Token) -> some View {
        let places = PrivatePlaces.takes(token.symbol, open: open)
        if !token.onEthereum {
            told(String(localized: "That \(token.symbol) is on \(token.network). Private places take it on Ethereum."))
            reply(String(localized: "Swap it to Ethereum")) { swap(token) }
        } else if places.isEmpty {
            told(String(localized: "No private place takes \(token.symbol)."))
            reply(String(localized: "Swap it")) { swap(token) }
        } else {
            placesBubble(PrivatePlaces.lead(nil, symbol: token.symbol, count: places.count), places: places, token: token) {
                PrivatePlaces.earns($0, symbol: token.symbol, read: read)
            }
            ForEach(asked) { q in
                yours(q.words, act: nil)
                placesBubble(PrivatePlaces.lead(q, symbol: token.symbol, count: places.count), places: places, token: token) {
                    PrivatePlaces.answer(q, $0, symbol: token.symbol, read: read)
                }
            }
            let left = PrivatePlaces.Question.allCases.filter { !asked.contains($0) }
            if !left.isEmpty {
                VStack(alignment: .trailing, spacing: DS.Space.s2) {
                    ForEach(left) { q in
                        DSBubbleChip(words: q.words, on: false) { asked.append(q) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .transition(arrives)
            }
        }
    }

    /// Casberi's bubble: a lead line, then one row per place, its figure.
    /// A row opens the place's page.
    private func placesBubble(_ lead: String, places: [PrivatePlaces.Place], token: Token,
                              figure: @escaping (PrivatePlaces.Place) -> String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: lead)
                .dsText(.body20)
                .foregroundStyle(DS.textSecondary)
                .padding(.bottom, DS.Space.s1)
            // One layout for the whole answer: every figure at the edge, or,
            // where one does not fit, every figure under its name.
            ViewThatFits(in: .horizontal) {
                rows(places, token: token, stacked: false, figure: figure)
                rows(places, token: token, stacked: true, figure: figure)
            }
        }
        .padding(.horizontal, DSThreadBubble.padH)
        .padding(.vertical, DSThreadBubble.padV + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSBubble.quiet, in: DSBubble.told(DSThreadBubble.radius))
        .accessibilityElement(children: .contain)
        .transition(arrives)
    }

    private func rows(_ places: [PrivatePlaces.Place], token: Token, stacked: Bool,
                      figure: @escaping (PrivatePlaces.Place) -> String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(places) { place in
                Button { go(place, token) } label: {
                    PlaceAnswer(place: place, figure: figure(place) ?? (ratesReading ? String(localized: "Reading") : String(localized: "Not read")),
                                unread: figure(place) == nil, stacked: stacked)
                }
                .buttonStyle(RowPress())
                .accessibilityHint(Text("Opens \(place.name)"))
            }
        }
    }

    private func told(_ words: String) -> some View {
        Text(verbatim: words)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.quiet, in: DSBubble.told(DSThreadBubble.radius))
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(arrives)
    }

    /// What you said, on your side. A tap on your token takes it back.
    @ViewBuilder private func yours(_ words: String, act: (() -> Void)?) -> some View {
        let bubble = Text(verbatim: words)
            .dsText(.body20)
            .foregroundStyle(DS.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DSThreadBubble.padH)
            .padding(.vertical, DSThreadBubble.padV)
            .background(DSBubble.lifted, in: DSBubble.reply(DSThreadBubble.radius))
        Group {
            if let act {
                Button(action: act) { bubble }.buttonStyle(PressSpring())
            } else {
                bubble
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .transition(arrives)
    }

    /// A verb you can answer with, in Move's pink.
    private func reply(_ word: String, act: @escaping () -> Void) -> some View {
        DSReplyBubble(word: word, action: act)
            // The bubble hides itself from VoiceOver; its words are said here.
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: word))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { act() }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .transition(arrives)
    }

    private var arrives: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8))
    }
}

/// One place's row in an answer: its mark and name, its figure at the
/// trailing edge, as Move's lists draw a place; `stacked`, the figure under
/// the name, whole (the answer's rows did not all fit one line).
private struct PlaceAnswer: View {
    let place: PrivatePlaces.Place
    let figure: String
    let unread: Bool
    let stacked: Bool

    var body: some View {
        Group {
            if stacked {
                VStack(alignment: .leading, spacing: 2) { name; value }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, DS.Space.s1)
            } else {
                HStack(spacing: DS.Space.s2) {
                    name
                    Spacer(minLength: DS.Space.s3)
                    value.lineLimit(1).fixedSize()
                }
            }
        }
        .frame(minHeight: DS.Hit.min)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(place.name), \(figure)"))
        .accessibilityAddTraits(.isButton)
    }

    private var name: some View {
        HStack(spacing: DS.Space.s2) {
            DSPlaceMark(mark: place.mark)
            Text(verbatim: place.name).dsText(.body20).foregroundStyle(DS.textPrimary).lineLimit(1)
        }
    }

    private var value: some View {
        Text(verbatim: figure)
            .dsText(.body20)
            .foregroundStyle(unread ? DS.textTertiary : DS.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
