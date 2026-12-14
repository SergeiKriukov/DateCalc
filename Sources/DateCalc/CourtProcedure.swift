import Foundation

/// Поддерживаемые комбинации фактов для /api/workflow-selection/evaluate.
/// Упрощённое производство имеет одну схему ГПК с разными судами входа.
public enum CourtProcedure: String, CaseIterable, Sendable {
    case district = "gpk_district"
    case magistrate = "gpk_magistrate"
    case simplifiedDistrict = "gpk_simplified_district"
    case simplifiedMagistrate = "gpk_simplified_magistrate"
    case order = "gpk_order"
    case arbitration = "apk_ordinary"
    case simplifiedArbitration = "apk_simplified"
    case arbitrationOrder = "apk_order"

    public var title: String {
        switch self {
        case .district: return "ГПК · Районный суд · Обычный иск"
        case .magistrate: return "ГПК · Мировой судья · Обычный иск"
        case .simplifiedDistrict: return "ГПК · Районный суд · Упрощённое"
        case .simplifiedMagistrate: return "ГПК · Мировой судья · Упрощённое"
        case .order: return "ГПК · Судебный приказ"
        case .arbitration: return "АПК · Обычный иск"
        case .simplifiedArbitration: return "АПК · Упрощённое"
        case .arbitrationOrder: return "АПК · Судебный приказ"
        }
    }

    var workflow: String {
        switch self {
        case .district: return "gpk_claim_district_general"
        case .magistrate: return "gpk_claim_magistrate_general"
        case .simplifiedDistrict, .simplifiedMagistrate: return "gpk_claim_simplified"
        case .order: return "gpk_court_order"
        case .arbitration: return "apk_claim_arbitration_general"
        case .simplifiedArbitration: return "apk_claim_simplified"
        case .arbitrationOrder: return "apk_court_order"
        }
    }

    var apk: Bool { [.arbitration, .simplifiedArbitration, .arbitrationOrder].contains(self) }
    var orderCase: Bool { self == .order || self == .arbitrationOrder }

    var facts: [String: String] {
        let magistrate = [Self.magistrate, .simplifiedMagistrate, .order].contains(self)
        var context = ["law": apk ? "apk" : "gpk", "kind": orderCase ? "court_order" : "claim",
                       "entry_court_level": apk ? "arbitration" : (magistrate ? "magistrate" : "district"),
                       "confidence": "confirmed"]
        if !orderCase {
            context["mode"] = [.simplifiedDistrict, .simplifiedMagistrate, .simplifiedArbitration].contains(self)
                ? "simplified" : "ordinary"
        }
        return context
    }

    /// Разрешены только изученные основания. Периоды определяет опубликованный граф.
    public var filings: [CourtFiling] {
        switch self {
        case .district:
            return [.appeal, .cassation, .supreme, .securityNotified, .securityLearned, .transfer]
        case .magistrate:
            // До уточнения маршрута для мирового судьи не направляем кассацию в КСОЮ.
            return [.appeal, .withoutReasons, .securityNotified, .securityLearned, .transfer,
                    .reasonsPresent, .reasonsAbsent]
        case .simplifiedDistrict: return [.appeal, .summary, .cassation]
        case .simplifiedMagistrate: return [.appeal, .summary]
        case .order, .arbitrationOrder: return [.objections, .orderCassation]
        case .arbitration: return [.appeal, .cassation]
        case .simplifiedArbitration: return [.appeal, .summary, .cassation]
        }
    }
}

/// Каждое действие однозначно задаёт смысл даты. Нельзя считать от неподтверждённой публикации.
public enum CourtFiling: String, CaseIterable, Sendable {
    case appeal = "appeal_full"
    case summary = "appeal_simplified_without_reasons"
    case withoutReasons = "appeal_magistrate_without_reasons"
    case cassation = "cassation_full"
    case supreme = "supreme_after_merits"
    case securityNotified = "security_with_notice"
    case securityLearned = "security_without_notice"
    case transfer = "jurisdiction_transfer"
    case objections = "order_objections"
    case orderCassation = "order_cassation"
    case reasonsPresent = "reasons_present"
    case reasonsAbsent = "reasons_absent"

    public var title: String {
        switch self {
        case .appeal: return "Апелляция · Полное решение"
        case .summary: return "Апелляция · Упрощённое без мотивированного решения"
        case .withoutReasons: return "Апелляция · Мировой судья не составлял мотивированное решение"
        case .cassation: return "Кассация после апелляции"
        case .supreme: return "Кассация в ВС РФ после рассмотрения по существу"
        case .securityNotified: return "Обеспечение иска · Жалобщик извещён"
        case .securityLearned: return "Обеспечение иска · Жалобщик не извещён"
        case .transfer: return "Частная жалоба на передачу по подсудности"
        case .objections: return "Возражения на судебный приказ"
        case .orderCassation: return "Кассация на судебный приказ"
        case .reasonsPresent: return "Запрос мотивированного решения · Присутствовали"
        case .reasonsAbsent: return "Запрос мотивированного решения · Отсутствовали"
        }
    }

    public var basis: String {
        switch self {
        case .appeal: return "Решение принято в окончательной форме"
        case .summary: return "Решение принято, мотивированное не составлялось"
        case .withoutReasons, .reasonsPresent, .reasonsAbsent: return "Резолютивная часть объявлена мировым судьёй"
        case .cassation: return "Изготовлен полный мотивированный акт апелляции"
        case .supreme: return "Определение кассации по существу принято в окончательной форме"
        case .securityNotified: return "Определение об обеспечении вынесено с извещением жалобщика"
        case .securityLearned: return "Жалобщик узнал об определении, принятом без его извещения"
        case .transfer: return "Вынесено определение о передаче дела"
        case .objections: return "Должник получил копию приказа"
        case .orderCassation: return "Приказ вступил в законную силу"
        }
    }

    func codes(_ procedure: CourtProcedure) -> (source: String, target: String) {
        let appeal = procedure.apk ? "apk_appeal_filed" : "court_appeal_filed"
        switch self {
        case .appeal: return (procedure.apk ? "apk_decision_full" : "court_decision_reasoned", appeal)
        case .summary: return ("court_simplified_decision_resolutive", appeal)
        case .withoutReasons: return ("court_decision", appeal)
        case .cassation:
            return procedure.apk ? ("apk_appeal_resolution_full", "apk_cassation_filed")
                : ("court_appeal_ruling_reasoned", "court_cassation_filed")
        case .supreme: return ("court_cassation_ruling_reasoned", "court_second_cassation_filed")
        case .securityNotified: return ("gpk_security_act_with_notice", "gpk_security_appeal_filed")
        case .securityLearned: return ("gpk_security_act_learned", "gpk_security_appeal_filed")
        case .transfer: return ("gpk_case_jurisdiction_transfer_ordered", "gpk_jurisdiction_transfer_appeal_filed")
        case .objections: return ("court_order_copy_received", "court_order_objections_filed")
        case .orderCassation: return ("court_order_effective", procedure.apk ? "apk_cassation_filed" : "court_regional_cassation_filed")
        case .reasonsPresent: return ("court_decision", "gpk_reasoned_decision_request_present")
        case .reasonsAbsent: return ("court_decision", "gpk_reasoned_decision_request_absent")
        }
    }
}
