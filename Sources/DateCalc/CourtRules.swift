import Foundation

public enum CourtRuleError: LocalizedError, Sendable {
    case unavailable, incompatible, ambiguous, missingFacts, wrongOutcome, notApplicable, unsupported
    public var errorDescription: String? {
        switch self {
        case .unavailable: return "Схемы Legalic недоступны. Проверьте подключение и повторите расчёт."
        case .incompatible: return "Не удалось проверить формат правила Legalic. Точная дата не определена."
        case .ambiguous: return "Найдено несколько подходящих правил. Уточните производство и обстоятельства."
        case .missingFacts: return "Нужны подтверждённые сведения о производстве, судебном акте и исходной дате."
        case .wrongOutcome: return "Уточните исход рассмотрения. Для этого исхода применение правила не подтверждено."
        case .notApplicable: return "Применимость опубликованного правила к этой дате не подтверждена. Проверьте редакцию нормы."
        case .unsupported: return "Подтверждённого правила для этого действия нет. Проверьте вид акта и норму закона."
        }
    }
}

public struct CourtRule: Sendable {
    public let procedure: CourtProcedure
    public let filing: CourtFiling
    public let workflow, fromNode, toNode: String
    public let value: Int
    public let unit: Deadline.Unit
    public let rollover: Deadline.Rollover
    public let explanation: URL?
    public let checked: Date
    public let outcomes: [String]
    public let allowsUnknownOutcome: Bool
    let effectiveFrom: String?

    /// Результат применим к подтверждённому факту. Исторических редакций в графе v3 нет.
    public func calculate(event: Date, outcome: String? = nil, calendar: BusinessCalendar) throws -> Deadline {
        if let effectiveFrom {
            let civil = Calendar(identifier: .gregorian)
            let parts = effectiveFrom.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3,
                  let start = civil.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
                  String(format: "%04d-%02d-%02d", civil.component(.year, from: start),
                         civil.component(.month, from: start), civil.component(.day, from: start)) == effectiveFrom
            else { throw CourtRuleError.incompatible }
            guard event >= start else { throw CourtRuleError.notApplicable }
        }
        if !outcomes.isEmpty {
            guard outcome.map(outcomes.contains) ?? allowsUnknownOutcome else { throw CourtRuleError.wrongOutcome }
        }
        return try Deadline(event: event, value: value, unit: unit, rollover: rollover, calendar: calendar)
    }
}

