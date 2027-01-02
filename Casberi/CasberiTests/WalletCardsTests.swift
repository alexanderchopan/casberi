import Foundation
import SwiftData
import Testing
@testable import Casberi

/// **Which of the Wallet's card rows are spends** (step 2).
///
/// Five seats, three shapes of room. The onchain cards defer to
/// `CardSpendSeat`; Apple Wallet's room also holds bank moves, dues,
/// price creep and silences; a refund on any of them is money back, not a
/// spend. Each wrong answer here renders as an ordinary total.
@MainActor
struct WalletCardsTests {

    private static func row(_ kind: ThingKind = .transaction, source: String, ref: String?,
                            tags: [String] = [], amount: Double? = 10, currency: String? = "USD",
                            daysAgo: Double = 1) -> Thing {
        let thing = Thing(kind: kind, title: "t", content: "c", source: source,
                          capturedAt: Date().addingTimeInterval(-daysAgo * 86_400), sourceRef: ref)
        thing.tags = tags
        thing.priceValue = amount
        thing.priceCurrency = currency
        return thing
    }

    @Test func anAppleCardPurchaseIsASpend() {
        #expect(WalletCards.isSpend(Self.row(source: AppleWalletBridge.sourceName, ref: "a",
                                             tags: ["Card"])))
    }

    /// Apple Cash and bank moves land in the same room, tagged Bank.
    @Test func aBankMoveIsNotASpend() {
        #expect(!WalletCards.isSpend(Self.row(source: AppleWalletBridge.sourceName, ref: "a",
                                              tags: ["Bank"])))
    }

    @Test func aRefundIsNotASpend() {
        #expect(!WalletCards.isSpend(Self.row(source: AppleWalletBridge.sourceName, ref: "a",
                                              tags: ["Card", "Refund"])))
    }

    /// Paying a card off is your own money moved: no spend, no refund, and
    /// nothing in or out of Transactions.
    @Test func aCardPaidOffIsNeitherSpentNorIn() {
        let paid = Self.row(source: AppleWalletBridge.sourceName, ref: "applewallet:txn:1",
                            tags: ["Card", "Payment"], amount: 612)
        paid.transferDirection = "received"
        paid.transferCounterparty = "ACH Deposit"
        #expect(!WalletCards.isSpend(paid))
        #expect(SpendingSource.payer(of: paid) == nil)
        #expect(SpendingSource.charges(from: [paid]).isEmpty)
        #expect(WalletActivityMoney.flow(FeedScreen.walletActivityEntries([paid])) == .init())
    }

    /// A day and its month say one figure: a pending charge is in both, and a
    /// hold no shop ever settled is in neither.
    @Test func aPendingChargeCountsInItsDayAndItsMonthUntilItIsADroppedHold() {
        func charge(_ daysAgo: Double, _ state: String) -> Thing {
            let t = Self.row(source: AppleWalletBridge.sourceName, ref: "applewallet:txn:\(daysAgo)",
                             tags: ["Card", state], amount: 20, daysAgo: daysAgo)
            t.transferDirection = "sent"; t.transferAmount = "$20.00"; t.transferCounterparty = "Shop"
            return t
        }
        for (row, counts) in [(charge(1, "Pending"), true), (charge(13, "Pending"), true),
                              (charge(15, "Pending"), false), (charge(15, "Settled"), true)] {
            #expect(SpendingSource.charges(from: [row]).map(\.amount) == (counts ? [20] : []))
            #expect(WalletActivityMoney.flow(FeedScreen.walletActivityEntries([row])).outUSD == (counts ? 20 : 0))
        }
    }

    /// Checking to Apple Card is one move, so the bank's leg is not money out.
    @Test func aBankTransferToTheAppleCardPairs() {
        let paid = Self.row(source: AppleWalletBridge.sourceName, ref: "applewallet:txn:1",
                            tags: ["Card", "Payment"], amount: 612)
        paid.transferDirection = "received"; paid.transferAmount = "$612.00"; paid.authorHandle = "Apple Card"
        let left = Self.row(source: SimpleFINShape.source, ref: "simplefin:txn:a:1", amount: 612, daysAgo: 2)
        left.transferDirection = "sent"; left.transferAmount = "$612.00"; left.authorHandle = "Checking"
        #expect(FeedScreen.walletOwnPairs([paid, left]).count == 1)
        #expect(WalletActivityMoney.flow(FeedScreen.walletActivityEntries([paid, left])).outUSD == 0)
    }

    @Test func aCreditIsARefundOnlyWhenAShopGaveItBack() {
        typealias F = AppleWalletBridge.Flow
        #expect(F.read(credit: false, isCard: true, shop: true, type: .unsaid) == .spent)
        #expect(F.read(credit: true, isCard: true, shop: true, type: .unsaid) == .refund)
        #expect(F.read(credit: true, isCard: true, shop: false, type: .refund) == .refund)
        #expect(F.read(credit: true, isCard: true, shop: false, type: .unsaid) == .cardPayment)
        #expect(F.read(credit: true, isCard: true, shop: true, type: .moved) == .cardPayment)
        #expect(F.read(credit: true, isCard: false, shop: true, type: .moved) == .deposit)
        #expect(AppleWalletBridge.tags(isCard: true, flow: .cardPayment, isSettled: true) == ["Card", "Payment"])
    }

    /// A statement due date is a reminder in that room, and belongs in
    /// Coming up, not in what the cards spent.
    @Test func anAppleWalletDueIsNotASpend() {
        #expect(!WalletCards.isSpend(Self.row(.reminder, source: AppleWalletBridge.sourceName,
                                              ref: "due", tags: ["Card"])))
    }

    @Test func etherFiDefersToTheSharedSeatRule() {
        #expect(WalletCards.isSpend(Self.row(source: EtherFiCash.source,
                                             ref: EtherFiCash.spendRefPrefix + "0xabc:3")))
        #expect(!WalletCards.isSpend(Self.row(source: EtherFiCash.source,
                                              ref: "etherfi:unstake:0xabc")))
    }

    @Test func aPrivacyTransactionIsASpend() {
        #expect(WalletCards.isSpend(Self.row(source: WalletCards.privacySource,
                                             ref: "privacy:txn:abc")))
    }

    /// The Wallet's own transfers ride the same query and are never spends.
    @Test func aWalletTransferIsNotASpend() {
        #expect(!WalletCards.isSpend(Self.row(source: CategoryFold.walletRoom, ref: "w")))
    }

    @Test func onlyTheWalletCarriesTheCardSeats() {
        #expect(RoomAccounts.rides(room: CategoryFold.walletRoom, source: MetaMaskCardBridge.source))
        #expect(!RoomAccounts.rides(room: "Markets", source: MetaMaskCardBridge.source))
        #expect(RoomAccounts.roomSources("Markets") == ["Markets"])
        #expect(RoomAccounts.roomSources(CategoryFold.walletRoom).first == CategoryFold.walletRoom)
    }
}
