import SwiftUI
import SwiftData

// The picture grid: which rows are tiles, their captions, and the tile rows, split out of
// FeedScreen.swift (prd §718). Nothing here changed but the file it lives
// in and, where another file reads a member, its access level.
extension FeedScreen {
    /// The mixed rooms' grid split, in ONE pass (PERF 2026-09-01): asking the
    /// predicate once per row and keeping both answers is half the work of
    /// filtering twice, and `previewImageData` is a disk read.
    ///
    /// Order is preserved in both halves, which is load-bearing rather than
    /// incidental: `rest` goes straight to `chronoGroups`, and the grid draws
    /// newest-first like every other tile shelf here.
    static func splitTiles(_ rows: [Thing],
                                   by isTile: (Thing) -> Bool) -> (tiles: [Thing], rest: [Thing]) {
        var tiles: [Thing] = []
        var rest: [Thing] = []
        for row in rows {
            if isTile(row) { tiles.append(row) } else { rest.append(row) }
        }
        return (tiles, rest)
    }

    /// THE MEDIA ROOM'S GRID (prd §1049, built §1055): every row with a
    /// picture is a square tile — a photo, a screenshot, a video's or an
    /// album's art — and a row with none stays a row, because a tile promises
    /// a picture. `previewImageData` is tested last: it is
    /// `@Attribute(.externalStorage)`, so `!= nil` is a read off disk.
    static func isMediaTile(_ thing: Thing) -> Bool {
        guard thing.isLive else { return false }
        if !(thing.previewImageURL ?? "").isEmpty { return true }
        return thing.previewImageData != nil
    }

    /// What a grid tile says across its foot. A screenshot's title is the text
    /// it shows, which is the tile's whole point.
    private static func tileCaption(_ thing: Thing) -> String? {
        guard thing.isLive else { return nil }
        return thing.title
    }

    /// A day's pictures, three to a row, under the day's header (prd §910).
    ///
    /// EACH ROW OF THREE IS ITS OWN `List` ROW. The grid used to be one row —
    /// a `VStack` of every tile in the room — so a 300-screenshot room laid out
    /// 300 cells in one cell and recycled none of them. Hand-rolled rather
    /// than `LazyVGrid` for that reason now (the iOS 26 spacing bug the old
    /// grid worked around is beside the point: a `LazyVGrid` cannot be split
    /// across `List` rows at all). Three columns, FIXED: the grid used to be
    /// two-up under thirteen tiles and three-up above, so a room reflowed on
    /// the day it grew past twelve.
    ///
    /// The cell's shape is the room's (`PhotoCell.Shape`): a phone screen is
    /// tall and cropped from the top, a photograph is a square. The caption
    /// sits UNDER the tile, and a row in which any tile has one reserves the
    /// line on all three, so the three pictures keep one height.
    @ViewBuilder
    func tileRows(_ tiles: [Thing], shape: PhotoCell.Shape) -> some View {
        let items = tiles.live
        let perRow = shape == .header ? 1 : 3
        let rows = stride(from: 0, to: items.count, by: perRow).map {
            Array(items[$0..<min($0 + perRow, items.count)])
        }
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            // Captions computed HERE, while every model is still valid, so the
            // cell closure below reads plain strings (corollary 3, build 176 —
            // see `ThingRowKeying`).
            let captions = row.map { Self.tileCaption($0) }
            let reserves = captions.contains { !($0 ?? "").isEmpty }
            HStack(alignment: .top, spacing: DS.Space.s3) {
                ForEach(Array(keyed(row).enumerated()), id: \.element.id) { col, item in
                    if let thing = item.live {
                        Button {
                            openThing(thing)
                        } label: {
                            PhotoCell(thing: thing, shape: shape, caption: captions[col],
                                      reservesCaption: reserves)
                        }
                        // A photograph LIFTS under the finger (prd §384) where
                        // every control tile dips — a picture is picked up, not
                        // pushed. The cursor bloom is the cell's own.
                        .buttonStyle(PressLift())
                        .dsHover()
                    }
                }
                // An incomplete last row keeps its tiles at the same width as
                // full rows rather than stretching to fill.
                if row.count < perRow {
                    ForEach(0..<(perRow - row.count), id: \.self) { _ in
                        Color.clear
                    }
                }
            }
            .feedRowBackground()
            .listRowSeparator(.hidden)
            // The grid stands in the rows' column (prd §763), and its rows are
            // one gutter apart: this inset's bottom plus the next one's top.
            .listRowInsets(.init(top: DS.Space.s2, leading: DSRoomChassis.leadInset,
                                 bottom: DS.Space.s1, trailing: DSRoomChassis.leadInset))
        }
    }
}
