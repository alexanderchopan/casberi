import Foundation

/// **ADDRESSES AN EARLIER BUILD MADE FOR A PRIVATE EXIT.** From 2026-12-10 to
/// 2026-12-14 Railgun's take-back and Tacit's back to public could pay a new
/// address of yours. It stood under Following, counted as nobody's money and
/// Move could not spend from it, so the choice went; Send pays any address
/// you type instead. An address already made may hold money: its book is
/// still read, so Export keys hands over its key. Nothing writes it.
///
/// Its indexes start at 0x2000_0000 of the private root (`FreshAddress.key`);
/// that range is never given to anything else.
@MainActor
enum FreshExit {
    private struct Booked: Decodable {
        let index: UInt32
        let address: String
        let root: String
        let at: Date
    }

    /// Every booked exit address, as Export keys lists a fresh address.
    static var exportable: [FreshAddress.Entry] {
        let book = UserDefaults.standard.data(forKey: "freshExit.book.v1")
            .flatMap { try? JSONDecoder().decode([Booked].self, from: $0) } ?? []
        return book.map { FreshAddress.Entry(index: $0.index, address: $0.address, made: $0.at, state: .waiting,
                                             root: $0.root, chainId: FreshTx.railgunChain, symbol: nil) }
    }
}
