import SwiftUI

/// EVERY PIECE THE SHELF HOLDS (was the collections behind the quad).
///
/// The scope's list half, and the reason the quad may cap at four: the pick is
/// unlimited and `WalletNFTShelf.pieceCap` fetches up to 24, so a drawing that
/// stopped at four would drop twenty pieces with nothing saying so — the
/// silent-truncation class. This lists every piece that came back.
///
/// **There is no price column and there will not be one.** One ruling refused a floor
/// price and a later one refused it again, on the same ground — a floor is a bid on
/// the thinnest book in this app, it moves without you, and a number people
/// believe does not belong beside art somebody keeps for reasons that are
/// not the number. `WalletNFTShelf` stores no value anywhere, so there is
/// nothing here to round.
///
/// What a row CAN say is all real and already stored: the piece's own name, the
/// collection it belongs to, and the chain it lives on. A "1 of N" would need
/// the collection's total supply, which `NFTCollection.count` does NOT carry —
/// that field is how many of them THIS WALLET holds, and printing it as an
/// edition size would be a confident wrong answer about somebody's art.
struct WalletNFTCollectionRows: View {
    let wallet: String
    var onEdit: () -> Void
    /// Opens a collection's pieces — routed out, one screen one
    /// presentation. Handed the collection's key and its name.
    var onOpen: ((String, String) -> Void)? = nil

    @ObservedObject private var picks = WalletNFTStore.shared

    /// The demo's pieces from the first frame (user, 2026-11-02: "for NFTs
    /// the demo should show some already there"): a row born empty in a
    /// `List` kept no height until a scroll laid it out again.
    @State private var pieces: [WalletNFTShelf.NFTPiece] = DemoMode.isActive ? WalletNFTShelf.demoPieces() : []

    private var demo: Bool { DemoMode.isActive }

    /// **ONE ROW PER COLLECTION, THE UNIT YOU PICKED.**
    /// The list under the crown named every piece — the crown's own
    /// art again, three lines each. It names what you chose instead: the
    /// collection, its first piece as the mark, and nothing under the name
    /// (user: "collection name is fine"). The pieces are one tap in.
    struct Collection: Identifiable {
        let id: String
        let name: String
        let first: WalletNFTShelf.NFTPiece
    }

    /// In the order the pieces came back, first sighting of each collection.
    /// Keyed on the contract AND the name: the demo's pieces share one
    /// placeholder contract, and one contract can mint under two names.
    static func collections(_ pieces: [WalletNFTShelf.NFTPiece]) -> [Collection] {
        var seen = Set<String>()
        var out: [Collection] = []
        for piece in pieces where seen.insert(key(piece)).inserted {
            out.append(Collection(id: key(piece), name: piece.collection, first: piece))
        }
        return out
    }

    static func key(_ piece: WalletNFTShelf.NFTPiece) -> String {
        "\(piece.contract.lowercased())|\(piece.collection)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Self.collections(pieces)) { collection in
                row(collection)
            }
            // The way back into the picker. Under the list rather than in a
            // header, because the quad above already carries the scope's
            // heading and a second one here would be two stacked
            // display lines.
            if !demo {
                Button(action: onEdit) {
                    Text(String(localized: "Choose collections"))
                        .dsText(.subhead15)
                        .foregroundStyle(DS.pickInk)
                        .walletRowPitch()
                        .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
            }
        }
        .task(id: taskKey) { await load() }
    }

    /// Both the wallet AND the pick signature — the sibling card's own reason:
    /// a pick removed and another added in one sitting leaves a count
    /// unchanged.
    private var taskKey: String {
        "\(wallet)|\(picks.book.picks(wallet: wallet).sorted().joined(separator: ","))"
    }

    private func load() async {
        guard demo || picks.hasPicks(wallet: wallet) else {
            pieces = []
            return
        }
        pieces = await WalletNFTShelf.pieces(for: wallet, book: picks.book)
    }

    @ViewBuilder
    private func row(_ collection: Collection) -> some View {
        let body = HStack(spacing: DS.Space.s3) {
            WalletNFTArt(piece: collection.first, side: DS.Face.list)
                .clipShape(Circle())
                .accessibilityHidden(true)
            Text(collection.name)
                .dsText(.body20).foregroundStyle(DS.textPrimary)
                .lineLimit(2).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        // Linked's one-line rows' height: one list, one rhythm.
        .frame(minHeight: DSFeed.headHeight + 2 * FeedScreen.rowAir)
        if let onOpen {
            Button {
                DSHaptic.selection()
                onOpen(collection.id, collection.name)
            } label: { body.contentShape(Rectangle()) }
                .buttonStyle(RowPress())
                .dsHover()
        } else {
            body
        }
    }
}

/// **NFTS OPENS ON THE ART (2026-12-15):** how many collections you show, and
/// their pieces under it. It was the one Wallet page with no opening.
struct WalletNFTOpening: View {
    let wallet: String
    @ObservedObject private var picks = WalletNFTStore.shared
    @State private var pieces: [WalletNFTShelf.NFTPiece] = DemoMode.isActive ? WalletNFTShelf.demoPieces() : []

    private static let side: CGFloat = 56
    private static let shown = 5

    var body: some View {
        let count = DemoMode.isActive ? WalletNFTCollectionRows.collections(pieces).count
            : picks.book.picks(wallet: wallet).count
        DSOpening {
            DSTypedHead(caption: count == 1 ? String(localized: "Collection") : String(localized: "Collections"),
                        figure: count.formatted())
            if !pieces.isEmpty {
                HStack(spacing: DS.Space.s2) {
                    ForEach(Array(pieces.prefix(Self.shown).enumerated()), id: \.offset) { _, piece in
                        WalletNFTArt(piece: piece, side: Self.side)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Space.s3, style: .continuous))
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .dsOpeningEdge()
        .task(id: picks.book.picks(wallet: wallet).count) {
            pieces = await WalletNFTShelf.pieces(for: wallet, book: picks.book)
        }
    }
}

/// One piece's art at a given side — the demo's drawn art, or the piece's own
/// picture. Shared by the collection rows and the collection screen so the
/// mark and the grid are visibly the same NFT.
struct WalletNFTArt: View {
    let piece: WalletNFTShelf.NFTPiece
    /// A fixed side, or nil to fill whatever the container gives it.
    let side: CGFloat?

    var body: some View {
        Group {
            if let seed = piece.demoSeed {
                DemoNFTArt(seed: seed)
            } else {
                RemoteThumb(urlString: piece.imageURL, size: side ?? 240)
            }
        }
        .scaledToFill()
        .frame(width: side, height: side)
        .frame(maxWidth: side == nil ? .infinity : nil, maxHeight: side == nil ? .infinity : nil)
        .clipped()
    }
}
