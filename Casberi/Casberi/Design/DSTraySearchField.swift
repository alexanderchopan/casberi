import SwiftUI

/// THE FIND TRAY'S FIELD, AT THE BOTTOM ON GLASS — Markets' Watch, Reading's Follow and Search, Social's Follow and
/// the Wallet's Follow draw this one control. Four hand copies drifted in
/// nothing yet; this is so they cannot.
///
/// The field leads with the magnifier, then the words; the spinner shows
/// while the tray is asking; with words, a clear key, and without, an
/// optional `idle` key (the Wallet's paste).
struct DSTraySearchField<Idle: View>: View {
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var searching: Bool = false
    var keyboard: UIKeyboardType = .default
    /// A field that takes a NAME capitalizes its words; a search does not.
    var capitalization: TextInputAutocapitalization = .never
    var submitLabel: SubmitLabel = .search
    var onSubmit: () -> Void = {}
    @ViewBuilder var idle: () -> Idle
    @Environment(\.dsFindSeat) private var seat

    var body: some View {
        HStack(spacing: DS.Space.s2) {
            Image(systemName: "magnifyingglass")
                .dsGlyph(.subhead)
                .foregroundStyle(DS.textSecondary)
            TextField(placeholder, text: $text)
                .dsText(.body20)
                .textInputAutocapitalization(capitalization)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
                .submitLabel(submitLabel)
                .onSubmit(onSubmit)
                .focused(focus)
            if searching { DSSpinner(size: .small) }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .dsGlyph(.body)
                        .foregroundStyle(DS.textTertiary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(PressSpring())
                .accessibilityLabel(Text("Clear"))
            } else {
                idle()
            }
        }
        .padding(.leading, DS.Space.s4)
        .padding(.trailing, DS.Space.s1)
        .frame(height: DSFindSeat.height)
        .dsGlass(cornerRadius: DSFindSeat.height / 2)
        // The whole glass is the field, the magnifier with it. VoiceOver has
        // the text field itself.
        .onTapGesture { focus.wrappedValue = true }
        .padding(.leading, seat?.field ?? DS.Space.s4)
        .padding(.trailing, DS.Space.s4 + (seat?.after ?? 0))
        .padding(.bottom, seat?.fieldLift ?? DS.Space.s2)
    }
}

extension View {
    /// Pins a find tray's field under its list. On iOS 26 it is a bar, so the
    /// rows passing under the glass dissolve (the soft edge) instead of
    /// reading through it as ghost words (user: "glitches here how the search
    /// bar shows"); below 26, the inset it always was.
    @ViewBuilder
    func dsFindField<Field: View>(@ViewBuilder _ field: () -> Field) -> some View {
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .bottom) { field().background { DSFindFade() } }
                .scrollEdgeEffectHidden(false, for: .bottom)
                .scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            safeAreaInset(edge: .bottom) { field().background { DSFindFade() } }
        }
    }
}

/// **ROWS END BEFORE THE ✕ (owner, 2026-12-22).** Beside a seated button
/// (`dsFindSeat`, the Add thread) the field does not span the foot, so a row
/// passing under it read on through the gap, beside the ✕ and over it. The
/// page's own colour rises from the foot and thins out above the bar.
private struct DSFindFade: View {
    @Environment(\.dsFindSeat) private var seat

