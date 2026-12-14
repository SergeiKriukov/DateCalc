import Foundation
import XCTest
@testable import DateCalc

final class DeadlineTests: XCTestCase {
    let calendar = BusinessCalendar.current
    func date(_ month: Int, _ day: Int, _ year: Int = 2026) -> Date {
        Calendar(identifier: .gregorian).date(from: .init(year: year, month: month, day: day))!
    }

    func testCalendarUnitsAndTransfer() throws {
        let start = date(9, 14)
        let two = try Deadline(event: start, value: 2, unit: .month, calendar: calendar)
        XCTAssertEqual(two.firstDay, date(9, 15))
        XCTAssertEqual(two.nominal, date(11, 14))
        XCTAssertEqual(two.due, date(11, 16))
        XCTAssertEqual(try Deadline(event: start, months: 2, rollover: .none, calendar: calendar).due, date(11, 14))
        XCTAssertEqual(try Deadline(event: start, days: 15, calendar: calendar).due, date(9, 29))
        XCTAssertEqual(try Deadline(event: start, days: 15, working: true, calendar: calendar).due, date(10, 5))
        XCTAssertEqual(try Deadline(event: start, days: 10, working: true, calendar: calendar).due, date(9, 28))
        XCTAssertEqual(try Deadline(event: date(9, 18), days: 15, working: true, calendar: calendar).due, date(10, 9))
        XCTAssertEqual(try Deadline(event: date(9, 18), months: 1, calendar: calendar).due, date(10, 19))
        XCTAssertEqual(try Deadline(event: date(9, 18), months: 3, calendar: calendar).due, date(12, 18))
    }

    func testBoundaryConditions() throws {
        XCTAssertEqual(try Deadline(event: date(1, 31, 2024), months: 1, calendar: calendar).due, date(2, 29, 2024))
        let january = try Deadline(event: date(12, 30), days: 1, working: true, calendar: calendar)
        XCTAssertEqual(january.firstDay, date(1, 11, 2027))
        XCTAssertEqual(january.due, january.firstDay)
        XCTAssertEqual(january.versions.count, 2)
        XCTAssertEqual(try Deadline(event: date(2, 19, 2027), days: 1, working: true, calendar: calendar).due, date(2, 20, 2027))
        XCTAssertEqual(try Deadline(event: date(9, 14), months: 2, limit: date(11, 10), calendar: calendar).due, date(11, 10))
        XCTAssertThrowsError(try Deadline(event: date(9, 14), calendar: calendar))
        XCTAssertThrowsError(try Deadline(event: date(9, 14), days: -2, calendar: calendar))
        XCTAssertThrowsError(try Deadline(event: date(9, 14), days: Int.max, calendar: calendar))
        XCTAssertThrowsError(try Deadline(event: date(1, 1, 2099), days: 1, working: true, calendar: calendar))
    }

    func testApprovedBasisAndUniqueActions() {
        for p in CourtProcedure.allCases {
            XCTAssertFalse(p.filings.isEmpty)
            XCTAssertEqual(Set(p.filings).count, p.filings.count)
            for f in p.filings {
                let codes = f.codes(p)
                XCTAssertFalse(["court_appeal_ruling", "apk_appeal_resolution_announced"].contains(codes.source))
                if codes.target == "court_reasoned_decision_requested" { XCTFail("Unconfirmed publication date") }
            }
        }
        XCTAssertFalse(CourtProcedure.magistrate.filings.contains(.cassation))
        XCTAssertEqual(CourtFiling.securityLearned.codes(.district).source, "gpk_security_act_learned")
        XCTAssertEqual(CourtFiling.securityNotified.codes(.district).source, "gpk_security_act_with_notice")
        XCTAssertEqual(CourtFiling.objections.codes(.order).source, "court_order_copy_received")
        XCTAssertNotEqual(CourtProcedure.simplifiedDistrict.facts, CourtProcedure.simplifiedMagistrate.facts)
    }

