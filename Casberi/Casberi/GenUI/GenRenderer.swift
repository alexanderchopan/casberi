import SwiftUI

// MARK: - Skeleton

/// The shared breathing loop the skeleton row uses. One gentle opacity pulse, not a sweeping gradient: this is
/// a loading state, not decoration, so it should read as "waiting" at a
/// glance and nothing more. Honors Reduce Motion by never animating at all —
/// the fill just sits at full opacity, identical to the old static behavior.
private struct GenSkeletonPulse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || lit ? 1 : 0.5)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(DS.Motion.breathe) {
                    lit = true
                }
            }
    }
}

private extension View {
    func genSkeletonPulse() -> some View { modifier(GenSkeletonPulse()) }
}

/// The row a `Row` stands in for, before its words arrive: the same house row
/// (`DSFeedRow`) with placeholder words, redacted, breathing.
struct GenSkeletonRow: View {
    var body: some View {
        DSFeedRow(name: "Something arriving here") {
            Circle().fill(DS.gray100)
        } trailing: {
            Text("00:00").dsText(.subhead15).foregroundStyle(DS.textTertiary)
        }
        .redacted(reason: .placeholder)
        .padding(.horizontal, DS.Space.s4)
        .padding(.vertical, DS.Space.s3)
        .accessibilityHidden(true)
        .genSkeletonPulse()
    }
}
