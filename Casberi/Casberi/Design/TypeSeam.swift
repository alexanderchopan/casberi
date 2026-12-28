import SwiftUI

extension View {
    /// **A SEAM IN A BIG PAGE'S TYPE.** SwiftUI writes a page's whole tree
    /// into one type, and the first drawing of a launch works that name out
    /// again at every layer round it. Move's page is thirty layers over a
    /// hundred views: 0.6 s, before it drew anything. Rubbed out at its few
    /// big joints, each piece has a short name. The same type always goes in,
    /// so nothing in it loses its place or its state. For a joint of a page,
    /// never a row in a list.
    func typeSeam() -> AnyView { AnyView(self) }
}
