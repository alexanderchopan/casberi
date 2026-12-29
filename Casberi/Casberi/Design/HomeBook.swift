import SwiftUI

/// **YOUR CONTACTS ARE AN ADDRESS BOOK.** Contacts was a row among Settings and
/// the adds, a count at its end. It is the one of them that holds people, so
/// it stands beside them as the book they are kept in: a spine, the tabs of
/// its index down the far edge, its pages under the cover, and on the cover
/// how many are inside over the word. Under the hand the cover comes open.
///
/// The plate's own grey with a lit top edge, as every card is; the pages and
/// the spine a step darker. No face is on it: the book holds other people, and
/// one face on its cover read as yours.
struct HomeBook: ButtonStyle {
    let count: Int
    let name: String

    func makeBody(configuration: Configuration) -> some View {
        Face(count: count, name: name, open: configuration.isPressed)
    }

    static let spine: CGFloat = 12
    /// What shows past the cover: its pages under its foot and far edge, and
    /// the tabs past those.
    static let pages: CGFloat = 4
    static let tabs: CGFloat = 8
    static let tab = CGSize(width: 16, height: 24)
    /// How far the cover opens under the hand.
    static let opens = -32.0
    static let depth: CGFloat = 0.3

    static let paper = Color.adaptive(dark: DSGrey.base, light: DSPale.lifted)
    static let index = Color.adaptive(dark: DSGrey.behind, light: DSPale.card)
    static let back = Color.adaptive(dark: DSGrey.base, light: DSPale.card)

    /// As wide as the rows beside it leave room for, on a wide phone and a
    /// narrow one.
    static let wide: CGFloat = 112
    static let narrow: CGFloat = 98
    /// The sign pressed into the cover: a step under the cover's grey, lit
    /// along its lower edge as a hollow is.
    static let pressed = Color.adaptive(dark: "#00000080", light: "#00000012")
    static let pressedLight = Color.adaptive(dark: "#ffffff14", light: "#ffffffcc")

    private struct Face: View {
        let count: Int
        let name: String
        let open: Bool
        @Environment(\.accessibilityReduceMotion) private var still

        var body: some View {
            let cover = UnevenRoundedRectangle(topLeadingRadius: DS.Radius.mark * 2, bottomLeadingRadius: DS.Radius.mark * 2,
                                               bottomTrailingRadius: DS.Radius.inner, topTrailingRadius: DS.Radius.inner,
                                               style: .continuous)
            ZStack(alignment: .topLeading) {
                // The tabs of its index, past the pages.
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { _ in
                        Spacer(minLength: 0)
                        UnevenRoundedRectangle(bottomTrailingRadius: DS.Radius.mark * 2, topTrailingRadius: DS.Radius.mark * 2,
                                               style: .continuous)
                            .fill(HomeBook.index)
                            .frame(width: HomeBook.tab.width, height: HomeBook.tab.height)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.bottom, HomeBook.pages)
                // Its pages, under the cover.
                cover.fill(HomeBook.paper)
                    .padding(.leading, HomeBook.spine / 2)
                    .padding(.top, HomeBook.pages)
                    .padding(.trailing, HomeBook.tabs - HomeBook.pages)
                // The cover, hinged at the spine.
                words
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .overlay(alignment: .topTrailing) { sign }
                    .background {
                        cover.fill(HomeSlipPaper.fill)
                            .overlay(alignment: .leading) { Rectangle().fill(HomeBook.back).frame(width: HomeBook.spine) }
                            .clipShape(cover)
                            .cardEdge(cover)
                    }
                    .padding(.trailing, HomeBook.tabs)
                    .padding(.bottom, HomeBook.pages)
                    .rotation3DEffect(.degrees(open && !still ? HomeBook.opens : 0), axis: (x: 0, y: 1, z: 0),
                                      anchor: .leading, perspective: HomeBook.depth)
                    // Where nothing moves, a press lights it as a row's does.
                    .overlay {
                        cover.fill(DSBubble.lifted).opacity(open && still ? 1 : 0)
                            .padding(.trailing, HomeBook.tabs).padding(.bottom, HomeBook.pages)
                    }
                    .animation(DS.Motion.press, value: open)
            }
            .contentShape(Rectangle())
        }

        /// An address book's own sign, pressed into the cover and never
        /// printed on it: it says what the book is and is not read as a word.
        private var sign: some View {
            ZStack {
                Image(systemName: "at").dsGlyph(.title, weight: .heavy).foregroundStyle(HomeBook.pressedLight).offset(y: 1)
                Image(systemName: "at").dsGlyph(.title, weight: .heavy).foregroundStyle(HomeBook.pressed)
            }
            .padding(DS.Space.s3)
            .accessibilityHidden(true)
        }

        /// How many are inside, over the word.
        private var words: some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "\(count)").dsText(.price40).foregroundStyle(DS.textPrimary)
                    .monospacedDigit()
                    .contentTransition(still ? .opacity : .numericText())
                    .animation(DS.Motion.standard, value: count)
                // A tile's word: at a row's size it did not fit the cover.
                Text(verbatim: name).dsText(.label15).fontWeight(.semibold).foregroundStyle(DS.textPrimary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.leading, HomeBook.spine + DS.Space.s2)
            .padding(.trailing, DS.Space.s1)
            .padding(.bottom, DS.Space.s3)
        }
    }
}
