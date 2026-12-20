import Foundation

/// App Store Connect's SALES, the half `AppStoreConnectBridge` deferred
/// (2026-12-20, user: "ok add it"): what your apps earned on the newest day
/// Apple has published.
///
/// **A STATE, NOT A FEED.** Proceeds move every day, so they land as one
/// figure that updates in place (`ASCSalesState.latest`), never as a row a day
/// (module doctrine §216, which kept them out of the first cut). The connect
/// page draws it; nothing here writes a `Thing`.
///
/// **ONLY YOUR OWN VENDOR NUMBER.** The Sales Reports API is keyed by the
/// account's vendor number, which Apple prints in Sales and Trends. It is
/// typed once and kept in the Keychain beside the key (`ASCAuth.vendorVaultKey`);
/// it is not a secret, and it is never in the tree (the origin is public).
///
/// **THE ROLE.** A Developer key cannot read sales. Apple answers 403, and the
/// page says which role does (Sales, Finance, App Manager or Admin) rather
/// than reading as a refused key.
///
/// **ONE GET, GZIPPED.** `GET /v1/salesReports` answers a gzipped TSV, a day
/// late. Reports are dated in Pacific time, so "yesterday" is Pacific
/// yesterday, and a day not yet published (404) falls back one day. Every
/// request here is a GET through `IngestSupport.sendRequest`, the funnel the
/// receipts screen accounts for. This file issues no write.
///
/// Foundation only, so `ASCSalesTests` exercises the parse without a key.

/// One published day: proceeds per currency (never converted, never summed
/// across currencies) and the paid units behind them.
struct ASCSalesDay: Codable, Equatable {
    /// `yyyy-MM-dd`, Pacific, the report's own date.
    var date: String
    /// Currency of proceeds → amount. Refunds are negative, so a day can net
    /// below zero.
    var proceeds: [String: Double]
    /// Units that earned or returned money. A free download is not one.
    var paidUnits: Int
}

enum ASCSalesParse {

    /// The report's rows, summed. Nil when the columns that carry money are
    /// missing: an unreadable report is a failed read, never "no sales".
    static func day(tsv: String, date: String) -> ASCSalesDay? {
        let lines = tsv.split(whereSeparator: \.isNewline).map(String.init)
        guard let head = lines.first else { return nil }
        let columns = head.components(separatedBy: "\t")
        guard let units = columns.firstIndex(of: "Units"),
              let proceeds = columns.firstIndex(of: "Developer Proceeds"),
              let currency = columns.firstIndex(of: "Currency of Proceeds") else { return nil }
        let widest = max(units, proceeds, currency)
        var totals: [String: Double] = [:]
        var paid = 0
        for line in lines.dropFirst() {
            let cells = line.components(separatedBy: "\t")
            guard cells.count > widest,
                  let count = Int(cells[units].trimmingCharacters(in: .whitespaces)),
                  let each = Double(cells[proceeds].trimmingCharacters(in: .whitespaces)) else { continue }
            let code = cells[currency].trimmingCharacters(in: .whitespaces)
            // Developer Proceeds is PER UNIT; a refund is a negative Units.
            let earned = Double(count) * each
            guard earned != 0, !code.isEmpty else { continue }
            totals[code, default: 0] += earned
            paid += count
        }
        return ASCSalesDay(date: date, proceeds: totals, paidUnits: paid)
    }

    /// The two dates to try, newest first: Pacific yesterday, then the day
    /// before it, for a report Apple has not published yet.
    static func candidateDates(now: Date = .now) -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        let format = DateFormatter()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return [1, 2].compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: now).map(format.string(from:))
        }
    }

    /// A vendor number is digits, six to ten of them. Anything else is a typo
    /// caught before a request.
    static func isVendorNumber(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (6...10).contains(t.count) && t.allSatisfy(\.isASCII) && t.allSatisfy(\.isNumber)
    }

    /// The bytes of a gzip file, inflated. Apple answers `application/a-gzip`
    /// and URLSession does not unwrap it. A body that is not gzip is passed
    /// through, in case a proxy already did.
    static func gunzip(_ data: Data) -> Data? {
        let bytes = [UInt8](data)
        guard bytes.count > 2, bytes[0] == 0x1f, bytes[1] == 0x8b else { return data }
        guard bytes.count > 18, bytes[2] == 8 else { return nil }
        let flags = bytes[3]
        var at = 10
        if flags & 4 != 0 {
            guard at + 2 <= bytes.count else { return nil }
            at += 2 + Int(bytes[at]) + Int(bytes[at + 1]) << 8
        }
        for flag: UInt8 in [8, 16] where flags & flag != 0 {
            while at < bytes.count, bytes[at] != 0 { at += 1 }
            at += 1
        }
        if flags & 2 != 0 { at += 2 }
        // The last eight bytes are the CRC and the length; the rest is raw
        // DEFLATE, which is what `.zlib` means to NSData.
        guard at < bytes.count - 8 else { return nil }
        let body = Data(bytes[at..<(bytes.count - 8)])
        return try? (body as NSData).decompressed(using: .zlib) as Data
    }
}