    private func resolve(_ changes: (inout [String: Any]) -> Void = { _ in }) throws -> CourtRule {
        var payload = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(RuleProtocol.graph.utf8)) as? [String: Any])
        changes(&payload)
        let graph = try JSONDecoder().decode(ProcedureGraph.self, from: JSONSerialization.data(withJSONObject: payload))
        return try graph.rule(.arbitration, .cassation, checked: Date())
    }

    func testGraphControlsPeriodAndOutcomes() throws {
        let rule = try resolve()
        XCTAssertEqual(try rule.calculate(event: date(9, 14), outcome: "decision_upheld", calendar: calendar).due, date(11, 16))
        XCTAssertThrowsError(try rule.calculate(event: date(9, 14), outcome: "reversed_remanded", calendar: calendar))
        XCTAssertThrowsError(try rule.calculate(event: date(9, 14), calendar: calendar))
        XCTAssertThrowsError(try rule.calculate(event: date(2, 5), outcome: "decision_upheld", calendar: calendar))
        let changed = try resolve { json in
            var edge = (json["edges"] as! [[String: Any]])[0]
            edge["window"] = ["unit": "day", "value": 5]
            json["edges"] = [edge]
            var nodes = json["nodes"] as! [[String: Any]]
            nodes[0]["wait"] = ["deadline_policy": ["rollover": "none"]]
            json["nodes"] = nodes
        }
        XCTAssertEqual(try changed.calculate(event: date(9, 14), outcome: "decision_upheld", calendar: calendar).due, date(9, 19))
    }

    func testNeverGuessRuleOrUnit() {
        XCTAssertThrowsError(try resolve { $0["workflow"] = "unexpected" })
        XCTAssertThrowsError(try resolve { $0["graph_version"] = 4 })
        XCTAssertThrowsError(try resolve { $0["nodes"] = [] })
        XCTAssertThrowsError(try resolve { let edges = $0["edges"] as! [Any]; $0["edges"] = edges + edges })
        for (k,v) in [("kind","target" as Any), ("trigger","timeout"), ("from_node","lost"),
                      ("from","apk_appeal_resolution_announced"), ("window",["unit":"hours", "value":3]),
                      ("window",["unit":"month", "value":0]),
                      ("review",["side":"ours","source_instance":1,"target_instance":2,"date_basis":"unconfirmed"])] {
            XCTAssertThrowsError(try resolve { json in
                var edge = (json["edges"] as! [[String: Any]])[0]
                edge[k] = v
                json["edges"] = [edge]
            }, k)
        }
    }

    func testSelectionUsesOnlyStructuralFactsAndRechecksCachedGraph() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RuleProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let client = CourtRules(session: session, directory: folder)
        let rule = try await client.rule(for: .arbitration, filing: .cassation)
        let restored = try await CourtRules(session: session, directory: folder).rule(for: .arbitration, filing: .cassation)
        XCTAssertEqual(rule.checked, restored.checked)
        XCTAssertEqual(rule.fromNode, "f")
        do {
            _ = try await client.rule(for: .district, filing: .appeal)
            XCTFail("Unconfirmed selection")
        } catch CourtRuleError.missingFacts {}
    }
}

private final class RuleProtocol: URLProtocol {
    static let graph = """
    {"graph_version":3,"workflow":"apk_claim_arbitration_general",
     "nodes":[{"node":"f","code":"apk_appeal_resolution_full"},{"node":"t","code":"apk_cassation_filed"}],
     "edges":[{"from_node":"f","to_node":"t","from":"apk_appeal_resolution_full","to":"apk_cassation_filed",
      "kind":"hard","trigger":"event","outcomes":["decision_upheld"],"window":{"value":2,"unit":"month"},
      "review":{"side":"ours","source_instance":1,"target_instance":2,"effective_from":"2026-03-01"}}]}
    """
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let url = request.url!
        XCTAssertEqual(url.host, "events.legalic.ru")
        let data: String
        if request.httpMethod == "POST" {
            XCTAssertEqual(url.path, "/api/workflow-selection/evaluate")
            var body = request.httpBody ?? Data()
            if let stream = request.httpBodyStream {
                stream.open()
                defer { stream.close() }
                var bytes = [UInt8](repeating: 0, count: 1024)
                let size = stream.read(&bytes, maxLength: 1024)
                if size > 0 { body = Data(bytes.prefix(size)) }
            }
            let json = try? JSONSerialization.jsonObject(with: body) as? [String:[String:[String:String]]]
            let procedure: CourtProcedure = json?["context"]?["procedure"]?["law"] == "apk" ? .arbitration : .district
            XCTAssertEqual(json, ["context":["procedure":procedure.facts]])
            data = procedure == .arbitration
                ? #"{"status":"selected","workflow":{"code":"apk_claim_arbitration_general"},"missing_facts":[]}"#
                : #"{"status":"needs_information","missing_facts":["procedure.mode"]}"#
        } else {
            XCTAssertEqual(url.path, "/api/workflows/apk_claim_arbitration_general/graph")
            data = Self.graph
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(data.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
