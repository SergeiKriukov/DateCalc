import XCTest
@testable import DateCalc

final class PeriodTests: XCTestCase {
    let civil = Calendar(identifier: .gregorian)
    let schedule = "000000001111011110000000" // 08–12, 13–17
    let calendar = BusinessCalendar.current

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
        civil.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func testEventDayExcludedEvenWithDifferentTimes() throws {
        let start = date(2026, 12, 14, 18)
        let end = date(2026, 12, 15, 9)
        let range = daysBetweenDates(country: "RU", region: "", subregion: "", calendarType: "working",
                                     startDate: start, endDate: end)
        XCTAssertEqual(range.0, 1)
        XCTAssertEqual(range.1, [date(2026, 12, 15)])
        XCTAssertEqual(range.2, range.1)
        XCTAssertEqual(range.3, range.1)
        let strict = try calendar.dates(from: start, through: end)
        XCTAssertEqual(strict.dates, range.1)
        XCTAssertEqual(strict.workingDates, range.3)
        XCTAssertThrowsError(try calendar.dates(from: end, through: start))
        XCTAssertEqual(DateManager.shared.days(from: start, to: end), 1)
        XCTAssertEqual(try BusinessCalendar.calendarDays(from: start, through: end), 1)
        XCTAssertEqual(try calendar.workingDays(from: start, through: end), 1)
        XCTAssertEqual(try calendar.addingWorkingDays(1, to: start), date(2026, 12, 15, 18))
    }

    func testSameDateExplicitListAndReversal() throws {
        let first = date(2026, 12, 14)
        let next = date(2026, 12, 15)
        for (start, end, include, count) in [(first, first, false, 0), (first, first, true, 1),
                                             (first, next, false, 1), (first, next, true, 2),
                                             (next, first, true, 0)] {
            let result = daysBetweenDates(country: "RU", region: "", subregion: "", calendarType: "working",
                                          startDate: start, endDate: end, includeFirstDay: include)
            XCTAssertEqual(result.0, count)
            XCTAssertEqual(result.1.count, count)
            XCTAssertEqual(result.3.count, count)
        }
        XCTAssertEqual(try BusinessCalendar.calendarDays(from: first, through: first), 0)
        XCTAssertThrowsError(try BusinessCalendar.calendarDays(from: next, through: first))
        XCTAssertEqual(DateManager.shared.days(from: next, to: first), -1)
    }

    func testElapsedFullHoursAreNotTheRemainder() throws {
        let start = date(2026, 12, 14, 8)
        let end = date(2026, 12, 15, 17)
        XCTAssertEqual(DateManager.shared.hours(from: start, to: end), 33)
        XCTAssertEqual(DateManager.shared.hours(from: end, to: start), -33)
        let span = try ClockInterval(startDate: start, startHour: 8, startMinute: 30,
                                     endDate: end, endHour: 17, endMinute: 0)
        XCTAssertEqual(span.elapsedMinutes, 1950)
        XCTAssertEqual(try span.workingMinutes(in: calendar, schedule: schedule), 930)
        XCTAssertEqual(ClockInterval.durationText(minutes: span.elapsedMinutes), "32 ч 30 мин")
    }

    func testPartialDayAndLunch() throws {
        let day = date(2026, 12, 14)
        for (h, m, eh, em, expected) in [(8, 0, 17, 0, 480), (11, 45, 13, 30, 45),
                                         (12, 0, 13, 0, 0), (16, 30, 16, 30, 0), (8, 5, 8, 55, 50)] {
            let span = try ClockInterval(startDate: day, startHour: h, startMinute: m,
                                         endDate: day, endHour: eh, endMinute: em)
            XCTAssertEqual(try span.workingMinutes(in: calendar, schedule: schedule), expected)
            XCTAssertEqual(span.elapsedMinutes, (eh - h) * 60 + em - m)
        }
    }

    func testCrossWeekendShortenedSaturdayAndNewYear() throws {
        let saturday = date(2027, 2, 20)
        let span = try ClockInterval(startDate: saturday, startHour: 8, startMinute: 0,
                                     endDate: date(2027, 2, 24), endHour: 8, endMinute: 30)
        XCTAssertEqual(try span.workingMinutes(in: calendar, schedule: schedule), 450)
        XCTAssertEqual(try span.workingMinutes(in: calendar, schedule: schedule, shortenLastHour: false), 510)
        let newYear = try ClockInterval(startDate: date(2026, 12, 30), startHour: 16, startMinute: 30,
                                        endDate: date(2027, 1, 11), endHour: 9, endMinute: 15)
        XCTAssertEqual(try newYear.workingMinutes(in: calendar, schedule: schedule), 105)
    }

    func testBadTimesAndMissingCalendar() throws {
        let date = date(2028, 1, 3)
        for (hour, minute) in [(18, 30), (24, 0), (-1, 0), (9, 60)] {
            XCTAssertThrowsError(try ClockInterval(startDate: date, startHour: hour, startMinute: minute,
                                                   endDate: date, endHour: 17, endMinute: 0))
        }
        let span = try ClockInterval(startDate: date, startHour: 12, startMinute: 0,
                                     endDate: date, endHour: 13, endMinute: 30)
        XCTAssertEqual(span.elapsedMinutes, 90)
        XCTAssertThrowsError(try span.workingMinutes(in: calendar, schedule: "xyz"))
        XCTAssertThrowsError(try span.workingMinutes(in: calendar, schedule: schedule)) {
            XCTAssertEqual($0 as? BusinessCalendar.Failure, .missingYear(2028))
        }
    }

    func testElapsedTimeAcrossClockChange() throws {
        var local = civil
        local.timeZone = TimeZone(identifier: "America/New_York")!
        let start = local.date(from: DateComponents(year: 2026, month: 3, day: 8))!
        let end = local.date(byAdding: .day, value: 1, to: start)!
        let span = try ClockInterval(startDate: start, startHour: 0, startMinute: 0,
                                     endDate: end, endHour: 0, endMinute: 0, timeZone: local.timeZone)
        XCTAssertEqual(span.elapsedMinutes, 23 * 60)
        XCTAssertThrowsError(try ClockInterval(startDate: start, startHour: 2, startMinute: 30,
                                               endDate: end, endHour: 0, endMinute: 0, timeZone: local.timeZone))
    }
}