enum ASCSalesState {
    private static let latestKey = "asc.sales.latest"
    private static let failureKey = "asc.sales.failure"

    /// The newest published day this device has read.
    static var latest: ASCSalesDay? {
        get {
            guard let data = UserDefaults.standard.data(forKey: latestKey) else { return nil }
            return try? JSONDecoder().decode(ASCSalesDay.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: latestKey)
            } else {
                UserDefaults.standard.removeObject(forKey: latestKey)
            }
        }
    }

    /// Why the last read failed, in the person's words, or nil.
    static var failure: String? {
        get { UserDefaults.standard.string(forKey: failureKey) }
        set { UserDefaults.standard.set(newValue, forKey: failureKey) }
    }

    static func clear() {
        latest = nil
        failure = nil
    }

    /// "Yesterday · $12.40 · 2 sold", or what is true instead.
    static func line() -> String? {
        guard ASCAuth.hasVendor else { return nil }
        if let failure { return failure }
        guard let day = latest else {
            return String(localized: "No sales report from Apple yet.")
        }
        let when = ASCSalesParse.candidateDates().first == day.date
            ? String(localized: "Yesterday") : day.date
        // A day that nets to zero says so, with no sign and no colour.
        let amounts = day.proceeds.keys.sorted().compactMap { code -> String? in
            let amount = (day.proceeds[code] ?? 0)
            guard (amount * 100).rounded() != 0 else { return nil }
            return amount.formatted(.currency(code: code))
        }
        guard !amounts.isEmpty else {
            return String(localized: "\(when) · No sales")
        }
        return ([when] + amounts + [String(localized: "\(day.paidUnits) sold")])
            .joined(separator: " · ")
    }
}

enum ASCSalesFetch {

    enum Outcome: Equatable {
        case day(ASCSalesDay)
        /// Apple has published neither day yet, or there were no sales.
        case none
        /// 401/403: the key's role cannot read sales.
        case forbidden
        /// 400: the vendor number is not one Apple knows.
        case badVendor
        case unreachable
    }

    static func report(vendor: String, token: String, now: Date = .now) async -> Outcome {
        for date in ASCSalesParse.candidateDates(now: now) {
            let query = [("filter[frequency]", "DAILY"), ("filter[reportType]", "SALES"),
                         ("filter[reportSubType]", "SUMMARY"), ("filter[vendorNumber]", vendor),
                         ("filter[reportDate]", date), ("filter[version]", "1_0")]
            var parts = URLComponents(string: "\(ASCFetch.base)/salesReports")
            parts?.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
            guard let url = parts?.url else { return .unreachable }
            var request = URLRequest(url: url)
            request.setValue(ASCAuth.header(token), forHTTPHeaderField: "Authorization")
            request.setValue("application/a-gzip, application/json", forHTTPHeaderField: "Accept")
            guard let (data, http) = await IngestSupport.sendRequest(request, service: "App Store Connect") else {
                return .unreachable
            }
            switch http.statusCode {
            case 200:
                guard let raw = ASCSalesParse.gunzip(data),
                      let text = String(data: raw, encoding: .utf8),
                      let day = ASCSalesParse.day(tsv: text, date: date) else { return .unreachable }
                return .day(day)
            case 404: continue
            case 400: return .badVendor
            case 401, 403: return .forbidden
            default: return .unreachable
            }
        }
        return .none
    }
}

enum ASCSalesIngest {

    /// One read, run beside the pass that lands verdicts. Does nothing until a
    /// vendor number is saved. A failed read keeps the last good day and says
    /// why; it never clears the figure to zero.
    static func refresh(token: String) async {
        guard ASCAuth.hasVendor else { return }
        let outcome = await ASCSalesFetch.report(vendor: ASCAuth.storedVendor, token: token)
        apply(outcome)
    }

    static func apply(_ outcome: ASCSalesFetch.Outcome) {
        switch outcome {
        case .day(let day):
            ASCSalesState.latest = day
            ASCSalesState.failure = nil
        case .none:
            ASCSalesState.failure = nil
        case .forbidden:
            ASCSalesState.failure = String(localized: "This key can't read sales. Give it the Sales, Finance, App Manager or Admin role.")
        case .badVendor:
            ASCSalesState.failure = String(localized: "Apple doesn't know that vendor number.")
        case .unreachable:
            // A dropped connection says nothing about the sales.
            break
        }
    }
}
