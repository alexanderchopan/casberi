import SwiftUI

/// **ONE THING YOU RELY ON, IN FULL (owner, 2026-12-16).** Risks' row says a
/// risk in three words; the whole fact is here, and the page it comes from
/// opens over it.
struct KnownRiskSheet: View {
    let risk: KnownRisks.Risk

    @State private var reading = false

    /// Three lines and the door, growing with the type.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 250

    var body: some View {
        DSTray(title: risk.name, height: height) {
            VStack(alignment: .leading, spacing: DS.Space.s4) {
                Text(verbatim: risk.detail)
                    .dsText(.body20).foregroundStyle(DS.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                DSDoorRow(icon: "safari", title: Text(verbatim: risk.kind.page.host() ?? "")) { reading = true }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(isPresented: $reading) { DSWebSheet(url: risk.kind.page) { reading = false } }
    }
}
