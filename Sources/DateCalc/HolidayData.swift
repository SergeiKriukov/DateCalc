import Foundation

/// Совместимость с приложениями, использующими список исключений для пятидневки.
/// Для расчётов с проверкой покрытия используйте BusinessCalendar.
public final class HolidayData {
    public static let shared = HolidayData()
    private init() {}

    private let lock = NSLock()
    private var custom: [SpecialDay]?

    public var specialDays: [SpecialDay] {
        get {
            if let custom = lock.withLock({ self.custom }) { return custom }
            let calendar = BusinessCalendar.current
            var result = archive.filter { calendar.years[Int($0.stringDate.prefix(4)) ?? 0] == nil }
            for year in calendar.availableYears {
                guard let days = calendar.years[year]?.days else { continue }
                for day in days where day.isWorking != (day.weekday <= 5) || day.type == .publicHoliday {
                    result.append(SpecialDay(stringDate: day.date, isWorking: day.isWorking))
                }
            }
            return result
        }
        set { lock.withLock { custom = newValue } }
    }

    func isWorking(_ date: Date) -> Bool {
        let custom = lock.withLock { self.custom }
        if custom == nil, let day = try? BusinessCalendar.current.day(on: date) { return day.isWorking }
        let iso = date.shortServerFormat
        return (custom ?? archive).first { $0.stringDate == iso }?.isWorking ?? date.isWorking
    }

