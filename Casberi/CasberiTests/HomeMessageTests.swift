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

    /// What you wrote stands on your side; a run ends where the side turns.
    @MainActor @Test func yourOwnWordsStandOnYourSide() {
        let told = UUID(), also = UUID(), yours = UUID()
        let runs = FeedScreen.sides([told, also, yours], yours: [yours])
        #expect(runs.map(\.opens) == [true, false, true])
        #expect(runs.map(\.ends) == [false, true, true])
        #expect(FeedScreen.sides([], yours: []).isEmpty)
    }

    /// Money that waits says how much; words stay words.
    @Test func anAskOfMoneyIsItsFigure() {
        #expect(HomeMessage.ask("£200 → €235 · Deposit")?.figure == "£200 → €235")
        #expect(HomeMessage.ask("£200 → €235 · Deposit")?.words == "Deposit")
        #expect(HomeMessage.ask("Renew casberi.eth") == nil)
    }

    /// A move's amount, unsigned, under the other side's name.
    @Test func aMoveIsItsAmount() {
        let swap = HomeMessage.move("Swapped 1,240 USDC → 0.4962 ETH on Uniswap")
        #expect(swap?.name == "Uniswap")
        #expect(swap?.figure == "0.4962 ETH")
        #expect(swap?.words == "for 1,240 USDC")
        let got = HomeMessage.move("Received 0.42 ETH from Coinbase")
        #expect(got?.name == "From Coinbase")
        #expect(got?.figure == "0.42 ETH")
        #expect(HomeMessage.move("Renewed casberi.eth") == nil)
        let charge = HomeMessage.move("Blue Bottle · $6.50")
        #expect(charge?.name == "Blue Bottle")
        #expect(charge?.figure == "$6.50")
    }

    /// Your reply ends the run over it; the next bubble begins another.
    @Test func aReplyEndsTheRun() {
        let runs = DSThreadRun.runs(answered: [false, true, false, false])
        #expect(runs.map(\.ends) == [false, true, false, true])
        #expect(runs.map(\.opens) == [true, false, true, false])
        #expect(DSThreadRun.runs(answered: []).isEmpty)
    }

    /// A thing seen on one visit is not new on the next.
    @MainActor @Test func whatWasOnScreenIsSeenOnceYouLeave() {
        let seen = ActivitySeen.shared
        seen.forget()
        let first = UUID(), second = UUID()
        #expect(seen.isNew(first))
        seen.noteShown(first)
        #expect(seen.isNew(first), "it keeps its dot while you look")
        seen.endVisit()
        seen.beginVisit()
        #expect(!seen.isNew(first))
        #expect(seen.isNew(second))
        seen.forget()
    }

    // MARK: What happened, and when (2026-12-15)

    @Test func aCountIsTodaysOrNothing() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(HomeMessage.count("signed_up", series: [1, 52], read: now, now: now)?.hasPrefix("signed_up · 52") == true)
        #expect(HomeMessage.count("signed_up", series: [1, 52], read: now.addingTimeInterval(-3 * 86_400), now: now) == nil)
        #expect(HomeMessage.count("signed_up", series: [1, 0], read: now, now: now) == nil)
        #expect(HomeMessage.count("signed_up", series: [1, 52], read: nil, now: now) == nil)
    }

    @Test func anAskIsNotRepeatedUnderItself() {
        #expect(HomeMessage.under("Payment failed", "Grace Hopper — Subscription payment failed") == "Grace Hopper")
        #expect(HomeMessage.under("Payment failed", "Payment failed · $49.00 · Ada") == "$49.00 · Ada")
        #expect(HomeMessage.under("Review", "Fix the export — quillmark #4") == "Fix the export — quillmark #4")
    }

    @Test func namesBecomeNews() {
        #expect(HomeMessage.stage("Linea", tags: ["Watchlist", "Stage 0"])?.contains("Stage 0") == true)
        #expect(HomeMessage.stage("Linea", tags: ["Watchlist"]) == nil)
        #expect(HomeMessage.aws("api — Alarm", ref: "aws:alarm:api:ALARM:1", tags: []) != HomeMessage.aws("api — Cleared", ref: "aws:alarm:api:OK:1", tags: []))
        #expect(HomeMessage.aws("deploy", ref: "aws:pipeline:1", tags: ["Deploy", "Succeeded"]) == nil)
        #expect(HomeMessage.released("rich 13.9.4", tags: ["Release"]) != nil)
        #expect(HomeMessage.released("fold-tools 1.0", tags: ["Deprecated"]) == nil)
    }

    /// A day kept as noon is never a time nobody set.
    @Test func aPlanSaysWhen() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
        let now = cal.date(from: DateComponents(year: 2027, month: 3, day: 10, hour: 8))!
        func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            cal.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour, minute: minute))!
        }
        func when(_ d: Date, event: Bool = false, allDay: Bool = false) -> String? {
            HomeMessage.when(d, event: event, allDay: allDay, now: now, calendar: cal)
        }
        #expect(when(at(10, 12)) == String(localized: "Today"))
        #expect(when(at(10, 12), event: true) == at(10, 12).formatted(date: .omitted, time: .shortened))
        #expect(when(at(11, 0), event: true, allDay: true) == String(localized: "Tomorrow"))
        #expect(when(at(12, 12)) == at(12, 12).formatted(.dateTime.weekday(.wide)))
        #expect(when(at(9, 12)) == nil)
    }

    @Test func onlyAFreshRunningSessionTypes() {
        let now = Date.now
        let ref = FeedLook.cloudSessionPrefix + "1"
        #expect(HomeMessage.isWorking(ref: ref, tags: ["Running"], moved: now, now: now))
        #expect(!HomeMessage.isWorking(ref: ref, tags: ["Running"], moved: now.addingTimeInterval(-7200), now: now))
        #expect(!HomeMessage.isWorking(ref: ref, tags: ["Completed"], moved: now, now: now))
        // A photo tagged Running is a run, not an agent.
        #expect(!HomeMessage.isWorking(ref: nil, tags: ["Running"], moved: now, now: now))
    }

    /// Home's pill: the section you are in, through scrolls and jumps.
    @Test func thePillKnowsTheSection() {
        let names = ["Needs you", "Build", "Media", "Life"]
        var tops = HomeSections.noting("Needs you", at: 700, in: [:], names: names)
        #expect(HomeSections.current(names, tops: tops, line: 360) == nil)
        tops = HomeSections.noting("Needs you", at: 100, in: tops, names: names)
        #expect(HomeSections.current(names, tops: tops, line: 360) == "Needs you")
        // A jump to Life passes Build and Media without either reporting.
        tops = HomeSections.noting("Life", at: 380, in: tops, names: names)
        #expect(HomeSections.current(names, tops: tops, line: 360) == "Media")
        tops = HomeSections.noting("Life", at: 120, in: tops, names: names)
        #expect(HomeSections.current(names, tops: tops, line: 360) == "Life")
        // And back up: what Life last said no longer counts.
        tops = HomeSections.noting("Build", at: 150, in: tops, names: names)
        #expect(HomeSections.current(names, tops: tops, line: 360) == "Build")
    }
}
