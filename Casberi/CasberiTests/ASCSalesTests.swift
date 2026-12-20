import Foundation
import Testing
@testable import Casberi

/// **Sales are read, not guessed (2026-12-20).** The parse sums Units times
/// Developer Proceeds per currency, counts only units that moved money, and
/// refuses a report whose money columns are missing.
struct ASCSalesTests {
    private let header = "Provider\tSKU\tUnits\tDeveloper Proceeds\tCurrency of Proceeds"

    @Test func sumsPerCurrencyAndCountsPaidUnits() throws {
        let tsv = [header,
                   "APPLE\ta\t3\t2.09\tUSD",
                   "APPLE\ta\t1\t1.50\tEUR",
                   "APPLE\tb\t0\t0.00\tUSD",
                   "APPLE\tc\t5\t0\tUSD"].joined(separator: "\n")
        let day = try #require(ASCSalesParse.day(tsv: tsv, date: "2026-12-19"))
        #expect(abs((day.proceeds["USD"] ?? 0) - 6.27) < 0.0001)
        #expect(day.proceeds["EUR"] == 1.5)
        #expect(day.paidUnits == 4)
    }

    @Test func aRefundNetsAgainstTheSale() throws {
        let tsv = [header, "APPLE\ta\t2\t2.00\tUSD", "APPLE\ta\t-1\t2.00\tUSD"].joined(separator: "\n")
        let day = try #require(ASCSalesParse.day(tsv: tsv, date: "2026-12-19"))
        #expect(day.proceeds["USD"] == 2.0)
        #expect(day.paidUnits == 1)
    }

    @Test func missingMoneyColumnsIsAFailedReadNotNoSales() {
        #expect(ASCSalesParse.day(tsv: "Provider\tSKU\nAPPLE\ta", date: "2026-12-19") == nil)
        #expect(ASCSalesParse.day(tsv: "", date: "2026-12-19") == nil)
    }

    @Test func aReportWithOnlyFreeDownloadsIsAnEmptyDay() throws {
        let day = try #require(ASCSalesParse.day(tsv: header + "\nAPPLE\ta\t9\t0\tUSD", date: "2026-12-19"))
        #expect(day.proceeds.isEmpty)
        #expect(day.paidUnits == 0)
    }

    @Test func vendorNumbersAreDigitsOnly() {
        #expect(ASCSalesParse.isVendorNumber("12345678"))
        #expect(ASCSalesParse.isVendorNumber(" 12345678 "))
        #expect(!ASCSalesParse.isVendorNumber("1234"))
        #expect(!ASCSalesParse.isVendorNumber("12345678901"))
        #expect(!ASCSalesParse.isVendorNumber("1234abcd"))
    }

    @Test func datesAreNewestFirstInPacificTime() {
        // 2026-12-20 03:00 UTC is still 2026-12-19 in Pacific.
        let now = ISO8601DateFormatter().date(from: "2026-12-20T03:00:00Z")!
        #expect(ASCSalesParse.candidateDates(now: now) == ["2026-12-18", "2026-12-17"])
    }

    @Test func gunzipReadsAGzipBody() throws {
        // "hi\n", gzipped.
        let gz = Data([0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0xff,
                       0xcb, 0xc8, 0xe4, 0x02, 0x00,
                       0x7a, 0x7a, 0x6f, 0xed, 0x03, 0x00, 0x00, 0x00])
        let out = try #require(ASCSalesParse.gunzip(gz))
        #expect(String(data: out, encoding: .utf8) == "hi\n")
        #expect(ASCSalesParse.gunzip(Data("plain".utf8)) == Data("plain".utf8))
    }
}
