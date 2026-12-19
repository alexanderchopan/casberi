import Foundation
import Testing
@testable import Casberi

/// **Which category a biller files under in Addresses** (prd §1106a).
///
/// The catalogue's category when the merchant is an app there, else Wallet.
/// A wrong answer renders as an ordinary filter: Stripe's charges under Wallet
/// instead of Work, or a store filed under an app it only resembles.
struct BillersCategoryTests {

    private static func category(ofOffer name: String) -> String? {
        BridgeCatalog.allOffers.first { $0.name == name }.map(BridgeCatalog.category(of:))
    }

    @Test func aCatalogueAppFilesUnderItsCategory() throws {
        let work = try #require(Self.category(ofOffer: "Stripe"))
        #expect(work != BillersSource.fallbackCategory)
        #expect(BillersSource.category(ofMerchant: "Stripe") == work)
    }

    @Test func aCardsCasingAndWebSuffixStillMatch() throws {
        let work = try #require(Self.category(ofOffer: "Stripe"))
        #expect(BillersSource.category(ofMerchant: "STRIPE.COM") == work)
        #expect(BillersSource.category(ofMerchant: "  stripe ") == work)
    }

    @Test func anUnknownMerchantIsWallet() {
        #expect(BillersSource.category(ofMerchant: "Netflix.com") == "Wallet")
        #expect(BillersSource.category(ofMerchant: "PG&E") == "Wallet")
    }

    @Test func aMerchantThatOnlyResemblesAnAppIsNotFiledThere() {
        // "Apple Store" is not Apple Music, Apple Wallet or Apple Health.
        #expect(BillersSource.category(ofMerchant: "Apple Store") == "Wallet")
        #expect(BillersSource.category(ofMerchant: "Stripe Street Cafe") == "Wallet")
    }
}
