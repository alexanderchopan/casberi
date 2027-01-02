import SwiftUI

/// A shop's or a dated row's face: the seat's own mark when it has
/// one, else the name's first letter on a quiet disc — never the blank `app`
/// square a merchant's name would fall to.
struct MerchantFace: View {
    let name: String
    var size: CGFloat = DS.Face.row
    /// The thing's own picture, where it has one (a feed's mark).
    var url: String? = nil
    /// An app's own rounded square where the face is the page's art;
    /// a row's lead stays round.
    var circular = true

    var body: some View {
        if let url {
            WatchFace(url: url, lettered: name, size: size)
        } else if let mark = Self.mark(for: name) {
            BridgeIcon(name: mark, size: size, circular: circular)
        } else if size > DS.Face.row {
            // A plan with no mark as a page's art (a gym, a club): the
            // letter grows with the face and takes the art's own corner, as
            // `WatchFace` letters a watched token (2026-12-05: a 12pt "G" sat
            // in a 120pt circle).
            Text(verbatim: initial)
                .dsMarkGlyph(size)
                .foregroundStyle(DS.textPrimary)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: circular ? size / 2 : size * 0.225,
                                             style: .continuous).fill(DS.fillStrong))
                .accessibilityHidden(true)
        } else {
            Text(verbatim: initial)
                .dsText(.badgeInitial12).foregroundStyle(DS.textPrimary)
                .frame(width: size, height: size)
                .background(Circle().fill(DS.fillStrong))
                .accessibilityHidden(true)
        }
    }

    private var initial: String {
        String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
    }

    /// The name a mark is bundled under: the name as written, else without
    /// its web suffix, because a card's descriptor says "Netflix.com" where
    /// the mark is Netflix's (`ServiceIdentity.names`).
    static func mark(for name: String) -> String? {
        ([name] + ServiceIdentity.names(name).dropFirst()).first(where: BridgeIcon.hasMark)
    }
}
