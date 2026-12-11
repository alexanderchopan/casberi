import SwiftUI

/// **YOUR COLOUR (user, 2026-12-10, canvas "The chat look, across the
/// app", D1, "d1 goes into settings").** Gray, then five hues, for the pick: Send and
/// Swap's bubbles, the field you are filling, a tick, a tab, the Move
/// button's mark. Green, amber and red are not offered, because they already
/// mean money in, a warning and a loss. The app's mark stays pink.
struct ColourPickerSheet: View {
    @Bindable private var theme = ThemeStore.shared

    var body: some View {
        DSTray(title: "Colour", height: 590) {
            VStack(spacing: DS.Space.s2) {
                ForEach(ThemeStore.picks) { pick in
                    row(pick)
                }
            }
        }
    }

    private func row(_ pick: ThemeStore.Pick) -> some View {
        let selected = theme.pick == pick
        return Button {
            DSHaptic.tap()
            withAnimation(DS.Motion.standard) { theme.pick = pick }
        } label: {
            HStack(spacing: DS.Space.s3) {
                Circle()
                    .fill(Color.adaptive(dark: pick.fillDark, light: pick.fillLight))
                    .frame(width: DS.Mark.row, height: DS.Mark.row)
                Text(ThemeStore.pickWord(pick))
                    .dsText(.heading17)
                    .foregroundStyle(DS.textPrimary)
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .dsGlyph(.subhead, weight: .bold)
                    .foregroundStyle(DS.pickInk)
                    .opacity(selected ? 1 : 0)
            }
            .padding(DS.Space.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Color.adaptive(dark: pick.fillDark, light: pick.fillLight).opacity(0.22) : DS.fillFaint,
                        in: RoundedRectangle(cornerRadius: DS.Radius.widget, style: .continuous))
        }
        .buttonStyle(DSTileButtonStyle())
        .accessibilityLabel(ThemeStore.pickWord(pick))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
