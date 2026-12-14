#if os(macOS) || os(iOS)
import SwiftUI

/// Выбор подтверждённых обстоятельств в калькуляторах. Периоды приходят из Legalic.
public struct CourtDeadlineView: View {
    @Binding private var eventDate: Date
    @State private var procedure: CourtProcedure?

    public init(eventDate: Binding<Date>) {
        _eventDate = eventDate
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Производство", selection: $procedure) {
                Text("Выберите суд и порядок").tag(nil as CourtProcedure?)
                ForEach(CourtProcedure.allCases, id: \.self) { item in
                    Text(item.title).tag(Optional(item))
                }
            }
            .pickerStyle(.menu)
            if let procedure {
                FilingPicker(procedure: procedure, date: $eventDate).id(procedure)
            } else {
                Text("Укажите подтверждённые сведения о деле. Дата и документы остаются на устройстве.")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FilingPicker: View {
    let procedure: CourtProcedure
    @Binding var date: Date
    @State private var filing: CourtFiling?

    var body: some View {
        Picker("Действие", selection: $filing) {
            Text("Что требуется сделать?").tag(nil as CourtFiling?)
            ForEach(procedure.filings, id: \.self) { item in
                Text(item.title).tag(Optional(item))
            }
        }
        .pickerStyle(.menu)
        if let filing {
            FilingForm(procedure: procedure, filing: filing, date: $date).id(filing)
        }
    }
}

private struct FilingForm: View {
    let procedure: CourtProcedure
    let filing: CourtFiling
    @Binding var date: Date
    @State private var outcome: String?
    @State private var rule: CourtRule?
    @State private var error: String?
    @State private var calendar = BusinessCalendar.current
    @State private var attempt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(filing.basis).font(.headline)
            DatePicker("Дата события", selection: $date, displayedComponents: .date)
                .datePickerStyle(.compact)
                .environment(\.calendar, Calendar(identifier: .gregorian))
            if let rule {
                if !rule.outcomes.isEmpty {
                    Picker("Исход", selection: $outcome) {
                        Text(rule.allowsUnknownOutcome ? "Не указан" : "Выберите исход").tag(nil as String?)
                        ForEach(rule.outcomes, id: \.self) { code in
                            Text(outcomeTitle(code)).tag(Optional(code))
                        }
                        Text("Другой исход").tag(Optional("other"))
                    }
                    .pickerStyle(.menu)
                }
                Divider()
                switch Result(catching: { try rule.calculate(event: date, outcome: outcome, calendar: calendar) }) {
                case .success(let result):
                    summary(result)
                case .failure(let failure):
                    Text(failure.localizedDescription).foregroundStyle(.secondary)
                }
                if let link = rule.explanation {
                    Link("Правило расчёта в Legalic", destination: link)
                }
                Text("Использована текущая схема. Для прошлых событий проверьте редакцию нормы на дату дела.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if let error {
                Text(error).foregroundStyle(.secondary)
                Button("Повторить") { attempt += 1 }
            } else {
                ProgressView("Проверяем правило Legalic…")
            }
        }
        .task(id: attempt) {
            error = nil
            do {
                let current = try await CourtRules.shared.rule(for: procedure, filing: filing)
                let snapshot = await BusinessCalendar.updated()
                try Task.checkCancellation()
                calendar = snapshot
                rule = current
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    private func outcomeTitle(_ code: String) -> String {
        switch code {
        case "decision_upheld", "upheld": return "Оставлено без изменения"
        case "decision_changed", "modified": return "Изменено"
        case "left_in_force": return "Оставлен в силе один из актов"
        case "new_act_adopted", "reversed_new_decision": return "Принят новый акт"
        case "proceedings_terminated", "terminated": return "Производство прекращено"
        case "left_without_consideration": return "Оставлено без рассмотрения"
        default: return code
        }
    }

    private func display(_ date: Date) -> String {
        date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "ru_RU")))
    }

    @ViewBuilder private func summary(_ result: Deadline) -> some View {
        let today = Date()
        let left = daysBetween(startDate: today, endDate: result.due)
        Text("\(result.duration) · Первый учитываемый день — \(display(result.firstDay))")
        if result.nominal != result.due {
            Text("\(display(result.nominal)) — нерабочий день. Срок перенесён.")
                .foregroundStyle(.secondary)
        }
        Text("Последний день — \(display(result.due))")
            .font(.title2.bold()).monospacedDigit()
        if left < 0 {
            Text("Срок истёк. Прошло календарных дней — \(-left).")
        } else if left == 0 {
            Text("Сегодня последний день срока.").bold()
        } else {
            Text("Осталось календарных дней — \(left).")
            if let work = try? calendar.workingDays(from: today, through: result.due) {
                Text("Из них рабочих — \(work).")
            }
        }
        if let passed = try? calendar.workingDays(from: result.event, through: min(today, result.due)) {
            Text("Прошло рабочих дней срока — \(passed).").foregroundStyle(.secondary)
        }
        if !result.versions.isEmpty {
            Text("BusinessCalendar · " + result.versions.joined(separator: ", "))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
#endif
