import SwiftUI

/// Settings, its own pushed screen again (2026-09-26; again since
/// the Subscriptions change, after it was folded under Apps' list for four days).
///
/// An earlier ruling made Settings a section of Accounts so the dock's face could toggle
/// ONE screen in and out; the switcher was doing a menu's job. The rooms tray
/// is that menu now, with a door per place, so the HIG's own rule for
/// a segmented control applies again — closely related views of one thing,
/// never navigation between different things — and Settings is not a view of
/// the app catalog. `SettingsRows` is untouched: the same rows, under their
/// own name, with the face as the way back like every pushed screen.
struct SettingsScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.s6) {
                // Casberi's own settings, and only them: the
                // tray's Settings door opens this page again, and the apps
                // are their own door, Apps. A place in You.
                YouHead(place: .settings)
                SettingsRows()
            }
            .padding(.horizontal, DS.Space.s4)
            // The You row stands where a feed's title stands:
            // the feed's `s2` above it, so a switch moves nothing.
            .padding(.top, DS.Space.s2)
            .padding(.bottom, DS.Space.s4)
        }
        .scrollIndicators(.hidden)
        .dsAdaptiveContentWidth(.reading)
        .dsPageBackground()
        .dsSoftScrollEdges()
        // The name is in the content and the way back is the dock's seat, so
        // nothing stands at the top edge.
        .navigationTitle(Text("Settings"))
        .toolbar(.hidden, for: .navigationBar)
    }
}
