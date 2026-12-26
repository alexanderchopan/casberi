import SwiftUI

extension View {
    /// **THE CARD A LIST STANDS IN, OUTSIDE A `List`.** `SectionPanelGroup`
    /// draws the same card inside one: the list's grey, round all the way at a
    /// bubble's corner, its top edge lit. The Safe page, a contact, a wallet's
    /// Activity and an Everything page each drew their own copy in the head's
    /// lighter grey at its larger corner, so a list looked like a second head.
    ///
    /// The rows keep the page's column and the card reaches past them to the
    /// edge every page's opening stands on (`dsOpeningEdge`).
    func dsListCard(vertical: CGFloat = DS.Space.s2) -> some View {
        padding(.horizontal, DSRoomChassis.rowInset - HomeSlipPaper.margin)
            .padding(.vertical, vertical)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SectionPanel.fill, in: DSBubble.list())
            .cardEdge(DSBubble.list())
            .dsOpeningEdge()
    }
}
