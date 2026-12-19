import SwiftUI

/// AN ARTICLE IN THE ROOM'S FRAME (prd §1188, the design canvas "Thing
/// sheets, the Apple pass", Reading): the title is the publication, and the
/// box says the one thing big: the headline. A long headline moves into the
/// box, where it can take lines the title row cannot.

// MARK: - An article

struct ArticleSheetBox: View {
    let thing: Thing
    /// Under the centred head (prd §1397): the picture and the headline
    /// under the tiles, at their own height; the head said the rest.
    var headed: Bool = false

    /// The title row: who published it.
    static func publication(_ thing: Thing) -> String {
        let handle = (thing.authorHandle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return handle.isEmpty ? thing.source : handle
    }

    /// The picture's height inside the box, the headline under it.
    private static let artHeight: CGFloat = 96

    var body: some View {
        if thing.isLive {
            VStack(alignment: .leading, spacing: DS.Space.s3) {
                if ArticleSheetHead.hasArt(thing) {
                    art
                        .frame(height: headed ? ThingSheetView.sheetArtHeight : Self.artHeight)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: headed ? DS.Radius.widget : DS.Radius.widget / 2,
                                                    style: .continuous))
                }
                // Under the head the headline is the head's (prd §1740).
                if !headed {
                    Text(verbatim: TitleSeam.split(thing.title).name)
                        .dsText(ArticleSheetHead.hasArt(thing) ? .heading20 : .heading24)
                        .foregroundStyle(DS.textPrimary)
                        .lineLimit(ArticleSheetHead.hasArt(thing) ? 2 : 4)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !headed {
                    Spacer(minLength: 0)
                    Text(verbatim: metaLine)
                        .dsText(.label15)
                        .foregroundStyle(DS.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: headed ? nil : .infinity, alignment: .topLeading)
            .accessibilityElement(children: .combine)
        }
    }

    /// "Quanta Magazine · 9 min read · Tuesday", the author when it is not
    /// the publication.
    private var metaLine: String {
        let author = (thing.postAuthor ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []
        if !author.isEmpty, author != Self.publication(thing) { parts.append(author) }
        if let minutes = ArticleSheetHead.readingMinutes(thing) {
            parts.append(String(localized: "\(minutes) min read"))
        }
        parts.append(FeedScreen.dayWord(thing.capturedAt))
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var art: some View {
        if thing.previewImageData != nil {
            PhotoWell(thing: thing)
        } else if let url = thing.previewImageURL, !url.isEmpty {
            GeometryReader { geo in
                // The frame's own height: drawn at the box's 96 inside the
                // sheet's taller frame it left dead air under the picture.
                RemoteArt(urlString: url, width: geo.size.width,
                          height: geo.size.height, cornerRadius: 0)
            }
        }
    }
}
