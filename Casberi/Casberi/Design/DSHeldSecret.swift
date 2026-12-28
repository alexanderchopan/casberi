import SwiftUI

/// The well a private key or its words stand in: blurred under "Hold to
/// show", clear only while a finger holds it. `revealed` belongs to the page,
/// which hides the secret again when it shows another one. The page still
/// wears `ShowsSecret`, since this covers only the words themselves.
struct DSHeldSecret<Secret: View>: View {
    /// What VoiceOver says in the secret's place.
    let label: String
    @Binding var revealed: Bool
    @ViewBuilder let secret: Secret

    var body: some View {
        ZStack {
            Group { secret }
                .blur(radius: revealed ? 0 : 12)
                .accessibilityHidden(!revealed)
            if !revealed {
                VStack(spacing: DS.Space.s1) {
                    Image(systemName: "eye").dsGlyph(.title).foregroundStyle(DS.textPrimary)
                    Text("Hold to show").dsText(.heading20).foregroundStyle(DS.textPrimary)
                    Text("Nobody nearby?").dsText(.subhead15).foregroundStyle(DS.textSecondary)
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 140)
        .padding(DS.Space.s4)
        .background(DS.fillFaint, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 60, maximumDistance: 60, perform: {}, onPressingChanged: { pressing in
            withAnimation(DS.Motion.standard) { revealed = pressing }
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAction(named: Text("Show")) { withAnimation(DS.Motion.standard) { revealed.toggle() } }
    }
}

/// What you can do with a held secret, under its well: a glyph over its word
/// (Copy, QR, Next).
struct DSKeyTile: View {
    let glyph: String
    let word: String
    let act: () -> Void

    var body: some View {
        Button {
            DSHaptic.tap()
            act()
        } label: {
            VStack(spacing: DS.Space.s1) {
                Image(systemName: glyph).dsGlyph(.title).foregroundStyle(DS.moveInk)
                    .dsSymbolSwap(glyph)
                    .frame(width: 36, height: 36)
                Text(verbatim: word).dsText(.subhead15).foregroundStyle(DS.textPrimary)
            }
            .frame(minWidth: 64, minHeight: DS.Hit.min)
        }
        .buttonStyle(PressSpring())
    }
}
