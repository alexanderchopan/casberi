import SwiftUI

/// What stands for someone you can pay, or for a way to pay them.
enum SendToFace: Hashable {
    /// A place's or an app's own logo, by its image.
    case image(String)
    /// An address: the face the app draws for it everywhere.
    case person(String)
    /// A company or a tag, known by its name.
    case named(String)
    /// An act, bare, in Move's pink.
    case glyph(String)
    /// An act standing in a mark's place on a card.
    case disc(String)
}

struct SendToMark: View {
    let face: SendToFace
    /// Its part of a list face's size: whole in a row, less where several
    /// share one mark's room on a card.
    var share: CGFloat = 1
    private var side: CGFloat { DS.Face.list * share }

    var body: some View {
        Group {
            switch face {
            case .image(let name): ReceiveMark(image: name, side: side)
            case .person(let address): WalletFace(address: address, size: side, circular: true)
            case .named(let name): MoveRowMark(token: name, size: side)
            case .glyph(let symbol):
                Image(systemName: symbol).dsGlyph(.title, weight: .semibold).foregroundStyle(DS.moveInk)
            case .disc(let symbol):
                Circle().fill(DS.fillStrong)
                    .overlay { Image(systemName: symbol).dsGlyph(.body, weight: .semibold).foregroundStyle(DS.moveInk) }
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// **SEND'S TO AT REST: WHO IT IS FOR, BEFORE WHICH ONE.** A table of your
/// private places, your Safe, the payment apps, a link, the wallets you follow
/// and your contacts stood one under another, nearly two screens of them, and
/// the first thing read was a table of fees. These are the same choices with
/// the first question asked first: is it yours, someone's address, or a link.
/// What each holds is one tap in, and Back is one tap out.
///
/// It is Receive's page seen from the other side, so the cards are Receive's:
/// the same height, in the place From's and Home's stand.
struct MoveChoiceCards: View {
    struct Choice: Identifiable {
        let id: String
        let name: String
        /// What its key says comes next.
        let word: String
        /// What you have behind it, said in the key's place.
        var figure: String? = nil
        /// Nothing behind it answers what is being asked.
        var dim = false
        /// Money is landing on it: it gives.
        var gives = false
        let faces: [SendToFace]
        /// What a tap does, said aloud.
        let hint: String
        let act: () -> Void
    }

    let choices: [Choice]
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @Environment(\.accessibilityReduceMotion) private var still

    /// How tall one stands, at a text size.
    static func height(_ pitch: CGFloat) -> CGFloat {
        DSChoiceCard<EmptyView>.half(pitch: pitch, lines: HoldingsAssets.shutRows)
    }

    var body: some View {
        let height = Self.height(pitch)
        VStack(spacing: DSChoiceCard<EmptyView>.gap) {
            ForEach(choices) { choice in
                DSChoiceCard(height: height, name: Text(verbatim: choice.name),
                             says: choice.figure.map { String(localized: "You have \($0)") } ?? "", hint: Text(verbatim: choice.hint)) {
                    DSHaptic.tap()
                    choice.act()
                } content: {
                    HStack(spacing: DS.Space.s3) {
                        DSMarkCluster(marks: choice.faces) { SendToMark(face: $0, share: $1 / DS.Face.list) }
                        Text(verbatim: choice.name)
                            .dsText(.heading24)
                            .foregroundStyle(DS.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Spacer(minLength: DS.Space.s2)
                        if let figure = choice.figure {
                            Text(verbatim: figure)
                                .dsText(.heading20).fontWeight(.medium).monospacedDigit()
                                .foregroundStyle(DS.textPrimary)
                                .lineLimit(1).fixedSize()
                                .contentTransition(still ? .opacity : .numericText())
                                .padding(.trailing, DS.Space.s1)
                        } else {
                            DSCardKey(word: choice.word)
                        }
                    }
                    .opacity(choice.dim ? 0.4 : 1)
                    .padding(.leading, DS.Space.s4).padding(.trailing, DS.Space.s3)
                    .frame(height: height)
                    // The card takes the tap; its key goes down with it.
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .disabled(choice.dim)
                // Home's cards turn into these, and back (`CardTravel`).
                .background { TravelMark(kind: .card) }
                .offset(y: choice.gives ? HomeCardGives.dip : 0)
            }
        }
    }
}

/// **EVERYONE YOU CAN PAY, ONE LINE EACH.** A name and how its address ends,
/// on one card: no heads, since the order says what heads said (your last
/// send, the wallets you follow, your contacts) and a name you know needs no
/// group to be found in.
struct SendToList: View {
    struct Row: Identifiable {
        let id: String
        let title: String
        var trail: String? = nil
        var trailInk: Color = DS.textSecondary
        let face: SendToFace
        /// More than the line shows, for VoiceOver.
        var said: String? = nil
        let act: () -> Void
    }

    let rows: [Row]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shape = HomePlaceBand.shape(last: true)
        VStack(spacing: 0) {
            ForEach(rows) { row in
                Button(action: row.act) {
                    HStack(spacing: DS.Space.s3) {
                        SendToMark(face: row.face)
                        // At the largest type the ending goes under the name.
                        let line = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: DS.Space.s2))
                        line {
                            Text(verbatim: row.title)
                                .dsText(.heading20).foregroundStyle(DS.textPrimary)
                                // A name is never cut where money goes.
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if let trail = row.trail {
                                Text(verbatim: trail)
                                    .dsText(.label15).foregroundStyle(row.trailInk)
                                    .lineLimit(1).fixedSize()
                            }
                        }
                    }
                    .padding(.horizontal, DS.Space.s4)
                    .frame(minHeight: HomeHoldingPitch.line)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityLabel(Text(verbatim: [row.title, row.said, row.trail].compactMap { $0 }.joined(separator: ", ")))
            }
        }
        .padding(.vertical, DS.Space.s2)
        .frame(maxWidth: .infinity)
        .background { shape.fill(HomePlaceBand.face) }
        .clipShape(shape)
        .cardEdge(shape, brand: true)
    }
}

/// **TO, ON A PAGE THAT SENDS PRIVATE MONEY:** Send's cards again. What is
/// private already goes to your public account, an address, or a link, and an
/// address is typed in the page's own field over the ones you know.
struct PrivateSendTo<Entry: View>: View {
    /// The address card is open.
    @Binding var listing: Bool
    /// To your public account; nil where the page can't pay it now.
    let publicly: (() -> Void)?
    let rows: [SendToList.Row]
    /// Into a claim link; nil where no link can hold what is being sent.
    var link: (() -> Void)? = nil
    @ViewBuilder let entry: () -> Entry
    @ScaledMetric(relativeTo: .title3) private var pitch: CGFloat = HomeHoldingPitch.line
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let cards = choices
        ZStack(alignment: .top) {
            if listing {
                VStack(alignment: .leading, spacing: DS.Space.s3) {
                    VStack(alignment: .leading, spacing: 0) { entry() }
                        .padding(.horizontal, MovePlaceCards.out)
                    if !rows.isEmpty { SendToList(rows: rows) }
                }
                .padding(.top, MoveGroupWord.height)
                .transition(.cardOpens(from: cards.firstIndex { $0.id == "address" } ?? 0,
                                         height: MoveChoiceCards.height(pitch), still: reduceMotion))
            } else {
                MoveChoiceCards(choices: cards)
                    .padding(.top, MoveGroupWord.height)
                    .transition(.opacity.animation(DS.Motion.handOver))
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        // An address is the one answer: nothing to choose between first.
        .onAppear { listing = publicly == nil && link == nil }
    }

    private var choices: [MoveChoiceCards.Choice] {
        var out: [MoveChoiceCards.Choice] = []
        if let publicly { out.append(MoveChoiceCards.publicly(publicly)) }
        out.append(MoveChoiceCards.address(rows) { withAnimation(reduceMotion ? DS.Motion.swap : DS.Motion.glide) { listing = true } })
        if let link { out.append(MoveChoiceCards.link(link)) }
        return out
    }
}

extension MoveChoiceCards {
    /// Your public account, for money that is private already.
    static func publicly(_ act: @escaping () -> Void) -> Choice {
        .init(id: "public", name: String(localized: "Yours, public"), word: String(localized: "Choose"), faces: [.image("brand-safe")],
              hint: String(localized: "Sends it to your public account"), act: act)
    }

    /// Anyone with an address, by the faces of those you know.
    static func address(_ rows: [SendToList.Row], _ act: @escaping () -> Void) -> Choice {
        var seen: Set<SendToFace> = []
        let faces = rows.map(\.face).filter { if case .glyph = $0 { false } else { seen.insert($0).inserted } }
        return .init(id: "address", name: String(localized: "Address"), word: String(localized: "Choose"),
                     faces: faces.isEmpty ? [.disc("person.fill")] : Array(faces.prefix(DSMarkCluster<Int, EmptyView>.most)),
                     hint: String(localized: "Shows who you can send to"), act: act)
    }

    /// Whoever opens it, with no address asked for.
    static func link(_ act: @escaping () -> Void) -> Choice {
        .init(id: "link", name: String(localized: "Link"), word: String(localized: "Create"), faces: [.disc("link")],
              hint: String(localized: "Creates a link anyone can claim on the web"), act: act)
    }
}

/// **WHAT A CARD HOLDS COMES OUT OF THE CARD.** What was tapped starts as tall
/// as its card and where its card stood, then rises to the cards' place as it
/// opens to its whole length; Back shuts it into the card again. Under Reduce
/// Motion the two change with a fade.
private struct CardOpening: ViewModifier, Animatable {
    /// 0 is the shut card, 1 is open.
    var open: CGFloat
    /// How far under the cards' place its card stood.
    let from: CGFloat
    let height: CGFloat
    /// How far down in what opens its first card stands.
    let lead: CGFloat
    /// What stands over its top edge and is not to be cut: the table's heads.
    let over: CGFloat

    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    func body(content: Content) -> some View {
        let t = min(max(open, 0), 1)
        content
            .mask(alignment: .top) {
                GeometryReader { geo in
                    let top = lead * (1 - t) - over * t
                    let end = (lead + height) * (1 - t) + geo.size.height * t
                    RoundedRectangle(cornerRadius: HomePlaceBand.corner * (1 - t), style: .continuous)
                        .frame(height: max(0, end - top))
                        .offset(y: top)
                }
                // Open, nothing of it is cut: a card still being dealt
                // stands under its end.
                .padding(t == 1 ? -240 : 0)
            }
            .offset(y: from * (1 - open))
            .opacity(min(1, Double(t) * 4))
    }
}

extension AnyTransition {
    /// Opening from the card at `index` of Send's To. `over` is how far its
    /// own heads rise over its top.
    static func cardOpens(from index: Int, height: CGFloat, over: CGFloat = 0, still: Bool) -> AnyTransition {
        let lead = MoveGroupWord.height
        guard !still else { return .opacity }
        let top = (height + DSChoiceCard<EmptyView>.gap) * CGFloat(index)
        return .modifier(active: CardOpening(open: 0, from: top, height: height, lead: lead, over: over),
                         identity: CardOpening(open: 1, from: top, height: height, lead: lead, over: over))
    }
}
