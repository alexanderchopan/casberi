import SwiftUI

/// **THE SETTING ROW — a switch with the sentence that says what it costs
/// (prd §715, 2026-09-13).**
///
/// `DSSlabSwitch` is the setup-screen slab: a 56pt gray block whose detail is
/// one `label15` line. Every SETTING in a List needed the other shape — a
/// title, a wrapping sentence under it, the switch — and eleven places drew
/// it by hand at two title rungs. This is that shape, with no fill and no
/// insets, so it sits in a `dsListRow` or a sheet column alike.
///
/// `detailTone` carries a row's own verdict (a failing sync reads red) on the
/// line that states the fact, never on a badge beside it.
struct DSToggleRow: View {
    let title: Text
    var detail: Text? = nil
    var detailTone: Color = DS.textTertiary
    @Binding var isOn: Bool
    var tint: Color = DS.toggleTint
    /// The title stands as a Settings bubble names its setting.
    var strong = false

    var body: some View {
        // **ONE SWITCH (owner, 2026-12-24).** This row drew the system's
        // toggle while Settings and Move drew Off | On on the bar's white
        // pick (`AccountSwitch`): two switches for one fact. `tint` is kept
        // for the callers that pass it and colours nothing now.
        HStack(alignment: .center, spacing: DS.Space.s3) {
            VStack(alignment: .leading, spacing: 2) {
                title
                    .dsText(strong ? .heading20 : .body20)
                    .foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    detail
                        .dsText(.subhead15)
                        .foregroundStyle(detailTone)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            AccountSwitch(words: (String(localized: "Off"), String(localized: "On")),
                          second: isOn) { isOn = $0 }
        }
    }
}
