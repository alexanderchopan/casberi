import SwiftUI

/// The slip's figure: the token leads, its dollars under it, whichever of the
/// two was typed.
struct MoveSlipWords: Equatable {
    let lead: String
    var sub: String? = nil

    /// "20 USDC" over "$20.00"; no price, no dollars.
    static func tokens(_ amount: String, _ symbol: String, price: Double?) -> MoveSlipWords? {
        guard !amount.isEmpty else { return nil }
        let usd = price.flatMap { p in p > 0 ? Decimal(string: amount).map { NSDecimalNumber(decimal: $0).doubleValue * p } : nil }
        return .init(lead: "\(MoveSentence.grouped(amount)) \(symbol)", sub: usd.map { MoveSentence.money($0) })
    }

    /// A swap leads with what comes back, over what it costs you. Until the
    /// price is in it says the token alone, never a figure made up.
    static func swap(gets: String?, buys: String?, paying amount: String, _ symbol: String, price: Double?) -> MoveSlipWords? {
        guard let paid = tokens(amount, symbol, price: price), let lead = gets ?? buys else { return nil }
        let gave = [paid.lead, paid.sub].compactMap { $0 }.joined(separator: ", ")
        return .init(lead: lead, sub: String(localized: "For \(gave)"))
    }
}

/// One end of the move: a mark standing on its own over the figure.
struct MoveSlipMark {
    var mark: MoveRowMark? = nil
    var face: AnyView? = nil
    var glyph: String? = nil

    var isEmpty: Bool { mark == nil && face == nil && glyph == nil }
}

/// **THE AMOUNT LEADS THE SLIP.** What goes where as two marks, then how much
/// at the one large size on the paper, its dollars under it. Every line under
/// it is a name and an answer. Before, From, To and Amount stood as three
/// rows of one size over the costs, and no one of them was the move. A slip
/// before it goes and the receipt after are the same drawing.
struct MoveSlipFigure: View {
    var from: MoveSlipMark? = nil
    var to: MoveSlipMark? = nil
    var words: MoveSlipWords? = nil
    var warn = false
    /// The amount's figure turns to dots while a proof is made.
    var cover: MovePrivateCover? = nil
    /// A stamp stands at the marks' end: their row stays though it is empty.
    var keepsMarks = false
    /// Changes the amount; nil is a figure that does not press.
    var act: (() -> Void)? = nil

    /// An end's mark: a circle standing on its own, the face ramp's `shelf`.
    static let markSize: CGFloat = DS.Face.shelf
    @Environment(\.moveHoldHides) private var hides

