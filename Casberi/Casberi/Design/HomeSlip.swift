import SwiftUI

/// **HOME'S CARDS, MEASURED ONCE.** The grey, the corner, the edge and the air
/// that Home's cards share; the feed's bubbles and the pages' openings take
/// the same edge.
///
/// **THE BALANCE IS NOT ONE OF THEM (owner, 2026-12-16, canvas "Casberi,
/// pushed further", B: "ok lets do B"; retires the slip of 2026-12-12 and the
/// green card of the same day, "overkill").** It stands on the page: what is
/// in a card on Home is something you can press, and the balance is a number.
enum HomeSlipPaper {
    /// The feed's own grey (owner, 2026-12-15: "the bubbles aren't as dark as
    /// they are in the feed"); what asks for you alone keeps the lighter one.
    static let fill = DSBubble.news
    /// **THE AIR BETWEEN TWO THINGS IS MORE THAN THE AIR INSIDE ONE (owner,
    /// 2026-12-16: "need more space between them on purpose so it looks like
    /// we aren't trying to jam" it).** This is the space between cards.
    static let gap: CGFloat = 20
    /// Under the holdings' chips: a pick changes the card below them.
    static let near: CGFloat = 12
    /// A card's own air over and under its words, the same to the eye as
    /// the air beside them (`DS.Space.s4`).
    static let pad: CGFloat = DS.Space.s4
    /// A card stands a margin outside the rows' column, so no word moves.
    /// The feed's bubbles share this edge (`DSThreadRun`).
    static var margin: CGFloat { DSRoomChassis.rowInset - DS.Space.s4 }
    /// How far a reply stands in from the cards' leading edge.
    static let short: CGFloat = DS.Mark.row + DS.Space.s4
    /// The cards' corner, a step rounder than the feed's for its size.
    static let corner: CGFloat = 28
}
