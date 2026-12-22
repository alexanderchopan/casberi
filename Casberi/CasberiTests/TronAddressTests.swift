import Foundation
import Testing
@testable import Casberi

/// A Tron address is refused by name, never followed as another chain's.
@MainActor
struct TronAddressTests {
    /// USDT's own contract on Tron: a real address, its checksum valid.
    static let usdt = "TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t"

    @Test func noOtherChainClaimsIt() {
        // The checksum IS valid, so only the version byte tells it from Bitcoin.
        #expect(BitcoinAddress.base58CheckDecode(Self.usdt)?.first == 0x41)
        #expect(TronAddress.isAddress(Self.usdt))
        #expect(!BitcoinAddress.isAddress(Self.usdt))
        #expect(!SNS.isAddress(Self.usdt))
        #expect(!AddressBook.shared.looksLikeAddress(Self.usdt))
    }

    @Test func followingItSaysWhy() async {
        for typed in [Self.usdt, " \(Self.usdt)\n"] {
            #expect(await WalletFollow.resolve(typed) == .missed(TronAddress.refusal(Self.usdt)!))
        }
        #expect(WalletStore.shared.outcome(ofAdding: Self.usdt) == .invalid)
    }

    @Test func otherAddressesStillPass() {
        #expect(BitcoinAddress.isAddress("1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa"))
        #expect(BitcoinAddress.isAddress("3J98t1WpEZ73CNmQviecrnyiWrnqRhWNLy"))
        // A Solana key that starts with "T" is longer than Tron's 34.
        #expect(SNS.isAddress("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA"))
        #expect(TronAddress.refusal("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA") == nil)
    }
}
