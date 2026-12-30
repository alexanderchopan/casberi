import SwiftUI

/// **RECEIVE'S QUESTIONS.** Two lines under the cards, in the cards' own
/// type: "From any wallet", and "Paid in" with a mark for each token a card
/// here takes. A tap asks, a second tap takes it back, and the two are asked
/// together. What is asked is heavy and white; once something is, the rest
/// steps back to grey, so the page reads as the question and its answer.
struct ReceiveAsks: View {
    let tokens: [String]
    @Binding var ask: ReceiveAsk

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                set { $0.anyWallet.toggle() }
            } label: {
                word(String(localized: "From any wallet"), on: ask.anyWallet)
                    .frame(minHeight: DS.Hit.min)
                    .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())
            .accessibilityAddTraits(ask.anyWallet ? .isSelected : [])
            .accessibilityHint(Text("Lights the places any wallet can pay"))
            if !tokens.isEmpty {
                HStack(spacing: DS.Space.s1) {
                    word(String(localized: "Paid in"), on: ask.token != nil)
                        .padding(.trailing, DS.Space.s1)
                        .accessibilityHidden(true)
                    ForEach(tokens, id: \.self) { symbol in
                        let on = ask.token == symbol
                        Button {
                            set { $0.token = on ? nil : symbol }
                        } label: {
                            AssetMark(name: symbol, size: DS.Mark.row)
                                // Not the one asked: it steps back with the words.
                                .opacity(ask.token == nil || on ? 1 : 0.35)
                                .frame(minWidth: DS.Hit.min, minHeight: DS.Hit.min)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressSpring())
                        .accessibilityLabel(Text("Paid in \(symbol)"))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func word(_ words: String, on: Bool) -> some View {
        Text(verbatim: words)
            .dsText(.body20)
            .fontWeight(on ? .semibold : nil)
            .foregroundStyle(on || ask.isEmpty ? DS.textPrimary : DS.textSecondary)
    }

    private func set(_ change: (inout ReceiveAsk) -> Void) {
        var next = ask
        change(&next)
        DSHaptic.selection()
        withAnimation(DS.Motion.standard) { ask = next }
    }
}
