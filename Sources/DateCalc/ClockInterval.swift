import Foundation

/// Фактическое время между двумя местными показаниями часов.
/// В отличие от расчёта срока в днях учитывается и часть начального дня.
public struct ClockInterval: Sendable {
    public enum Failure: LocalizedError, Equatable {
        case invalidTime
        case reversed
        case invalidSchedule

        public var errorDescription: String? {
            switch self {
            case .invalidTime: return "Проверьте время начала и окончания."
            case .reversed: return "Окончание интервала раньше начала."
            case .invalidSchedule: return "Проверьте график рабочих часов."
            }
        }
    }

    public let start: Date
    public let end: Date
    private let civil: Calendar

    public init(startDate: Date, startHour: Int, startMinute: Int,
                endDate: Date, endHour: Int, endMinute: Int,
                timeZone: TimeZone = .current) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func instant(_ date: Date, _ hour: Int, _ minute: Int) throws -> Date {
            guard (0..<24).contains(hour), (0..<60).contains(minute),
                  let value = calendar.date(bySettingHour: hour, minute: minute, second: 0,
                                            of: date, matchingPolicy: .strict, repeatedTimePolicy: .first),
                  calendar.isDate(value, inSameDayAs: date) else { throw Failure.invalidTime }
            return value
        }
        let start = try instant(startDate, startHour, startMinute)
        let end = try instant(endDate, endHour, endMinute)
        guard start <= end else { throw Failure.reversed }
        self.start = start
        self.end = end
        self.civil = calendar
    }

    public var elapsedMinutes: Int { Int(end.timeIntervalSince(start) / 60) }

    /// Строка из 24 нулей и единиц задаёт часовые интервалы местного времени.
    /// При сокращённом дне пропускается последний рабочий час графика.
    public func workingMinutes(in calendar: BusinessCalendar, schedule: String,
                               shortenLastHour: Bool = true) throws -> Int {
        let mask = Array(schedule.utf8)
        guard mask.count == 24, mask.allSatisfy({ $0 == 48 || $0 == 49 }) else {
            throw Failure.invalidSchedule
        }
        let lastHour = mask.lastIndex(of: 49)
        var cursor = start
        var seconds: TimeInterval = 0
        while cursor < end {
            let day = try calendar.day(on: cursor, civil: civil)
            guard let interval = civil.dateInterval(of: .day, for: cursor), interval.end > cursor else {
                throw Failure.invalidTime
            }
            let limit = min(interval.end, end)
            guard day.isWorking else {
                cursor = limit
                continue
            }
            while cursor < limit {
                guard let hour = civil.dateInterval(of: .hour, for: cursor), hour.end > cursor else {
                    throw Failure.invalidTime
                }
                let index = civil.component(.hour, from: cursor)
                let next = min(hour.end, limit)
                if mask[index] == 49 && !(shortenLastHour && day.shortened && index == lastHour) {
                    seconds += next.timeIntervalSince(cursor)
                }
                cursor = next
            }
        }
        return Int(seconds / 60)
    }

    public static func durationText(minutes: Int) -> String {
        "\(minutes / 60) ч \(minutes % 60) мин"
    }
}
