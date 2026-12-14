# DateCalc

[![Swift Package Manager](https://img.shields.io/badge/Swift_Package_Manager-compatible-orange?style=flat-square)](https://swift.org/package-manager/)
[![Platforms](https://img.shields.io/badge/Platforms-macOS%20%7C%20iOS-blue.svg)](https://swift.org)
[![Swift](https://img.shields.io/badge/Swift-5.10+-orange.svg)](https://swift.org)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

Библиотека для подсчёта календарных и рабочих дней с учётом российских праздников и переносов выходных.

<img width="788" alt="image" src="https://github.com/user-attachments/assets/ea4eef62-def0-4ed0-ab83-0f310a8a2ef5">

## ✨ Особенности

- Производственный календарь России на 2022–2027 годы и обновления из BusinessCalendar.
- 🔧 **Простота использования**: Чистый Swift API
- 📱 **Кроссплатформенность**: iOS 15+ и macOS 13+
- 🎯 **Расширения типов**: Удобные методы для `Date` и `Int`

## 📦 Установка

### Swift Package Manager (Рекомендуется)

В Xcode выберите **File > Swift Packages > Add Package Dependency** и введите:

```
https://github.com/SergeiKriukov/DateCalc.git
```

Или добавьте в ваш `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/SergeiKriukov/DateCalc.git", branch: "main")
]
```

### Производственный календарь России

Подключайте пакет через Swift Package Manager, чтобы Xcode включил в приложение файлы календаря.
Пакет содержит федеральную пятидневку `RU-FEDERAL` из BusinessCalendar за 2022–2027 годы.
Выпуски скопированы без изменений из `BusinessCalendar-site/server/php/data` (коммит `663c02c`).
Для 2027 года используется `RU-FEDERAL-2027-v2`.

```swift
import DateCalc

func inspect(_ date: Date) async throws {
    let calendar = await BusinessCalendar.updated()
    let day = try calendar.day(on: date)
    print(day.date, day.type, day.isWorking, day.shortened)
    let next = try calendar.nextWorkingDay(from: date)
    let due = try calendar.nextWorkingDay(from: date, includingStart: true)
    let before = try calendar.addingWorkingDays(-5, to: next)
    let count = try calendar.workingDays(from: before, through: due, includingStart: true)
    print(count, calendar.availableYears)
}
```

- `BusinessCalendar.current` возвращает снимок сразу и работает без сети.
- `await BusinessCalendar.updated()` проверяет [каталог BusinessCalendar](https://calendar.legalic.ru/api/v1/calendars)
  при первом вызове в процессе, затем раз в сутки. После ошибки повтор возможен через пять минут.
  Загружаются только более новые выпуски со статусом `OFFICIAL`. Даты пользователя на сервер не передаются.
  Проверяются версия, полный ряд дат, итоги и SHA-256 по правилам BusinessCalendar.
  Проверенные файлы сохраняются в `Caches/DateCalc/RU-FEDERAL`.
- Используйте один снимок на весь расчёт. Даты считаются по григорианскому календарю в локальном часовом поясе.
  `workingDays` включает конец периода. Начало включается только при `includingStart: true`.
  `nextWorkingDay` по умолчанию ищет строго после даты. Отрицательный сдвиг идёт в прошлое.
- Если для любой даты в расчёте нет подтверждённого выпуска, выбрасывается `BusinessCalendar.Failure.missingYear`.
  Для старых вызовов `DateManager.isRealWorking`, `daysBetweenDates`, `dateAfterDays` и `nextWorkingAfter`
  сохранены непроверенный архив исключений 2015–2021 годов и обычная пятидневка вне известных лет.
  Для расчётов, где важна достоверность календаря, используйте `BusinessCalendar`.

### Дата события, диапазон и часы

Срок в днях отсчитывается со следующей даты. Например, для события 14 декабря и конца 15 декабря
результат равен одному дню. В пределах одной даты результат равен нулю независимо от времени суток.
Последний день входит в период. Сдвиг на ноль сохраняет исходную дату. Для списка, который
явно должен включать обе даты, есть отдельная опция `includingStart: true`.

- `BusinessCalendar.calendarDays(from:through:)` считает календарные дни без обращения к сети.
- `calendar.workingDays(from:through:)` считает рабочие дни. `calendar.dates(from:through:)`
  возвращает календарные и рабочие даты в том же порядке и с теми же границами.
- `daysBetweenDates` сохраняет старую сигнатуру, учитывает `includeFirstDay` и возвращает
  ноль с пустыми списками для обратного диапазона. Для знаковой разности используйте `daysBetween`.

Счёт в часах начинается с указанного момента, включая остаток начального дня.
`DateManager.shared.hours(from:to:)` возвращает полные прошедшие часы, в том числе за полные сутки.
Для расчёта с точностью до минуты используйте `ClockInterval`.

```swift
let interval = try ClockInterval(startDate: start, startHour: 11, startMinute: 45,
                                 endDate: end, endHour: 13, endMinute: 30)
let elapsed = interval.elapsedMinutes
let minutes = try interval.workingMinutes(in: calendar, schedule: "000000001111011110000000")
```

В графике 24 позиции от 00 до 23 часов. Пример соответствует работе с 08 до 12 и с 13 до 17.
На обычном рабочем дне приведённый интервал даёт 105 минут общего и 45 минут рабочего времени.
В сокращённый день исключается последний рабочий час графика. Это поведение отключается
параметром `shortenLastHour: false`. При отсутствии календаря фактическая длительность
по-прежнему доступна, а расчёт по графику выдаёт ошибку. Для неоднозначного местного времени
при переводе часов берётся первое вхождение, несуществующее время отклоняется.

## 🚀 Быстрый старт

```swift
import DateCalc
import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack {
            // Подсчёт рабочих дней между датами
            let workingDays = daysBetweenDates(
                country: "RU",
                region: "",
                subregion: "",
                calendarType: "working",
                startDate: Date(),
                endDate: Date().byAdding(30),
                includeFirstDay: false
            )

            Text("Рабочих дней: \(workingDays.1.count)")

            // Определение даты через N рабочих дней
            let futureDate = dateAfterDays(
                country: "RU",
                region: "",
                subregion: "",
                calendarType: "working",
                initialDate: Date(),
                days: 10,
                workingDaysOnly: true,
                directionFuture: true
            )

            Text("Дата через 10 рабочих дней: \(futureDate.0.shortFormat)")
        }
    }
}
```

## 📚 API Документация

### 🎯 Основные функции расчёта

#### `daysBetweenDates(country:region:subregion:calendarType:startDate:endDate:includeFirstDay:)`
Супер-функция для расчёта количества дней между двумя датами с учётом рабочих/выходных дней.

```swift
let result = daysBetweenDates(
    country: "RU",
    region: "",
    subregion: "",
    calendarType: "working",
    startDate: Date(),
    endDate: Date().byAdding(30),
    includeFirstDay: false
)
// Возвращает: (Int, [Date], [Date], [Date], Bool, Date?)
```

#### `dateAfterDays(country:region:subregion:calendarType:initialDate:days:workingDaysOnly:directionFuture:)`
Определяет дату через заданное количество дней от исходной даты.

```swift
let (date, description) = dateAfterDays(
    country: "RU",
    region: "",
    subregion: "",
    calendarType: "working",
    initialDate: Date(),
    days: 15,
    workingDaysOnly: true,  // Только рабочие дни
    directionFuture: true   // В будущее
)
```

#### `nextWorkingAfter(_ date: Date) -> Date`
Возвращает саму дату, если она рабочая, иначе ближайший рабочий день после неё.

```swift
let nextWorkingDay = nextWorkingAfter(Date())
```

#### `daysBetween(startDate:endDate:) -> Int`
Простой подсчёт календарных дней между двумя датами.

```swift
let days = daysBetween(startDate: startDate, endDate: endDate)
```

### 🕐 Функции конвертации и форматирования

#### Из Unix timestamp:
- `dateTimeString(from unixTime: Int) -> String` - `"2024-01-01 12:00:00"`
- `dateString(from unixTime: Int) -> String` - Короткая дата
- `timeString(from unixTime: Int) -> String` - Только время

#### Парсинг дат:
- `safeDateFrom(stringDate: String?) -> Date` - Безопасное получение даты
- `dateFromServerString(stringDate: String?) -> Date?` - Из формата `"yyyy-MM-dd HH:mm:ss"`
- `dateFromParserString(stringDate: String?) -> Date?` - Из формата `"dd.MM.yyyy"`

#### Утилиты:
- `dateOrStubFrom(serverDate: String?, stub: String) -> String` - Дата или заглушка
- `daysToday(from serverDate: String?) -> Int` - Дней от серверной даты до сегодня

### 🇷🇺 Локализация и склонение

#### Склонение числительных:
- `corrected(days: Int) -> LocalizedStringKey` - Дни (день/дня/дней)
- `correctedRU(days: Int) -> String` - Дни на русском
- `corrected(years: Int) -> LocalizedStringKey` - Годы (год/года/лет)
- `corrected(months: Int) -> LocalizedStringKey` - Месяцы (месяц/месяца/месяцев)

### 👨‍💼 Класс DateManager

Singleton для управления датами: `DateManager.shared`

#### Проверки дат:
```swift
// Проверки unix timestamp
DateManager.shared.isToday(unixTimestamp) // Сегодня?
DateManager.shared.isTodayOrYesterday(unixTimestamp) // Сегодня или вчера?

// Сравнение с датами
DateManager.shared.isStringDate(serverDate, before: date) // Раньше даты?
DateManager.shared.isStringDate(serverDate, after: date)  // Позже даты?
DateManager.shared.isStringDate(serverDate, between: start, and: end) // В диапазоне?
```

#### Работа с периодами:
```swift
DateManager.shared.days(from: startDate, to: endDate) // Количество дней
DateManager.shared.hoursOf(date) // Час местного времени от 0 до 23
```

#### Рабочие дни:
```swift
DateManager.shared.isWorking(date) // Рабочий день? (пн-пт)
DateManager.shared.isRealWorking(date) // Реальный рабочий день с учётом праздников
```

#### Арифметика дат:
```swift
DateManager.shared.nextAfter(date, days: 5)   // Через 5 дней
DateManager.shared.nextAfter(date, months: 2) // Через 2 месяца
DateManager.shared.nextAfter(date, years: 1)  // Через год
DateManager.shared.nextAfter(date, weeks: 3)  // Через 3 недели
```

#### Форматирование и отображение:
```swift
DateManager.shared.dateFromShort("25.12.2024", time: "14:30") // Дата из строки
DateManager.shared.daysText(date) // Текстовое представление периода
DateManager.shared.yearMonthsText(startDate: start, endDate: end) // Период в годах/месяцах
```

### 🏖️ Класс HolidayData

Singleton с данными о праздниках: `HolidayData.shared`

#### `specialDays: [SpecialDay]`
Исключения из пятидневки для совместимости со старым API. Включает архив и актуальные выпуски BusinessCalendar.

```swift
struct SpecialDay {
    let stringDate: String  // "yyyy-MM-dd"
    let isWorking: Bool     // true = рабочий, false = выходной
}
```

### 📅 Расширение Date

Удобные свойства и методы для работы с датами.

#### Границы периодов:
```swift
date.weekStart   // Начало недели
date.weekEnd     // Конец недели
date.monthStart  // Начало месяца
date.monthEnd    // Конец месяца
date.yearStart   // Начало года
date.yearEnd     // Конец года
```

#### Компоненты даты:
```swift
date.dayInt    // День месяца (1-31)
date.monthInt  // Месяц (1-12)
date.yearInt   // Год
```

#### Форматы строк:
```swift
date.shortFormat       // "25.12.2024"
date.shortFormatHM     // "25.12.2024 14:30"
date.serverFormat      // "2024-12-25 14:30:00"
date.shortServerFormat // "2024-12-25"
date.logFormat         // "14:30:00"
```

#### Unix форматы:
```swift
date.unixFormat        // Int timestamp
date.todayUnixFormat   // Timestamp на сегодня
```

#### Проверки:
```swift
date.isToday           // Сегодня?
date.isBeforeToday     // Раньше сегодня?
date.isWorking         // Рабочий день? (пн-пт)
date.isTodayOrTomorrow // Сегодня или завтра?
date.isTodayOrYesterday // Сегодня или вчера?
```

#### Навигация:
```swift
date.nextDay           // Следующий день
date.dayBefore         // Предыдущий день
date.startOfDay        // Начало дня (00:00)
date.endOfDay          // Конец дня (23:59)
date.zeroHours         // Дата без времени
```

#### Арифметика:
```swift
date.byAdding(5)           // +5 дней
date.byAddingMonths(2)     // +2 месяца
date.byAddingYears(1)      // +1 год
date.byAddingMinutes(90)   // +90 минут
```

### 🔢 Расширение Int

#### `absolute: Int`
Модуль числа (абсолютное значение).

```swift
let positive = (-5).absolute // 5
let stillPositive = 10.absolute // 10
```

### 📋 Модели данных

#### `CalendarDataPoint`
Точка данных для календаря (id, date, value).

#### `CourtProcedure`, `CourtFiling`, `Deadline`

`CourtProcedure` определяет вид производства и суд первой инстанции. Выбирайте действие из `procedure.filings`. У каждого действия есть `basis` с указанием, какой факт должен подтверждать дату. Старый массив `legalEvents` оставлен для совместимости и помечен устаревшим.

#### `ExpirationPeriod`
Перечисление периодов истечения срока.

```swift
enum ExpirationPeriod: Int {
    case year        // Через год
    case halfYear    // Через полгода
    case quarter     // Через квартал
    case month       // Через месяц
    case halfMonth   // Через полмесяца
    case week        // Через неделю
    case days        // Через дни
}
```

## 💡 Примеры использования

### Расчёт срока исковой давности

```swift
// Дата подачи иска
let filingDate = Date()

// Дата истечения срока (3 года)
let expirationDate = DateManager.shared.nextAfter(filingDate, years: 3)

// Проверка, не истёк ли срок
let isExpired = DateManager.shared.isStringDate(nil, before: expirationDate)
```

### Подсчёт рабочих дней в месяце

```swift
let calendar = Calendar.current
let components = calendar.dateComponents([.year, .month], from: Date())
let startOfMonth = calendar.date(from: components)!

let endOfMonth = calendar.date(byAdding: DateComponents(month: 1, day: -1), to: startOfMonth)!

let result = daysBetweenDates(
    country: "RU", region: "", subregion: "",
    calendarType: "working",
    startDate: startOfMonth,
    endDate: endOfMonth,
    includeFirstDay: true
)

print("Рабочих дней в месяце: \(result.1.count)")
```

### Форматирование дат для отображения

```swift
extension Date {
    var displayFormat: String {
        if self.isToday {
            return "Сегодня"
        } else if self.isTodayOrYesterday(Date().timeIntervalSince1970.unixFormat) {
            return "Вчера"
        } else {
            return self.shortFormat
        }
    }
}
```

### Работа с юридическими сроками

Для подтверждённых фактов обычного арбитражного иска можно получить правило кассации после апелляции и вычислить дату.

```swift
func lastFilingDay(fullAppellateDecision: Date) async throws -> Date {
    let rule = try await CourtRules.shared.rule(for: .arbitration, filing: .cassation)
    let calendar = await BusinessCalendar.updated()
    let period = try rule.calculate(event: fullAppellateDecision, outcome: "decision_upheld", calendar: calendar)
    return period.due
}
```

- Поддерживаются обычное исковое, упрощённое и приказное производства по ГПК и АПК. Доступны только проверенные сочетания событий. Уведомление об обеспечении, получение приказа и изготовление полного акта — разные основания. Жалобу по делу мирового судьи после апелляции и заявление по дате публикации в упрощённом арбитражном производстве оставляем для отдельной проверки.
- После выбора подтверждённых параметров клиент передаёт в `POST /api/workflow-selection/evaluate` только коды производства и суда. По выбранному коду загружает граф v3 с events.legalic.ru. Локальная копия используется до 10 минут. Без доступного подтверждённого правила, при неоднозначности или при необходимости дополнительного факта клиент возвращает ошибку.
- Из графа читаются нормативные сроки для конкретной пары событий, ограничения по исходу, дате действия, суду и переносу. Граф описывает текущие правила. Для исторических дел отдельно проверяйте редакцию нормы. В приложениях macOS и iOS есть готовая форма `CourtDeadlineView(eventDate: $date)`.
- Для заданного вручную периода используйте `try Deadline(event: date, value: count, unit: .working, calendar: calendar)`. Единицы — `.working`, `.calendar` и `.month`. День события исключён. `firstDay` — первый учтённый день, `nominal` — дата до переноса, `due` — итог. `rollover: .none` отключает перенос. Внешний предел можно передать как `limit`.

## 🎯 Продвинутые возможности

### Учёт праздников и переносов

Библиотека автоматически учитывает:
- ✅ Новогодние каникулы (1-8 января)
- ✅ Рождество Христово (7 января)
- ✅ День защитника Отечества (23 февраля)
- ✅ Международный женский день (8 марта)
- ✅ Праздник Весны и Труда (1 мая)
- ✅ День Победы (9 мая)
- ✅ День России (12 июня)
- ✅ День народного единства (4 ноября)
- ✅ Все переносы выходных дней по постановлениям правительства

### Локализация

Автоматическая локализация для русского языка:
- Правильное склонение числительных
- Локализованные строки для интерфейса
- Поддержка русской локали в форматерах дат

## 📋 Требования

- **iOS**: 15.0+
- **macOS**: 13.0+
- **Swift**: 5.10+
- **Xcode**: 14.0+

## 🧪 Тестирование

```bash
swift test
```

## 📄 Лицензия

DateCalc доступна под лицензией MIT. Подробности в файле [LICENSE](LICENSE).

## 🤝 Вклад в развитие

Все issue reports, feature requests, pull requests и GitHub звёзды приветствуются!

### Как внести вклад:
1. Fork репозиторий
2. Создайте feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit изменения (`git commit -m 'Add some AmazingFeature'`)
4. Push в branch (`git push origin feature/AmazingFeature`)
5. Откройте Pull Request

## 📞 Автор

**Sergei Kriukov**

## 🌟 Поддержка проекта

Если вам нравится проект, поставьте звезду! ⭐

## 📱 Проекты, использующие DateCalc

- [Подсчёт дней](https://apps.apple.com/ru/app/%D0%BF%D0%BE%D0%B4%D1%81%D1%87%D1%91%D1%82-%D0%B4%D0%BD%D0%B5%D0%B9/id6593683947) - Приложение для подсчёта календарных и рабочих дней
- [LawMatic Стадии дела](https://apps.apple.com/ru/app/lawmatic-%D1%81%D1%82%D0%B0%D0%B4%D0%B8%D0%B8-%D0%B4%D0%B5%D0%BB%D0%B0/id6736532991?mt=12) - Управление стадиями юридических дел
- [Анализ бюллетеней](https://apps.apple.com/ru/app/%D0%B0%D0%BD%D0%B0%D0%BB%D0%B8%D0%B7-%D0%B1%D1%8E%D0%BB%D0%BB%D0%B5%D1%82%D0%B5%D0%BD%D0%B5%D0%B9/id6736532866) - Анализ судебных бюллетеней
- [CaseTracker](https://apps.apple.com/ru/app/casetracker/id6742750052) - Отслеживание судебных дел

---

*Создано с ❤️ для юридического сообщества*
