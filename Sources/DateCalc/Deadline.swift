import Foundation

/// Гражданские даты. Все вычисления используют один снимок BusinessCalendar.
public struct Deadline: Sendable {
    public enum Unit: String, Codable, Sendable {
        case calendar = "day", working = "work_day", month
    }

    public enum Rollover: String, Codable, Sendable {
        case nextWorkingDay = "next_working_day", none
    }

    public let event: Date
    public let firstDay: Date
    public let nominal: Date
    public let due: Date
    public let duration: String
    public let versions: [String]
    public let rollover: Rollover
    public let limit: Date?

    /// Для ручного срока сначала прибавляются месяцы, потом дни. Перенос выполняется один раз.
    public init(event: Date, months: Int = 0, days: Int = 0, working: Bool = false,
                rollover: Rollover = .nextWorkingDay, limit: Date? = nil,
                calendar: BusinessCalendar) throws {
        let civil = Calendar(identifier: .gregorian)
        let base = civil.startOfDay(for: event)
        guard (0...1200).contains(months), (0...36500).contains(days), months + days > 0,
              let pivot = civil.date(byAdding: .month, value: months, to: base),
              let first = civil.date(byAdding: .day, value: 1, to: base)
        else { throw BusinessCalendar.Failure.invalidRange }
        self.event = base
        self.rollover = rollover
        let countsWorking = working && days > 0
        if countsWorking {
            nominal = try calendar.addingWorkingDays(days, to: pivot)
        } else {
            guard let date = civil.date(byAdding: .day, value: days, to: pivot) else {
                throw BusinessCalendar.Failure.invalidRange
            }
            nominal = date
        }
        let shifted = try rollover == .nextWorkingDay
            ? calendar.nextWorkingDay(from: nominal, includingStart: true) : nominal
        self.limit = limit.map { civil.startOfDay(for: $0) }
        due = min(shifted, self.limit ?? shifted)
        firstDay = try countsWorking && months == 0 ? calendar.nextWorkingDay(from: base) : first
        guard due >= firstDay, civil.component(.year, from: nominal) <= 9999 else {
            throw BusinessCalendar.Failure.invalidRange
        }

        let start = countsWorking ? pivot : nominal
        let years = civil.component(.year, from: start)...civil.component(.year, from: shifted)
        versions = countsWorking || rollover == .nextWorkingDay ? years.compactMap(calendar.version(for:)) : []
        var parts = [String]()
        if months > 0 { parts.append("\(months) мес.") }
        if days > 0 { parts.append("\(days) \(working ? "раб." : "кал.") дн.") }
        duration = parts.joined(separator: " и ")
    }

    public init(event: Date, value: Int, unit: Unit, rollover: Rollover = .nextWorkingDay,
                limit: Date? = nil, calendar: BusinessCalendar) throws {
        try self.init(event: event, months: unit == .month ? value : 0, days: unit == .month ? 0 : value,
                      working: unit == .working, rollover: rollover, limit: limit, calendar: calendar)
    }
}