    private var marks: [MoveSlipMark] { [from, to].compactMap { $0 }.filter { !$0.isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s3) {
            if !marks.isEmpty || keepsMarks {
                HStack(spacing: DS.Space.s2) {
                    ForEach(Array(marks.enumerated()), id: \.offset) { i, m in
                        if i > 0 {
                            Image(systemName: "arrow.right")
                                .dsGlyph(.caption, weight: .semibold)
                                .cardInked(DS.textSecondary)
                                // Clear of the first mark's network badge.
                                .padding(.leading, DS.Space.s1)
                        }
                        drawn(m)
                    }
                }
                .frame(height: Self.markSize, alignment: .leading)
                .accessibilityHidden(true)
            }
            if let words {
                if let act {
                    Button {
                        act()
                        DSHaptic.selection()
                    } label: { figure(words).contentShape(Rectangle()) }
                        .buttonStyle(RowPress())
                        .accessibilityHint(Text("Changes the amount"))
                } else {
                    figure(words)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func drawn(_ m: MoveSlipMark) -> some View {
        if let face = m.face {
            face
        } else if let mark = m.mark {
            MoveRowMark(token: mark.token, network: mark.network, brand: mark.brand, size: Self.markSize, circular: true)
        } else if let glyph = m.glyph {
            Circle().fill(DS.fillFaint)
                .frame(width: Self.markSize, height: Self.markSize)
                .overlay { Image(systemName: glyph).dsGlyph(.body, weight: .semibold).foregroundStyle(DS.textPrimary) }
        }
    }

    private func figure(_ w: MoveSlipWords) -> some View {
        let ink = warn ? DS.attentionInk : DS.textPrimary
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if let cover, cover.drawn || hides {
                    MovePrivateDots(figure: w.lead, cover: cover, ink: ink, rung: .price40, of: hides ? w.lead.count + (w.sub?.count ?? 0) : nil)
                } else {
                    Text(verbatim: w.lead)
                        .dsText(.price40)
                        .foregroundStyle(ink)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            if let sub = w.sub {
                Group {
                    if hides, let cover {
                        // The dollars say the amount too: they go with it.
                        MovePrivateDots(figure: sub, cover: cover, ink: DS.textSecondary, rung: .label15,
                                        after: w.lead.count, of: w.lead.count + sub.count, ticks: false)
                    } else {
                        Text(verbatim: sub)
                            .dsText(.label15)
                            .foregroundStyle(DS.textSecondary)
                            .monospacedDigit()
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityValue(cover?.said ?? Text(verbatim: ""))
    }
}

/// One of the move's own lines on the slip: From, To, When. Its answer is
/// heavier than a cost's, and a tap changes it.
struct MoveSlipLine: View {
    let name: String
    let value: String
    var ink: Color = DS.textPrimary
    var disabled = false
    var remove: (() -> Void)? = nil
    var act: (() -> Void)? = nil
    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 1

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            if let act {
                Button {
                    act()
                    DSHaptic.selection()
                } label: { line.contentShape(Rectangle()) }
                    .buttonStyle(RowPress())
                    .disabled(disabled)
            } else {
                line
            }
            if let remove, !disabled {
                Button {
                    remove()
                    DSHaptic.selection()
                } label: {
                    Image(systemName: "xmark").dsGlyph(.caption, weight: .semibold)
                        .foregroundStyle(DS.textSecondary)
                        .frame(width: DS.Hit.min, height: MoveReceiptPaperMetrics.lineHeight, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Remove"))
            }
        }
    }

    private var line: some View {
        // On one line where both fit whole, else the answer under its name.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DS.Space.s2) {
                label.lineLimit(1)
                Spacer(minLength: DS.Space.s2)
                answer.lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 0) {
                label
                answer.fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, DS.Space.s1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, minHeight: MoveReceiptPaperMetrics.lineHeight * typeScale, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var label: some View {
        Text(verbatim: name).dsText(.body20).cardInked(DS.textSecondary)
    }

    private var answer: some View {
        Text(verbatim: value).dsText(.heading20).cardInked(ink).monospacedDigit()
    }
}

/// The slip's first line: the verb, small, and once it is over, when.
struct MoveSlipTitle: View {
    let title: String
    var at: Date? = nil

    var body: some View {
        Text(verbatim: [title, at.map { "\(FeedScreen.dayWord($0)), \($0.formatted(date: .omitted, time: .shortened))" }]
            .compactMap { $0 }.joined(separator: " · "))
            .dsText(.label15)
            .cardInked(DS.textSecondary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The stamp pressed on a slip that is over, at the marks' end.
struct MoveSlipStamp: View {
    let word: String
    @State private var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        MoveReceiptStamp(word: word, ink: DS.textPrimary)
            .scaleEffect(pressed ? 1 : 1.8)
            .opacity(pressed ? 1 : 0)
            .onAppear {
                guard !pressed else { return }
                withAnimation(reduceMotion ? nil : .easeIn(duration: 0.14).delay(0.3)) { pressed = true }
                // Felt as the stamp lands, as on a printed receipt, not as the slip appears.
                Task { @MainActor in
                    if !reduceMotion { try? await Task.sleep(for: .milliseconds(440)) }
                    DSHaptic.paper()
                }
            }
    }
}

extension MoveSlipWords {
    /// "USDC on Base", "DAI in Railgun": a token and where it is.
    static func at(_ token: String, _ place: String) -> String {
        MoveReceiptSteps.isPlace(place) ? String(localized: "\(token) in \(place)") : String(localized: "\(token) on \(place)")
    }

    /// The same, of a row's own "USDC · Base". Words after the dot are no
    /// place ("USDC · goes in as DAI"): a name opens on a capital.
    static func at(_ value: String) -> String {
        let parts = value.components(separatedBy: " · ")
        guard parts.count == 2 else { return value }
        return parts[1].first?.isLowercase == true ? parts.joined(separator: ", ") : at(parts[0], parts[1])
    }
}
