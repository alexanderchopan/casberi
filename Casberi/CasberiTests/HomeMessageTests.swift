import Foundation
import Testing
@testable import Casberi

/// Home's bubbles say what they are (`HomeMessage`) and stand in runs
/// (`DSThreadRun`), owner 2026-12-14.
struct HomeMessageTests {
    @Test func aSaleIsItsAmount() {
        let sale = HomeMessage.sale(title: "Ada Lovelace · $49.00", tags: ["Payment"], priced: true)
        #expect(sale?.figure == "$49.00")
        #expect(sale?.words == "Ada Lovelace")
    }

    /// Money that left, or might, never stands as large as money that came.
    @Test func onlyMoneyInIsLarge() {
        #expect(HomeMessage.sale(title: "Refund · $12.00", tags: ["Refund"], priced: true) == nil)
        #expect(HomeMessage.sale(title: "Dispute opened · $49.00", tags: ["Dispute"], priced: true) == nil)
        #expect(HomeMessage.sale(title: "Ada Lovelace · $49.00", tags: ["Payment"], priced: false) == nil)
        #expect(HomeMessage.sale(title: "Ada Lovelace paid", tags: ["Payment"], priced: true) == nil)
    }

    @Test func aPersonComesBeforeTheirApp() {
        #expect(HomeMessage.speaker("Uma Patel", app: "Gmail") == "Uma Patel · Gmail")
        #expect(HomeMessage.speaker(nil, app: "Gmail") == "Gmail")
        #expect(HomeMessage.speaker("no-reply@bank.example", app: "Gmail") == "Gmail")
        #expect(HomeMessage.speaker("GitHub", app: "GitHub") == "GitHub")
    }

    @Test func aNameIsSaidOnce() {
        #expect(HomeMessage.words("Uma: new empty states are in Figma", saidBy: "Uma") == "New empty states are in Figma")
        #expect(HomeMessage.words("Can Uma: ship it", saidBy: "Uma") == "Can Uma: ship it")
        #expect(HomeMessage.words("Uma: ", saidBy: "Uma") == "Uma: ")
        #expect(HomeMessage.words("Design review moved", saidBy: nil) == "Design review moved")
    }

    /// One point a run, on its last bubble.
    @Test func anActDropsItsName() {
        #expect(HomeMessage.words("rui liked your video", saidBy: "rui") == "Liked your video")
        #expect(HomeMessage.words("Stripe payout paid", saidBy: "Stripe") == "Stripe payout paid")
    }

    @Test func aRunHasOnePoint() {
        #expect((0..<3).map { DSThreadRun.at($0, of: 3).ends } == [false, false, true])
        #expect(DSThreadRun.at(0, of: 1) == DSThreadRun(opens: true, ends: true))
    }

    /// The first section is told, the next answers it, whichever are drawn.
    @MainActor @Test func sectionsTakeTurns() {
        #expect(FeedScreen.trailingSections(["Build", "Agents", "Social", "Media"]) == ["Agents", "Media"])
        #expect(FeedScreen.trailingSections(["Build", "Social"]) == ["Social"])
        #expect(FeedScreen.trailingSections(["Build"]).isEmpty)
        #expect(FeedScreen.trailingSections([]).isEmpty)
    }

    /// Your reply ends the run over it; the next bubble begins another.
    @Test func aReplyEndsTheRun() {
        let runs = DSThreadRun.runs(answered: [false, true, false, false])
        #expect(runs.map(\.ends) == [false, true, false, true])
        #expect(runs.map(\.opens) == [true, false, true, false])
        #expect(DSThreadRun.runs(answered: []).isEmpty)
    }

    /// A ring is out once its section is reached, and lights again only for
    /// something that lands after.
    @MainActor @Test func aRingGoesOutWhenReached() {
        let seen = ActivitySeen.shared
        seen.forget()
        let first = UUID(), second = UUID(), later = UUID()
        #expect(!seen.rings([]))
        #expect(seen.rings([first, second]))
        seen.reach([first, second])
        #expect(!seen.rings([first, second]))
        #expect(seen.isNew(first), "the dot outlives the ring")
        #expect(seen.rings([later, first, second]))
        seen.mark(later)
        #expect(!seen.rings([later, first, second]))
        // Left with one row never on screen: the next visit rings for it.
        seen.noteShown(first)
        seen.endVisit()
        seen.beginVisit()
        #expect(!seen.isNew(first))
        #expect(seen.rings([first, second]))
        seen.forget()
    }
}
