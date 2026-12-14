import XCTest
@testable import DateCalc

final class DateCalcTests: XCTestCase {
    private static let calendar = CalendarStore(cache: nil).snapshot
    private let gregorian = Calendar(identifier: .gregorian)

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        gregorian.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func resource(_ year: Int) throws -> Data {
        try Data(contentsOf: CalendarStore.resources.appendingPathComponent("\(year).json"))
    }

    func testEveryBundledDayAndAnnualTotals() throws {
        let calendar = Self.calendar
        XCTAssertEqual(calendar.availableYears, Array(2022...2027))
        let expected = [2022: 247, 2023: 247, 2024: 248, 2025: 247, 2026: 247, 2027: 247]
        var total = 0
        for year in calendar.availableYears {
            let source = try CalendarYear.decode(resource(year), year: year)
            let first = date(year, 1, 1)
            for (offset, day) in source.days.enumerated() {
                let current = try XCTUnwrap(gregorian.date(byAdding: .day, value: offset, to: first))
                let result = try calendar.day(on: current)
                XCTAssertEqual(result.date, day.date)
                XCTAssertEqual(result.isWorking, day.isWorking, day.date)
                total += 1
            }
            let count = try calendar.workingDays(from: first, through: date(year, 12, 31), includingStart: true)
            XCTAssertEqual(count, expected[year])
        }
        XCTAssertEqual(total, 2191)
    }

    func testOfficialTransfersAndShortenedSaturday() throws {
        let calendar = Self.calendar
        XCTAssertFalse(try calendar.day(on: date(2026, 3, 9)).isWorking)
        XCTAssertFalse(try calendar.day(on: date(2026, 5, 11)).isWorking)
        XCTAssertEqual(calendar.version(for: 2027), "RU-FEDERAL-2027-v2")
        let saturday = try calendar.day(on: date(2027, 2, 20))
        XCTAssertEqual(saturday.type, .transferredWorking)
        XCTAssertTrue(saturday.isWorking && saturday.shortened)
        XCTAssertEqual(try calendar.day(on: date(2027, 2, 22)).type, .transferredDayOff)
        XCTAssertEqual(try calendar.day(on: date(2024, 2, 29)).date, "2024-02-29")
    }

    func testShiftsAndInclusion() throws {
        let calendar = Self.calendar
        let saturday = date(2027, 2, 20)
        let wednesday = date(2027, 2, 24)
        XCTAssertEqual(try calendar.nextWorkingDay(from: saturday, includingStart: true), saturday)
        XCTAssertEqual(try calendar.nextWorkingDay(from: saturday), wednesday)
        XCTAssertEqual(try calendar.addingWorkingDays(-1, to: wednesday), saturday)
        XCTAssertEqual(try calendar.addingWorkingDays(0, to: saturday), saturday)
        XCTAssertEqual(try calendar.workingDays(from: saturday, through: saturday), 0)
        XCTAssertEqual(try calendar.workingDays(from: saturday, through: wednesday, includingStart: true), 2)
        XCTAssertEqual(try calendar.workingDays(from: saturday, through: wednesday), 1)
        XCTAssertEqual(try calendar.nextWorkingDay(from: date(2026, 12, 30)), date(2027, 1, 11))
    }

    func testMissingYearIsNotAWeekdayGuess() throws {
        let calendar = Self.calendar
        XCTAssertThrowsError(try calendar.nextWorkingDay(from: date(2027, 12, 31))) {
            XCTAssertEqual($0 as? BusinessCalendar.Failure, .missingYear(2028))
        }
        XCTAssertThrowsError(try calendar.addingWorkingDays(-1, to: date(2022, 1, 2))) {
            XCTAssertEqual($0 as? BusinessCalendar.Failure, .missingYear(2021))
        }
        XCTAssertThrowsError(try calendar.workingDays(from: date(2026, 1, 1), through: date(2028, 1, 1)))
        XCTAssertThrowsError(try calendar.workingDays(from: date(2025, 1, 2), through: date(2025, 1, 1)))
    }

