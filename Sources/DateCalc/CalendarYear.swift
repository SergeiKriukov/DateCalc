import Foundation
import CryptoKit

struct CalendarVersion: Decodable, Equatable, Sendable {
    let year: Int
    let status: String
    let versionId: String

    var revision: Int? {
        let prefix = "RU-FEDERAL-\(year)-v"
        guard status == "OFFICIAL", (1900...2200).contains(year),
              versionId.hasPrefix(prefix), let number = Int(versionId.dropFirst(prefix.count)),
              number > 0, versionId == prefix + String(number) else { return nil }
        return number
    }

    func isNewer(than existing: CalendarYear?) -> Bool {
        guard let revision else { return false }
        return revision > (existing?.version.revision ?? 0)
    }
}

struct CalendarYear: Decodable, Sendable {
    let calendar: String
    let version: CalendarVersion
    let days: [BusinessCalendar.Day]
    let contentHash: String

    private struct Totals: Decodable, Sendable {
        struct Year: Decodable, Sendable {
            let fromDate, toDate: String
            let calendarDays, workingDays, daysOff, shortenedDays: Int
        }
        let year: Year
    }
    private let totals: Totals

    static func decode(_ data: Data, year: Int) throws -> Self {
        let value = try JSONDecoder().decode(Self.self, from: data)
        let bad = BusinessCalendar.Failure.invalidCalendar(year)
        guard value.calendar == "RU-FEDERAL", value.version.year == year,
              value.version.revision != nil else { throw bad }

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let first = utc.date(from: DateComponents(year: year, month: 1, day: 1))!
        let total = value.totals.year
        let count = value.days.count
        guard count == utc.range(of: .day, in: .year, for: first)?.count,
              total.fromDate == "\(year)-01-01", total.toDate == "\(year)-12-31",
              total.calendarDays == count, total.workingDays == value.days.filter(\.isWorking).count,
              total.daysOff == count - total.workingDays,
              total.shortenedDays == value.days.filter(\.shortened).count else { throw bad }

        let weekday = (utc.component(.weekday, from: first) + 5) % 7
        for (i, day) in value.days.enumerated() {
            let date = utc.date(byAdding: .day, value: i, to: first)!
            let iso = String(format: "%04d-%02d-%02d", year, utc.component(.month, from: date), utc.component(.day, from: date))
            guard day.date == iso, day.weekday == (weekday + i) % 7 + 1,
                  day.type.works == day.isWorking, !day.shortened || day.isWorking,
                  day.type != .shortenedWorking || day.shortened else { throw bad }
            for hours in [40, 36, 24] {
                let minutes = day.isWorking ? hours * 12 - (day.shortened ? 60 : 0) : 0
                guard day.minutes["\(hours)h"] == minutes else { throw bad }
            }
        }

        // Канонический SHA-256 по src/core/hash.ts в BusinessCalendar-site.
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawDays = object["days"] as? [[String: Any]],
              let totals = object["totals"] as? [String: Any],
              var yearTotals = totals["year"] as? [String: Any] else { throw bad }
        yearTotals.removeValue(forKey: "hours")
        let fields: Set<String> = ["date", "type", "isWorking", "shortened", "minutes", "transferredFrom", "transferredTo"]
        let payload: [String: Any] = [
            "calendarCode": value.calendar, "year": year,
            "status": value.version.status, "versionId": value.version.versionId,
            "days": rawDays.map { $0.filter { fields.contains($0.key) && !($0.value is NSNull) } },
            "yearTotals": yearTotals
        ]
        let canonical = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys, .withoutEscapingSlashes])
        let hash = SHA256.hash(data: canonical).map { String(format: "%02x", $0) }.joined()
        guard value.contentHash == "sha256:" + hash else { throw bad }
        return value
    }
}
