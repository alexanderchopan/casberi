import SwiftUI
import SwiftData

/// A screenshot's or a photo's name over one line: the app and when.
struct ShotSheetHead: View {
    let thing: Thing

    // The row can be deleted under an open sheet (liveness, `ThingRowKeying.swift`).
    var body: some View {
        if thing.isLive { live }
    }

    @ViewBuilder private var live: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: TitleSeam.split(thing.title).name)
                .dsText(.heading24)
                .foregroundStyle(DS.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            // The title's second half on its own line, whole.
            if let line = TitleSeam.split(thing.title).line, !line.isEmpty {
                Text(verbatim: line)
                    .dsText(.body20)
                    .foregroundStyle(DS.textPrimary)
                    .lineLimit(2)
            }
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s1) {
                Text(verbatim: "\(BridgeCatalog.seatName(forSource: thing.source)) ·")
                    .foregroundStyle(DS.textSecondary)
                    .layoutPriority(-1)
                Text(FeedScreen.dayWord(thing.capturedAt))
                    .foregroundStyle(DS.headInk)
                Text(verbatim: thing.capturedAt.formatted(date: .omitted, time: .shortened))
                    .foregroundStyle(DS.textSecondary)
            }
            .dsText(.body20)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DSRoomChassis.leadInset)
        .accessibilityElement(children: .combine)
    }
}

/// The picture whole at the column's width, at its own shape: the
/// ratio is read once off the stored picture, a 3:4 well until it is.
struct ShotWhole: View {
    let thing: Thing
    @State private var ratio: CGFloat?

    // The row can be deleted under an open sheet (liveness, `ThingRowKeying.swift`).
    var body: some View {
        if thing.isLive { live }
    }

    @ViewBuilder private var live: some View {
        PhotoWell(thing: thing, anchor: .top)
            .aspectRatio(ratio ?? 3 / 4, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.inner, style: .continuous))
            .task(id: thing.id) {
                if let size = StoredPixels.probe(thing), size.height > 0 { ratio = size.width / size.height }
            }
    }
}