    func testLegacyAccessorsUseBusinessCalendar() throws {
        XCTAssertFalse(DateManager.shared.isRealWorking(date(2026, 5, 11)))
        XCTAssertTrue(DateManager.shared.isRealWorking(date(2027, 2, 20)))
        XCTAssertEqual(nextWorkingAfter(date(2027, 2, 22)), date(2027, 2, 24))
        XCTAssertEqual(dateAfterDays(country: "RU", region: "", subregion: "", calendarType: "",
                                     initialDate: date(2026, 3, 6), days: 1,
                                     workingDaysOnly: true, directionFuture: true).0, date(2026, 3, 10))
        let special = HolidayData.shared.specialDays
        XCTAssertTrue(special.contains { $0.stringDate == "2021-12-31" && !$0.isWorking })
        XCTAssertTrue(special.contains { $0.stringDate == "2027-02-20" && $0.isWorking })
    }

    func testCorruptOrPreliminaryDataIsRejected() throws {
        let bytes = try resource(2027)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        XCTAssertThrowsError(try CalendarYear.decode(bytes, year: 2026))
        object["contentHash"] = "sha256:0000"
        XCTAssertThrowsError(try CalendarYear.decode(JSONSerialization.data(withJSONObject: object), year: 2027))
        var days = try XCTUnwrap(object["days"] as? [[String: Any]])
        days.removeFirst()
        object["days"] = days
        XCTAssertThrowsError(try CalendarYear.decode(JSONSerialization.data(withJSONObject: object), year: 2027))
        let existing = Self.calendar.years[2027]
        for (status, version) in [("PRELIMINARY", "v9"), ("OFFICIAL", "v1"), ("OFFICIAL", "v2"), ("OFFICIAL", "v3x")] {
            let candidate = CalendarVersion(year: 2027, status: status, versionId: "RU-FEDERAL-2027-\(version)")
            XCTAssertFalse(candidate.isNewer(than: existing))
        }
        XCTAssertTrue(CalendarVersion(year: 2027, status: "OFFICIAL", versionId: "RU-FEDERAL-2027-v10").isNewer(than: existing))
    }

    func testDownloadCacheAndConcurrentRefresh() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let empty = root.appendingPathComponent("empty")
        let cache = root.appendingPathComponent("cache")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubCalendarProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let store = CalendarStore(resources: empty, cache: cache, session: session)
        let original = store.snapshot
        async let first = store.updated()
        async let second = store.updated()
        let snapshots = await [first, second]
        let cached = await store.updated()
        XCTAssertTrue(original.availableYears.isEmpty)
        for snapshot in snapshots + [cached, CalendarStore(resources: empty, cache: cache).snapshot] {
            XCTAssertEqual(snapshot.availableYears, [2027])
            XCTAssertEqual(snapshot.version(for: 2027), "RU-FEDERAL-2027-v2")
        }
        XCTAssertEqual(StubCalendarProtocol.requests, ["/api/v1/calendars", "/api/v1/calendars/RU-FEDERAL/years/2027"])
        try Data("broken".utf8).write(to: cache.appendingPathComponent("2027.json"))
        XCTAssertEqual(CalendarStore(cache: cache).snapshot.version(for: 2027), "RU-FEDERAL-2027-v2")
    }

    func testOfflineFallback() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [OfflineProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let snapshot = await CalendarStore(cache: nil, session: session).updated()
        XCTAssertEqual(snapshot.availableYears, Self.calendar.availableYears)
        XCTAssertEqual(snapshot.version(for: 2027), "RU-FEDERAL-2027-v2")
    }
}

private final class StubCalendarProtocol: URLProtocol {
    static var requests: [String] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        Self.requests.append(url.path)
        let data: Data
        if url.lastPathComponent == "calendars" {
            data = Data("""
            {"calendars":[{"code":"RU-FEDERAL","years":[
              {"year":2026,"status":"PRELIMINARY","versionId":"RU-FEDERAL-2026-v3"},
              {"year":2027,"status":"OFFICIAL","versionId":"RU-FEDERAL-2027-v2"}
            ]}]}
            """.utf8)
        } else {
            data = try! Data(contentsOf: CalendarStore.resources.appendingPathComponent("2027.json"))
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

private final class OfflineProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}