/// Публичный API Legalic. Передаются только коды процесса, без даты, документов и номера дела.
public actor CourtRules {
    public static let shared = CourtRules()
    private static let root = URL(string: "https://events.legalic.ru/api/")!
    private let session: URLSession
    private let directory: URL?
    private var recent = [CourtProcedure: Snapshot]()

    private struct Snapshot: Codable {
        let checked: Date
        let graph: Data
        let selection: Data
    }

    init(session: URLSession = .shared,
         directory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("DateCalc/Legalic-v3", isDirectory: true)) {
        self.session = session
        self.directory = directory
    }

    private func request(_ path: String, facts: [String: String]? = nil) async throws -> Data {
        var request = URLRequest(url: Self.root.appendingPathComponent(path),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let facts {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["context": ["procedure": facts]])
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url == request.url, data.count <= 8_000_000 else { throw CourtRuleError.unavailable }
        return data
    }

    /// Повторное использование проверенного графа не дольше 10 минут. Ошибки выбора не подменяем кэшем.
    public func rule(for procedure: CourtProcedure, filing: CourtFiling) async throws -> CourtRule {
        guard procedure.filings.contains(filing) else { throw CourtRuleError.unsupported }
        let file = directory?.appendingPathComponent(procedure.rawValue + ".plist")
        if recent[procedure] == nil, let file, let data = try? Data(contentsOf: file),
           let stored = try? PropertyListDecoder().decode(Snapshot.self, from: data) {
            recent[procedure] = stored
        }
        if let stored = recent[procedure], (0..<600).contains(-stored.checked.timeIntervalSinceNow),
           let validated = try? Self.resolve(stored, procedure, filing) { return validated }
        do {
            let selection = try await request("workflow-selection/evaluate", facts: procedure.facts)
            try Self.validate(selection, procedure)
            let graph = try await request("workflows/\(procedure.workflow)/graph")
            let snapshot = Snapshot(checked: Date(), graph: graph, selection: selection)
            let rule = try Self.resolve(snapshot, procedure, filing)
            recent[procedure] = snapshot
            if let directory, let file {
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try? PropertyListEncoder().encode(snapshot).write(to: file, options: .atomic)
            }
            return rule
        } catch let failure as CourtRuleError {
            throw failure
        } catch is DecodingError {
            throw CourtRuleError.incompatible
        } catch {
            try Task.checkCancellation()
            throw CourtRuleError.unavailable
        }
    }

    private struct Selection: Decodable {
        struct Item: Decodable { let code: String }
        let status: String
        let workflow: Item?
        let missing_facts: [String]?
    }

    private static func validate(_ data: Data, _ procedure: CourtProcedure) throws {
        let result = try JSONDecoder().decode(Selection.self, from: data)
        switch result.status {
        case "needs_information": throw CourtRuleError.missingFacts
        case "ambiguous": throw CourtRuleError.ambiguous
        case "not_found": throw CourtRuleError.unsupported
        case "selected":
            guard result.workflow?.code == procedure.workflow, result.missing_facts == [] else {
                throw CourtRuleError.incompatible
            }
        default: throw CourtRuleError.incompatible
        }
    }

    private static func resolve(_ snapshot: Snapshot, _ procedure: CourtProcedure,
                                _ filing: CourtFiling) throws -> CourtRule {
        try validate(snapshot.selection, procedure)
        let graph = try JSONDecoder().decode(ProcedureGraph.self, from: snapshot.graph)
        return try graph.rule(procedure, filing, checked: snapshot.checked)
    }
}

struct ProcedureGraph: Decodable {
    struct Node: Decodable {
        struct Wait: Decodable {
            struct Policy: Decodable {
                struct Cap: Decodable {}
                let rollover: Deadline.Rollover?
                let cap: Cap?
            }
            let deadline_policy: Policy?
        }
        let node, code: String
        let stage: String?
        let wait: Wait?
    }
    struct Edge: Decodable {
        struct Window: Decodable { let value: Int; let unit: Deadline.Unit }
        struct Review: Decodable {
            let side: String
            let source_instance, target_instance: Int
            let date_basis, effective_from, source_stage_type, source_court, target_court: String?
            let allow_unknown_outcome: Bool?
        }
        let from_node, to_node, from, to, kind, trigger: String
        let window: Window
        let outcomes: [String]?
        let review: Review?
        let explain_url: String?
    }
    let workflow: String
    let graph_version: Int
    let nodes: [Node]
    let edges: [Edge]

    func rule(_ procedure: CourtProcedure, _ filing: CourtFiling, checked: Date) throws -> CourtRule {
        guard graph_version == 3, workflow == procedure.workflow else { throw CourtRuleError.incompatible }
        guard procedure.filings.contains(filing) else { throw CourtRuleError.unsupported }
        let codes = filing.codes(procedure)
        let matches = edges.filter { $0.from == codes.source && $0.to == codes.target &&
            $0.kind == "hard" && $0.trigger == "event" }
        guard let edge = matches.first else { throw CourtRuleError.unsupported }
        guard matches.count == 1 else { throw CourtRuleError.ambiguous }
        guard (1...366).contains(edge.window.value), !edge.from_node.isEmpty, !edge.to_node.isEmpty,
              let source = nodes.first(where: { $0.node == edge.from_node }), source.code == codes.source,
              nodes.first(where: { $0.node == edge.to_node })?.code == codes.target,
              Set(nodes.map(\.node)).count == nodes.count else { throw CourtRuleError.incompatible }

        let policy = source.wait?.deadline_policy
        // Без подтверждённой внешней даты абсолютное ограничение неприменимо.
        guard policy?.cap == nil else { throw CourtRuleError.missingFacts }
        if let review = edge.review {
            let level = filing == .supreme ? 2 : (filing == .cassation ? 1 : 0)
            let destination = (level > 0 || filing == .orderCassation) ? 2 : 1
            guard review.side == "ours", review.source_instance == level, review.target_instance == destination,
                  review.source_stage_type == nil || review.source_stage_type == source.stage,
                  review.source_court == nil || review.source_court == ["first", "appeal", "cassation"][level],
                  review.target_court == nil || review.target_court == (filing == .supreme ? "supreme" :
                    (destination == 2 ? "cassation" : "appeal")) else { throw CourtRuleError.unsupported }
            guard (review.date_basis ?? "source") == "source" else { throw CourtRuleError.missingFacts }
        }
        let explanation = edge.explain_url.flatMap(URL.init(string:)).flatMap { url -> URL? in
            guard url.scheme == "https", url.host == "events.legalic.ru", url.user == nil,
                  url.port == nil, url.path.hasPrefix("/sroki/\(workflow)/") else { return nil }
            return url
        }
        return CourtRule(procedure: procedure, filing: filing, workflow: workflow,
                         fromNode: edge.from_node, toNode: edge.to_node, value: edge.window.value,
                         unit: edge.window.unit, rollover: policy?.rollover ?? .nextWorkingDay,
                         explanation: explanation, checked: checked, outcomes: edge.outcomes ?? [],
                         allowsUnknownOutcome: edge.review?.allow_unknown_outcome == true,
                         effectiveFrom: edge.review?.effective_from)
    }
}
