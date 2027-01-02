import SwiftUI

/// A sheet about one thing opens at its page's own height (the
/// fit, as a thing's sheet does), so the last door never sits under the
/// sheet's edge at the half detent. It follows the page while the person has
/// not moved the sheet, never overrides a drag to full height, and ignores a
/// change under 8pt. Applied to the sheet's `ScrollView`, solid ground included.
struct PageFitSheet: ViewModifier {
    @State private var detent: PresentationDetent = .medium
    @State private var fitted: CGFloat?
    /// The page's ground, handed up by it.
    @State private var ground: Color?

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geo in
                geo.contentSize.height + geo.contentInsets.top + geo.contentInsets.bottom
            } action: { _, height in
                fit(height)
            }
            .onPreferenceChange(ArtGroundPreference.self) { ground = $0 }
            .artGround($ground, resetOn: 0)
            .dsInk()
            .dsReadSheet(detent: $detent, fit: fitted)
    }

    private func fit(_ height: CGFloat) {
        guard height > 0 else { return }
        let fit = height.rounded(.up)
        if let old = fitted, abs(old - fit) < 8 { return }
        let stillFitted = fitted.map { detent == .height($0) } ?? true
        fitted = fit
        if stillFitted { detent = .height(fit) }
    }
}

extension View {
    /// A sheet about one thing: solid, and as tall as its page.
    func pageFitSheet() -> some View { modifier(PageFitSheet()) }
}
