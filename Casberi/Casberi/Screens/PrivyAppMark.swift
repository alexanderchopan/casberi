import SwiftUI


/// An app's own logo on the row's 26pt lead, from the `logo_url` Privy
/// returns. Until it loads, or when there is none, the stack glyph every
/// Privy row wears.
struct PrivyAppMark: View {
    let logoURL: String?
    @State private var logo: UIImage?

    var body: some View {
        DSGlyphLead(glyph: "square.stack.3d.up")
            .overlay {
                if let logoURL, logoURL.hasPrefix("sample:"),
                   let image = UIImage.demoSample(for: logoURL) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let logo {
                    Image(uiImage: logo).resizable().scaledToFill()
                        .transition(.opacity)
                }
            }
            // Through the shared loader, so Tor and the network ledger see it.
            .task(id: logoURL) {
                logo = nil
                guard let logoURL, !logoURL.hasPrefix("sample:"),
                      case .image(let art, _) = await RemoteImageLoader.load(urlString: logoURL,
                                                                             targetSide: DS.Mark.row * 3)
                else { return }
                withAnimation(DS.Motion.standard) { logo = art }
            }
            .frame(width: DS.Mark.row, height: DS.Mark.row)
            // Round, as every list's mark is at a row's size.
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}
