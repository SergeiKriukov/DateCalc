import Foundation

/// Неизменяемый снимок официальных выпусков BusinessCalendar (RU-FEDERAL).
/// Date трактуется как гражданская дата в часовом поясе вызывающего приложения.
public struct BusinessCalendar: Sendable {
    public enum Failure: LocalizedError, Equatable, Sendable {
        case missingYear(Int)
        case invalidCalendar(Int)
        case invalidRange

        public var errorDescription: String? {
            switch self {
            case .missingYear(let year):
                return "В BusinessCalendar нет подтверждённого производственного календаря РФ на \(year) год. Точно определить рабочие дни нельзя."
            case .invalidCalendar(let year):
                return "Не удалось проверить производственный календарь РФ за \(year) год."
            case .invalidRange:
                return "Проверьте даты и направление расчёта."
            }
        }
    }

    public struct Day: Decodable, Sendable {
        public enum Kind: String, Decodable, Sendable {
            case working = "WORKING"
            case shortenedWorking = "SHORTENED_WORKING"
            case transferredWorking = "TRANSFERRED_WORKING"
            case weekend = "WEEKEND"
            case publicHoliday = "PUBLIC_HOLIDAY"
            case transferredDayOff = "TRANSFERRED_DAY_OFF"
            case specialNonWorking = "SPECIAL_NON_WORKING"

            var works: Bool {
                self == .working || self == .shortenedWorking || self == .transferredWorking
            }
        }

        public let date: String
        public let type: Kind
        public let isWorking: Bool
        public let shortened: Bool
        let weekday: Int
        let minutes: [String: Int]
    }

    let years: [Int: CalendarYear]
    private static let store = CalendarStore()
    public static var current: Self { store.snapshot }

    /// Проверка каталога ограничена по частоте. При недоступной сети
    /// возвращается последний проверенный снимок без понижения редакций.
    public static func updated() async -> Self { await store.updated() }

    public var availableYears: [Int] { years.keys.sorted() }
    public func version(for year: Int) -> String? { years[year]?.version.versionId }

    public func day(on date: Date) throws -> Day {
        try day(on: date, civil: Calendar(identifier: .gregorian))
    }

    func day(on date: Date, civil calendar: Calendar) throws -> Day {
        let year = calendar.component(.year, from: date)
        guard let data = years[year] else { throw Failure.missingYear(year) }
        guard let ordinal = calendar.ordinality(of: .day, in: .year, for: date),
              data.days.indices.contains(ordinal - 1) else { throw Failure.invalidRange }
        return data.days[ordinal - 1]
    }

    /// По умолчанию поиск строго после даты. Для переноса срока учитываем и саму дату.
    public func nextWorkingDay(from date: Date, includingStart: Bool = false) throws -> Date {
        if includingStart, try day(on: date).isWorking { return date }
        return try addingWorkingDays(1, to: date)
    }

    /// Знак задаёт направление. Нулевой сдвиг оставляет исходную дату.
    public func addingWorkingDays(_ amount: Int, to date: Date) throws -> Date {
        _ = try day(on: date)
        let calendar = Calendar(identifier: .gregorian)
        let step = amount < 0 ? -1 : 1
        var left = amount
        var current = date
        while left != 0 {
            guard let next = calendar.date(byAdding: .day, value: step, to: current) else {
                throw Failure.invalidRange
            }
            current = next
            if try day(on: current).isWorking { left -= step }
        }
        return current
    }

    /// Для срока начало исключено. Обе границы учитываются только при явном запросе диапазона.
    public static func calendarDays(from start: Date, through end: Date, includingStart: Bool = false) throws -> Int {
        let difference = daysBetween(startDate: start, endDate: end)
        guard difference >= 0 else { throw Failure.invalidRange }
        return difference + (includingStart ? 1 : 0)
    }

    /// Список дат для интерфейсов, показывающих состав периода.
    public struct DayList: Sendable {
        public let dates: [Date]
        public let workingDates: [Date]
    }

    public func dates(from start: Date, through end: Date, includingStart: Bool = false) throws -> DayList {
        var dates = [Date]()
        var working = [Date]()
        try visitDays(from: start, through: end, includingStart: includingStart) { date, day in
            dates.append(date)
            if day.isWorking { working.append(date) }
        }
        return DayList(dates: dates, workingDates: working)
    }

    public func workingDays(from start: Date, through end: Date, includingStart: Bool = false) throws -> Int {
        var count = 0
        try visitDays(from: start, through: end, includingStart: includingStart) { _, day in
            if day.isWorking { count += 1 }
        }
        return count
    }

    private func visitDays(from start: Date, through end: Date, includingStart: Bool,
                           visit: (Date, Day) -> Void) throws {
        let calendar = Calendar(identifier: .gregorian)
        var current = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        guard current <= last else { throw Failure.invalidRange }
        let first = try day(on: current, civil: calendar)
        if includingStart { visit(current, first) }
        while current < last {
            guard let next = calendar.date(byAdding: .day, value: 1, to: current), next > current else {
                throw Failure.invalidRange
            }
            current = next
            visit(current, try day(on: current, civil: calendar))
        }
    }
}
