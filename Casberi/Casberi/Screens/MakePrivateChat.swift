import SwiftUI

/// **MAKE SOMETHING PRIVATE: THE PRIVATE POCKET OPENS (owner, 2026-12-17:
/// "the pocket is the comparison"; spec `docs/specs/make-private-chat-spec.md`).**
/// The page leads with your Private pocket, its places as Move draws them.
/// Under it Casberi asks what you want to make private; your tap on a public
/// token is your answer. The places that do not take it leave the pocket, and
/// each one left says, under its name, what it earns. The choices under the
/// thread (Earns, How soon, Cost, Limits, Who you can pay) change those lines
/// in place, so the thread never grows. A tap on a place opens its own page,
/// the token in hand.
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
    /// **THE ANSWERS ARE SEND'S OWN LIST (owner, 2026-12-17: "why not have
    /// this look exactly like their list of tokens look in send", "or why not
    /// show token icons").** The same tokens as `tokens`, by network, each
    /// row Home's token row with its mark (`MoveTokenGrid`, prd §1910's one
    /// list). A row's act answers the thread.
    let places: [MoveTokenPlace]
    /// What you hold in each private place, as Send's To prints it beside
    /// the same place; none where nothing is held or balances are hidden.
    var held: [PrivatePlaces.Place: String] = [:]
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
    /// To Swap for TAC, Tacit's token, from a token Tacit does not take.
    let swapForTAC: (Token) -> Void
    /// To Security, where a co-signer is added (Tacit opens with one).
    let addCoSigner: () -> Void
    /// The rates are still being asked for.
    var ratesReading = false

    /// What each card's line answers: nil is Earns. Kept outside the view,
    /// so a place's page and its Back find it as it stood (the 2026-12-17
    /// walk: Cost picked, Railgun opened, Back came back on Earns).
    private var topic: PrivatePlaces.Question? {
        get { PrivateCompare.shared.chat }
        nonmutating set { PrivateCompare.shared.chat = newValue }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var token: Token? { chosen.flatMap { id in tokens.first { $0.id == id } } }

    /// **THE POCKET OPENS WHEN IT HAS SOMETHING TO SAY (owner, 2026-12-17).**
    /// Shut, it is Private and your total; a token answered raises the
    /// places that take it, each with its line. Shut too for a token off
    /// Ethereum or one no place takes: the thread says why.
    private var shown: [PrivatePlaces.Place] {
        guard let token, token.onEthereum else { return [] }
        return PrivatePlaces.takes(token.symbol, open: open)
    }

    var body: some View {
        MoveReceiptDeck(title: String(localized: "Make private"), inTray: true, back: leave, lines: { EmptyView() }, content: {
            ScrollViewReader { reader in
                MoveDeckScroll(spacing: DSBubble.gap) {
                    pocket
                    // What the cards' lines answer, under the cards they change.
                    if !shown.isEmpty {
                        topics.padding(.top, DS.Space.s1)
                    }
                    told(String(localized: "What do you want to make private?"))
                        .padding(.top, DS.Space.s3)
                    if let token {
                        // Your answer is the row you tapped, alone: Send's
                        // own row, and a tap on it brings the list back.
                        MoveTokenGrid(places: places.compactMap { p in
                            let mine = p.choices.filter { $0.id == token.id }
                            return mine.isEmpty ? nil : MoveTokenPlace(id: p.id, title: p.title, choices: mine)
                        })
                        .padding(.top, DS.Space.s2)
                        .accessibilityHint(Text("Choose another token"))
                        after(token)
                    } else if reading && tokens.isEmpty {
                        DSTypingBubble()
                    } else if tokens.isEmpty {
                        told(String(localized: "Your public account holds nothing yet."))
                    } else {
                        tokenReplies
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .onChange(of: chosen) { _, now in
                    // A new answer asks the cards' first question again.
                    if now != nil { topic = nil }
                    withAnimation(reduceMotion ? nil : DS.Motion.standard) { reader.scrollTo("end", anchor: .bottom) }
                }
            }
        }, word: { EmptyView() })
        .animation(reduceMotion ? nil : ReceiveDeck.open, value: chosen)
        .animation(reduceMotion ? nil : DS.Motion.standard, value: topic)
    }

    // MARK: - The pocket

    /// Your Private pocket, its front your private total, as Move draws it.
    private var pocket: some View {
        let places = shown
        let home = BalancePrivacy.shared.hidden ? nil : MoveMenuFigures.shared.home
        return ReceivePocket {
            ForEach(Array(places.enumerated()), id: \.element) { i, place in
                let figure = line(place)
                PrivatePlaceCard(place: place,
                                 line: figure ?? (ratesReading ? String(localized: "Reading") : String(localized: "Not read")),
                                 unread: figure == nil, held: held[place], first: i == 0,
                                 tap: { if let token { go(place, token) } })
                    // Each rises out of the pocket, from behind its front.
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 48)))
            }
            ReceiveTitleCard(String(localized: "Private"), figure: home?.privateUSD, alone: places.isEmpty)
        }
    }

    private func line(_ place: PrivatePlaces.Place) -> String? {
        guard let token else { return nil }
        return topic.map { PrivatePlaces.answer($0, place, symbol: token.symbol, read: read) }
            ?? PrivatePlaces.earns(place, symbol: token.symbol, read: read)
    }

    // MARK: - The thread

    /// Your public tokens as answers: Send's list, network first.
    private var tokenReplies: some View {
        MoveTokenGrid(places: places)
            .padding(.top, DS.Space.s2)
            .transition(arrives)
    }

    @ViewBuilder private func after(_ token: Token) -> some View {
        if !token.onEthereum {
            told(String(localized: "That \(token.symbol) is on \(token.network). Private places take it on Ethereum."))
            reply(String(localized: "Swap it to Ethereum")) { swap(token) }
        } else if PrivatePlaces.takes(token.symbol, open: open).isEmpty {
            told(String(localized: "No private place takes \(token.symbol)."))
            reply(String(localized: "Swap it")) { swap(token) }
        }
        // **TACIT, WHEN IT IS YOURS (owner, 2026-12-18).** A token neither
        // Tacit nor Starfish takes: Tacit is one swap away, said as what you
        // would hold. A Tacit account with no co-signer here: said, with the
        // way to add one, never left out unsaid.
        let sym = token.symbol.uppercased()
        if token.onEthereum, open.tacit, !PrivatePlaces.starfishTokens.contains(sym), sym != "ETH" {
            told(String(localized: "Tacit takes TAC and ETH."))
            reply(String(localized: "Swap it for TAC")) { swapForTAC(token) }
        }
        if token.onEthereum, open.tacitNeedsCoSigner, PrivatePlaces.starfishTokens.contains(sym) || sym == "ETH" {
            told(String(localized: "Tacit opens with a co-signer on this account."))
            reply(String(localized: "Add a co-signer")) { addCoSigner() }
        }
    }

    /// What the cards' lines answer: one choice, Earns first.
    private var topics: some View {
        PrivatePlaceTopics(topic: Binding(get: { PrivateCompare.shared.chat }, set: { PrivateCompare.shared.chat = $0 }))
            .transition(arrives)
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

/// The choice Send's Private rows answer, observed wherever it is read.
@MainActor @Observable final class PrivateCompare {
    static let shared = PrivateCompare()
    var send: PrivatePlaces.Question?
    /// Make private's thread's choice, standing while a place's page opens.
    var chat: PrivatePlaces.Question?
}

/// **ONE COMPARISON, WHEREVER YOU START (2026-12-17).** Earns, How soon,
/// Cost, Limits, Who you can pay: the choice that changes each private
/// place's line in place, on Make private's cards and on Send's Private rows
/// alike. Nil is Earns.
struct PrivatePlaceTopics: View {
    @Binding var topic: PrivatePlaces.Question?

    var body: some View {
        FlowLayout(spacing: DS.Space.s2) {
            chip(nil, String(localized: "Earns"))
            ForEach(PrivatePlaces.Question.allCases) { q in chip(q, q.words) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ q: PrivatePlaces.Question?, _ words: String) -> some View {
        Button {
            DSHaptic.selection()
            withAnimation(DS.Motion.standard) { topic = q }
        } label: { Chip(text: words, selected: topic == q) }
        .buttonStyle(PressSpring())
        .accessibilityAddTraits(topic == q ? [.isSelected] : [])
    }
}

/// One place in the Private pocket, as Move's Receive draws it shut: its
/// colour, mark and name, and under the name the line the topic asks for.
/// No Copy: here a tap opens the place's page. Its foot lies under the next
/// card, the last under the pocket's front.
private struct PrivatePlaceCard: View {
    let place: PrivatePlaces.Place
    let line: String?
    let unread: Bool
    /// What you hold there, at the row's end as Send's To has it.
    var held: String? = nil
    let first: Bool
    let tap: (() -> Void)?
    @ScaledMetric(relativeTo: .body) private var scaledOverlap: CGFloat = ReceiveDeck.minOverlap
    @ScaledMetric(relativeTo: .body) private var headHeight: CGFloat = 40
    private var overlap: CGFloat { max(scaledOverlap, ReceiveDeck.minOverlap) }

    private var tint: Color {
        switch place {
        case .aztec: ReceiveCardTint.aztec
        case .pools: ReceiveCardTint.pools
        case .railgun: ReceiveCardTint.railgun
        case .tacit: ReceiveCardTint.tacit
        // Tacit's second chain has no colour of its own: a step deeper than
        // Tacit's, so the two cards never read as one where they meet.
        case .starfish: Color(hex: "#d97a0c")
        }
    }

    var body: some View {
        Group {
            if let tap {
                Button(action: tap) { card }
                    .buttonStyle(PressSpring())
                    .accessibilityHint(Text("Opens \(place.name)"))
            } else {
                card
            }
        }
        .padding(.top, first ? 0 : -overlap)
    }

    private var card: some View {
        HStack(spacing: DS.Space.s3) {
            ReceiveMark(image: place.mark, side: ReceiveMark.cardSide)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: place.name)
                    .dsText(ReceivePlace<EmptyView>.nameRung)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let line {
                    Text(verbatim: line)
                        .dsText(.label15).monospacedDigit()
                        .foregroundStyle(unread ? DS.textTertiary : DS.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .contentTransition(.opacity)
                        .id(line)
                        .transition(.opacity)
                }
            }
            Spacer(minLength: DS.Space.s2)
            if let held {
                Text(verbatim: held)
                    .dsText(.label15).monospacedDigit()
                    .foregroundStyle(DS.textSecondary)
                    .lineLimit(1)
                    .accessibilityLabel(Text("You have \(held)"))
            }
        }
        .frame(minHeight: headHeight)
        .padding(.horizontal, DS.Space.s4)
        .padding(.top, DS.Space.s2)
        .padding(.bottom, DS.Space.s2 + overlap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint, in: RoundedRectangle(cornerRadius: DS.Radius.widget, style: .continuous))
        .contentShape(Rectangle())
        .environment(\.colorScheme, place == .railgun ? .dark : .light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [place.name, line].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(tap == nil ? [] : .isButton)
    }
}