    // Архив до начала выпусков BusinessCalendar. Не используется строгим API.
    private let archive = [
            // 2015 - Стандартные праздники
            // Новогодние каникулы
            SpecialDay(stringDate: "2015-01-01", isWorking: false), // Новый год
            SpecialDay(stringDate: "2015-01-02", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2015-01-03", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2015-01-04", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2015-01-05", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2015-01-06", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2015-01-07", isWorking: false), // Рождество Христово
            SpecialDay(stringDate: "2015-01-08", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2015-02-23", isWorking: false), // День защитника Отечества
            SpecialDay(stringDate: "2015-03-08", isWorking: false), // Международный женский день
            SpecialDay(stringDate: "2015-05-01", isWorking: false), // Праздник Весны и Труда
            SpecialDay(stringDate: "2015-05-09", isWorking: false), // День Победы
            SpecialDay(stringDate: "2015-06-12", isWorking: false), // День России
            SpecialDay(stringDate: "2015-11-04", isWorking: false), // День народного единства
            SpecialDay(stringDate: "2015-01-09", isWorking: false),

            // 2016 - Стандартные праздники
            // Новогодние каникулы
            SpecialDay(stringDate: "2016-01-01", isWorking: false), // Новый год
            SpecialDay(stringDate: "2016-01-02", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2016-01-03", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2016-01-04", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2016-01-05", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2016-01-06", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2016-01-07", isWorking: false), // Рождество Христово
            SpecialDay(stringDate: "2016-01-08", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2016-02-23", isWorking: false), // День защитника Отечества
            SpecialDay(stringDate: "2016-03-08", isWorking: false), // Международный женский день
            SpecialDay(stringDate: "2016-05-01", isWorking: false), // Праздник Весны и Труда
            SpecialDay(stringDate: "2016-05-09", isWorking: false), // День Победы
            SpecialDay(stringDate: "2016-06-12", isWorking: false), // День России
            SpecialDay(stringDate: "2016-11-04", isWorking: false), // День народного единства
            SpecialDay(stringDate: "2016-05-03", isWorking: false),
            SpecialDay(stringDate: "2016-03-07", isWorking: false),
            SpecialDay(stringDate: "2016-02-22", isWorking: false),

            // 2017 - Стандартные праздники
            // Новогодние каникулы
            SpecialDay(stringDate: "2017-01-01", isWorking: false), // Новый год
            SpecialDay(stringDate: "2017-01-02", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2017-01-03", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2017-01-04", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2017-01-05", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2017-01-06", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2017-01-07", isWorking: false), // Рождество Христово
            SpecialDay(stringDate: "2017-01-08", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2017-02-23", isWorking: false), // День защитника Отечества
            SpecialDay(stringDate: "2017-03-08", isWorking: false), // Международный женский день
            SpecialDay(stringDate: "2017-05-01", isWorking: false), // Праздник Весны и Труда
            SpecialDay(stringDate: "2017-05-09", isWorking: false), // День Победы
            SpecialDay(stringDate: "2017-06-12", isWorking: false), // День России
            SpecialDay(stringDate: "2017-11-04", isWorking: false), // День народного единства
            SpecialDay(stringDate: "2017-02-24", isWorking: false),
            SpecialDay(stringDate: "2017-05-08", isWorking: false),

            // 2018 - Стандартные праздники
            // Новогодние каникулы
            SpecialDay(stringDate: "2018-01-01", isWorking: false), // Новый год
            SpecialDay(stringDate: "2018-01-02", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2018-01-03", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2018-01-04", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2018-01-05", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2018-01-06", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2018-01-07", isWorking: false), // Рождество Христово
            SpecialDay(stringDate: "2018-01-08", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2018-02-23", isWorking: false), // День защитника Отечества
            SpecialDay(stringDate: "2018-03-08", isWorking: false), // Международный женский день
            SpecialDay(stringDate: "2018-05-01", isWorking: false), // Праздник Весны и Труда
            SpecialDay(stringDate: "2018-05-09", isWorking: false), // День Победы
            SpecialDay(stringDate: "2018-06-12", isWorking: false), // День России
            SpecialDay(stringDate: "2018-11-04", isWorking: false), // День народного единства
            SpecialDay(stringDate: "2018-03-09", isWorking: false),
            SpecialDay(stringDate: "2018-05-02", isWorking: false),
            SpecialDay(stringDate: "2018-04-30", isWorking: false),
            SpecialDay(stringDate: "2018-06-11", isWorking: false),
            SpecialDay(stringDate: "2018-12-31", isWorking: false),

            // 2019 - Стандартные праздники
            // Новогодние каникулы
            SpecialDay(stringDate: "2019-01-01", isWorking: false), // Новый год
            SpecialDay(stringDate: "2019-01-02", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2019-01-03", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2019-01-04", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2019-01-05", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2019-01-06", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2019-01-07", isWorking: false), // Рождество Христово
            SpecialDay(stringDate: "2019-01-08", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2019-02-23", isWorking: false), // День защитника Отечества
            SpecialDay(stringDate: "2019-03-08", isWorking: false), // Международный женский день
            SpecialDay(stringDate: "2019-05-01", isWorking: false), // Праздник Весны и Труда
            SpecialDay(stringDate: "2019-05-09", isWorking: false), // День Победы
            SpecialDay(stringDate: "2019-06-12", isWorking: false), // День России
            SpecialDay(stringDate: "2019-11-04", isWorking: false), // День народного единства
            SpecialDay(stringDate: "2019-05-02", isWorking: false),
            SpecialDay(stringDate: "2019-05-03", isWorking: false),
            SpecialDay(stringDate: "2019-05-10", isWorking: false),

            // 2020 - Стандартные праздники
            // Новогодние каникулы
            SpecialDay(stringDate: "2020-01-01", isWorking: false), // Новый год
            SpecialDay(stringDate: "2020-01-02", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2020-01-03", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2020-01-04", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2020-01-05", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2020-01-06", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2020-01-07", isWorking: false), // Рождество Христово
            SpecialDay(stringDate: "2020-01-08", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2020-02-23", isWorking: false), // День защитника Отечества
            SpecialDay(stringDate: "2020-03-08", isWorking: false), // Международный женский день
            SpecialDay(stringDate: "2020-05-01", isWorking: false), // Праздник Весны и Труда
            SpecialDay(stringDate: "2020-05-09", isWorking: false), // День Победы
            SpecialDay(stringDate: "2020-06-12", isWorking: false), // День России
            SpecialDay(stringDate: "2020-11-04", isWorking: false), // День народного единства
            SpecialDay(stringDate: "2020-05-04", isWorking: false),
            SpecialDay(stringDate: "2020-05-05", isWorking: false),

            // 2021 - Стандартные праздники
            // Новогодние каникулы
            SpecialDay(stringDate: "2021-01-01", isWorking: false), // Новый год
            SpecialDay(stringDate: "2021-01-02", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2021-01-03", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2021-01-04", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2021-01-05", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2021-01-06", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2021-01-07", isWorking: false), // Рождество Христово
            SpecialDay(stringDate: "2021-01-08", isWorking: false), // Новогодние каникулы
            SpecialDay(stringDate: "2021-02-23", isWorking: false), // День защитника Отечества
            SpecialDay(stringDate: "2021-03-08", isWorking: false), // Международный женский день
            SpecialDay(stringDate: "2021-05-01", isWorking: false), // Праздник Весны и Труда
            SpecialDay(stringDate: "2021-05-09", isWorking: false), // День Победы
            SpecialDay(stringDate: "2021-06-12", isWorking: false), // День России
            SpecialDay(stringDate: "2021-11-04", isWorking: false), // День народного единства
            SpecialDay(stringDate: "2021-11-05", isWorking: false),
            SpecialDay(stringDate: "2021-12-31", isWorking: false),
            SpecialDay(stringDate: "2021-02-22", isWorking: false),
    ]
}
