import Foundation

/// Читатели всегда получают единый снимок. Сетевой обмен идёт без блокировки.
final class CalendarStore: @unchecked Sendable {
    private struct Catalogue: Decodable {
        struct Entry: Decodable {
            let code: String
            let years: [CalendarVersion]
        }
        let calendars: [Entry]
    }

    private let lock = NSLock()
    private var value: BusinessCalendar
    private var refresh: Task<BusinessCalendar, Never>?
    private var nextCheck = Date.distantPast
    private let cache: URL?
    private let session: URLSession
    private let endpoint = URL(string: "https://calendar.legalic.ru/api/v1/calendars")!

    static var resources: URL {
        Bundle.module.resourceURL!.appendingPathComponent("RU-FEDERAL", isDirectory: true)
    }

    init(resources: URL = CalendarStore.resources,
         cache: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("DateCalc/RU-FEDERAL", isDirectory: true),
         session: URLSession = .shared) {
        self.cache = cache
        self.session = session
        var years: [Int: CalendarYear] = [:]
        for folder in [resources, cache].compactMap({ $0 }) {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension == "json" {
                guard let year = Int(file.deletingPathExtension().lastPathComponent),
                      let data = try? Data(contentsOf: file),
                      let entry = try? CalendarYear.decode(data, year: year),
                      entry.version.isNewer(than: years[year]) else { continue }
                years[year] = entry
            }
        }
        value = BusinessCalendar(years: years)
    }

    var snapshot: BusinessCalendar { lock.withLock { value } }

    func updated() async -> BusinessCalendar {
        let task = lock.withLock { () -> Task<BusinessCalendar, Never>? in
            if let refresh { return refresh }
            guard Date() >= nextCheck else { return nil }
            let task = Task { await self.downloadUpdates() }
            refresh = task
            return task
        }
        if let task { return await task.value }
        return snapshot
    }

    private func downloadUpdates() async -> BusinessCalendar {
        var years = snapshot.years
        var shouldRetry = false
        do {
            let data = try await fetch(endpoint)
            let catalogue = try JSONDecoder().decode(Catalogue.self, from: data)
            guard let federal = catalogue.calendars.first(where: { $0.code == "RU-FEDERAL" }) else {
                throw URLError(.cannotParseResponse)
            }
            for version in federal.years where version.isNewer(than: years[version.year]) {
                let year = version.year
                do {
                    let bytes = try await fetch(endpoint.appendingPathComponent("RU-FEDERAL/years/\(year)"))
                    let candidate = try CalendarYear.decode(bytes, year: year)
                    guard candidate.version == version else { throw BusinessCalendar.Failure.invalidCalendar(year) }
                    years[year] = candidate
                    if let cache {
                        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
                        try bytes.write(to: cache.appendingPathComponent("\(year).json"), options: .atomic)
                    }
                } catch {
                    shouldRetry = true
                }
            }
        } catch {
            shouldRetry = true
        }

        return lock.withLock {
            value = BusinessCalendar(years: years)
            nextCheck = Date().addingTimeInterval(shouldRetry ? 300 : 86_400)
            refresh = nil
            return value
        }
    }

    private func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpShouldHandleCookies = false
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", http.url?.host == endpoint.host else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