    var body: some View {
        if seat != nil {
            LinearGradient(stops: [.init(color: DS.page.opacity(0), location: 0),
                                   .init(color: DS.page, location: 0.4),
                                   .init(color: DS.page, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -DS.Space.s8)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// A button standing at the foot's leading edge, for the field to stand beside
/// (Add's ✕, as Messages' + stands beside its field).
struct DSFindSeat: Equatable {
    static let height: CGFloat = 52
    /// The button's own place: from the edge, its size, off the foot.
    let leading: CGFloat
    let side: CGFloat
    let lift: CGFloat
    /// A second button stands beside it: the way back a step.
    var back = false
    /// Move stands at the field's other end, the same size.
    var move = false
    var after: CGFloat { move ? side + DS.Space.s2 : 0 }
    var field: CGFloat { leading + side + DS.Space.s2 + (back ? side + DS.Space.s2 : 0) }
    /// The field centred on the button.
    var fieldLift: CGFloat { max(0, lift - (Self.height - side) / 2) }
}

extension EnvironmentValues {
    @Entry var dsFindSeat: DSFindSeat? = nil
}

extension DSTraySearchField where Idle == EmptyView {
    init(placeholder: String, text: Binding<String>, focus: FocusState<Bool>.Binding,
         searching: Bool = false, keyboard: UIKeyboardType = .default,
         submitLabel: SubmitLabel = .search, onSubmit: @escaping () -> Void = {}) {
        self.init(placeholder: placeholder, text: text, focus: focus, searching: searching,
                  keyboard: keyboard, submitLabel: submitLabel, onSubmit: onSubmit,
                  idle: { EmptyView() })
    }
}

/// **A FIND TRAY'S GROUP IS THE FEED'S CARD (user: "yes do
/// it").** The panel's fill and the group's name in the head
/// ink ("From your cards", "Recent"), an optional control trailing, the rows
/// inside — which bring their own column. It was a grey `label15` over loose
/// rows (`DSTrayHead`, deleted with it).
struct DSTrayGroup<Content: View, Trailing: View>: View {
    let title: String
    let glyph: String
    /// A short list needs no names over its parts (owner, 2026-12-22): the
    /// rows alone, as one list.
    var bare = false
    @ViewBuilder let content: Content
    @ViewBuilder let trailing: Trailing

    init(_ title: String, glyph: String, @ViewBuilder content: () -> Content,
         @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.glyph = glyph
        self.content = content()
        self.trailing = trailing()
    }

    func bare(_ on: Bool) -> Self {
        var copy = self
        copy.bare = on
        return copy
    }

    var body: some View {
        // Bare, its rows keep the group's column: one margin down the page.
        if bare { rows.padding(.horizontal, DSTrayFew.inset) } else { named }
    }

    private var rows: some View { VStack(alignment: .leading, spacing: 0) { content }.threadPlate() }

    private var named: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: DSRoomChassis.headGap) {
                // No glyph before the name (owner, 2026-12-24): the feed's
                // card this copied dropped its own, and these two
                // trays were the last heads still wearing pink.
                // The section rung, as every group name.
                Text(verbatim: title)
                    .dsText(.heading24)
                    .foregroundStyle(DS.headInk)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: DS.Space.s2)
                trailing
            }
            .padding(.horizontal, DS.Space.s4)
            .padding(.top, DS.Space.s3)
            .padding(.bottom, DS.Space.s1)
            rows
        }
        .padding(.bottom, DS.Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        // No fill in a tray: a named block, bare, as a sheet's and a
        // section's are. In a + thread its rows take the plate.
        .padding(.horizontal, DSTrayFew.inset)
        .padding(.top, DS.Space.s3)
    }
}

extension DSTrayGroup where Trailing == EmptyView {
    init(_ title: String, glyph: String, @ViewBuilder content: () -> Content) {
        self.init(title, glyph: glyph, content: content) { EmptyView() }
    }
}

/// Fewer rows than this and a find tray's groups stand bare, as one list.
enum DSTrayFew {
    static let rows = 8
    /// How many of your own stand under a question before what is offered.
    static let yours = 5
    /// **ONE COLUMN (owner, 2026-12-22: "should tokens align centered with
    /// the plus button?").** A find list's rows stand this far inside the
    /// page margin, grouped or not: a row's mark is centred over the ✕ at
    /// the foot, and starts where a bubble's words start.
    static let inset = DS.Space.s3
}

extension View {
    /// In a tray the rows start under its title, not a step inside it. The +
    /// thread, which has no title, keeps the find list's column.
    func trayFindColumn(_ inTray: Bool) -> some View {
        padding(.horizontal, inTray ? -DSTrayFew.inset : 0)
    }
}
