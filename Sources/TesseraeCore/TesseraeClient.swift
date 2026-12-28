import Foundation

// MARK: - Redirect Blocker (detect Flask /login bounces cleanly)

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

public struct DeployResult: Sendable {
    public let id: String
    public let warnings: [String]
    public let viaMCP: Bool

    public init(id: String, warnings: [String] = [], viaMCP: Bool = false) {
        self.id = id
        self.warnings = warnings
        self.viaMCP = viaMCP
    }
}

public struct EditorFetchBundle: Sendable {
    public let lineups: [String: EditableLineup]
    public let dashboards: [DashboardSummary]
    public let entityNames: [String: String]
}

public enum SendHoldOption: Int, CaseIterable, Identifiable, Sendable {
    case none = 0
    case min15 = 15
    case min30 = 30
    case hour1 = 60
    case hour2 = 120
    case hour4 = 240
    case hour8 = 480
    case day1 = 1440
    case day7 = 10080

    public var id: Int { rawValue }
    public var minutes: Int? { rawValue == 0 ? nil : rawValue }

    public var displayName: String {
        switch self {
        case .none: "Until lineup's next step"
        case .min15: "Hold 15 min"
        case .min30: "Hold 30 min"
        case .hour1: "Hold 1 hour"
        case .hour2: "Hold 2 hours"
        case .hour4: "Hold 4 hours"
        case .hour8: "Hold 8 hours"
        case .day1: "Hold 1 day"
        case .day7: "Hold 7 days"
        }
    }
}

public enum BindConsentMode: String, Sendable {
    case none
    case bindAlso = "bind_also"
    case bindPages = "bind_pages"
}

// MARK: - Tesserae REST & Session API Client

public actor TesseraeClient {
    private var baseURL: URL
    private var username: String
    private var password: String
    private var mcpToken: String
    private let session: URLSession
    private let cookieStorage: HTTPCookieStorage
    private let redirectDelegate = NoRedirectDelegate()

    public init(
        serverURL: String = ConnectionSettings.defaultURL,
        username: String = "tesserae",
        password: String = "",
        mcpToken: String = ""
    ) {
        let norm = ConnectionSettings.normalize(serverURL)
        self.baseURL = (norm.isEmpty ? nil : URL(string: norm)) ?? URL(string: ConnectionSettings.placeholderURL)!
        self.username = username
        self.password = password
        self.mcpToken = mcpToken

        // Use an ephemeral session so auth session cookies stay in RAM only (no persistent httpstorages.sqlite).
        let config = URLSessionConfiguration.ephemeral
        let storage = config.httpCookieStorage ?? HTTPCookieStorage()
        self.cookieStorage = storage
        config.httpCookieStorage = storage
        config.httpCookieAcceptPolicy = .onlyFromMainDocumentDomain
        config.httpShouldSetCookies = true
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config, delegate: redirectDelegate, delegateQueue: nil)
    }

    public func configure(serverURL: String, username: String, password: String, mcpToken: String) throws {
        let norm = ConnectionSettings.normalize(serverURL)
        guard let url = URL(string: norm), url.scheme == "http" || url.scheme == "https", url.host != nil else {
            throw TesseraeError.invalidURL(serverURL)
        }
        let hostChanged = url != self.baseURL
        self.baseURL = url
        self.username = username
        self.password = password
        self.mcpToken = mcpToken
        if hostChanged {
            clearCookies()
        }
    }

    public func clearCookies() {
        if let cookies = cookieStorage.cookies {
            for c in cookies { cookieStorage.deleteCookie(c) }
        }
    }

    public var currentBaseURL: URL { baseURL }
    public var hasMCPToken: Bool { !mcpToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: - Health & Auth

    public func checkHealth() async throws -> Bool {
        let url = endpoint("/healthz")
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse else { return false }
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return http.statusCode == 200 && text.lowercased().contains("ok")
    }

    /// Reads Tesserae's asset version stamp from `/login` (e.g. `?v=0.581.0-20306502f5`).
    public func fetchServerVersion() async -> String? {
        var req = URLRequest(url: endpoint("/login"))
        req.timeoutInterval = 6
        guard let (data, resp) = try? await perform(req),
              let http = resp as? HTTPURLResponse,
              (200...399).contains(http.statusCode),
              let html = String(data: data, encoding: .utf8) else {
            return nil
        }
        return Self.extractServerVersion(from: html)
    }

    public static func extractServerVersion(from html: String) -> String? {
        let pattern = #"\?v=([0-9]+\.[0-9]+\.[0-9]+)"#
        guard let range = html.range(of: pattern, options: .regularExpression) else { return nil }
        let match = String(html[range])
        return match.hasPrefix("?v=") ? String(match.dropFirst(3)) : match
    }

    public func signIn() async throws {
        guard !password.isEmpty else {
            throw TesseraeError.authRequired
        }
        let url = endpoint("/login")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(baseURL.absoluteString, forHTTPHeaderField: "Origin")
        let body = formEncode([
            ("username", username.isEmpty ? "tesserae" : username),
            ("password", password),
            ("next", "/decks")
        ])
        req.httpBody = Data(body.utf8)

        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse else {
            throw TesseraeError.loginFailed("No HTTP response")
        }
        // Successful Flask login redirects (302/303) to /decks (NOT /login)
        if (300...399).contains(http.statusCode) {
            let loc = http.value(forHTTPHeaderField: "Location") ?? ""
            if loc.contains("/login") {
                throw TesseraeError.loginFailed("Incorrect password.")
            }
            return
        }
        if http.statusCode == 200 {
            let html = String(data: data, encoding: .utf8) ?? ""
            if html.contains("name=\"password\"") {
                throw TesseraeError.loginFailed("Incorrect password.")
            }
            return
        }
        throw TesseraeError.loginFailed("HTTP \(http.statusCode)")
    }

    // MARK: - Reads

    public func fetchLineupsView(dayOffset: Int? = nil, weekday: Int? = nil) async throws -> LineupsViewPayload {
        var comps = URLComponents(url: endpoint("/decks/view.json"), resolvingAgainstBaseURL: false)!
        if let dayOffset, dayOffset != 0 {
            comps.queryItems = [URLQueryItem(name: "offset", value: "\(dayOffset)")]
        } else if let weekday {
            comps.queryItems = [URLQueryItem(name: "day", value: "\(weekday)")]
        } else {
            comps.queryItems = [URLQueryItem(name: "day", value: "today")]
        }
        let data = try await authedGET(comps.url!)
        do {
            return try JSONDecoder().decode(LineupsViewPayload.self, from: data)
        } catch let err as DecodingError {
            throw TesseraeError.decodingError("view.json: \(Self.describeDecodingError(err))")
        } catch {
            throw TesseraeError.decodingError("view.json: \(error.localizedDescription)")
        }
    }

    private static func describeDecodingError(_ error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, let ctx):
            return "missing key '\(key.stringValue)' at \(ctx.codingPath.map(\.stringValue).joined(separator: "."))"
        case .typeMismatch(let type, let ctx):
            return "type mismatch (\(type)) at \(ctx.codingPath.map(\.stringValue).joined(separator: "."))"
        case .valueNotFound(let type, let ctx):
            return "null value (\(type)) at \(ctx.codingPath.map(\.stringValue).joined(separator: "."))"
        case .dataCorrupted(let ctx):
            return "corrupted data at \(ctx.codingPath.map(\.stringValue).joined(separator: ".")) (\(ctx.debugDescription))"
        @unknown default:
            return error.localizedDescription
        }
    }

    /// Parses the canonical `dxe-data` JSON island from `/decks/<deck_id>/edit` (exact full state + revision + conditions).
    public func fetchAllEditorData(deckIds: [String]) async throws -> EditorFetchBundle {
        enum FetchOutcome: Sendable {
            case html(String)
            case cancelled
            case authRequired
            case failed
        }

        try Task.checkCancellation()

        var lineups: [String: EditableLineup] = [:]
        var dashboardsById: [String: DashboardSummary] = [:]
        var entityNames: [String: String] = [:]

        // Fetch /decks/new once if there are no decks so we still get the full dashboard catalog!
        let targets = deckIds.isEmpty ? ["__new__"] : deckIds
        let outcomes = await withTaskGroup(of: (String, FetchOutcome).self) { group in
            for target in targets {
                group.addTask { [self] in
                    if Task.isCancelled { return (target, .cancelled) }
                    let path: String
                    if target == "__new__" {
                        path = "/decks/new"
                    } else {
                        guard let seg = Self.encodePathSegment(target) else { return (target, .failed) }
                        path = "/decks/\(seg)/edit"
                    }
                    do {
                        let htmlData = try await self.authedGET(self.endpoint(path))
                        guard let html = String(data: htmlData, encoding: .utf8) else {
                            return (target, .failed)
                        }
                        return (target, .html(html))
                    } catch is CancellationError {
                        return (target, .cancelled)
                    } catch let urlErr as URLError where urlErr.code == .cancelled {
                        return (target, .cancelled)
                    } catch TesseraeError.authRequired {
                        return (target, .authRequired)
                    } catch {
                        return (target, .failed)
                    }
                }
            }
            var collected: [(String, FetchOutcome)] = []
            for await item in group {
                collected.append(item)
            }
            return collected
        }

        try Task.checkCancellation()
        if outcomes.contains(where: { if case .authRequired = $0.1 { true } else { false } }) {
            throw TesseraeError.authRequired
        }
        if outcomes.contains(where: { if case .cancelled = $0.1 { true } else { false } }) {
            throw CancellationError()
        }

        let fetchedHTML: [(String, String)] = outcomes.compactMap { target, outcome in
            if case .html(let html) = outcome { return (target, html) }
            return nil
        }
        guard !fetchedHTML.isEmpty else {
            throw TesseraeError.network("Could not load lineup editor data from Tesserae.")
        }

        for (target, html) in fetchedHTML {
            guard let state = Self.extractEditorStateJSON(from: html) else { continue }
            if let names = state["entityNames"] as? [String: String] {
                for (k, v) in names { entityNames[k] = v }
            }
            if let pages = state["pages"] as? [String: [String: Any]] {
                for (pid, p) in pages {
                    let devices = (p["devices"] as? [String]) ?? []
                    let incomingThumb = (p["thumb"] as? String) ?? ""
                    let existing = dashboardsById[pid]
                    let mergedThumb = !incomingThumb.isEmpty ? incomingThumb : (existing?.thumbUrl ?? "")
                    let incomingDevices = !devices.isEmpty ? devices : (existing?.deviceIds ?? [])
                    dashboardsById[pid] = DashboardSummary(
                        id: pid,
                        name: (p["name"] as? String) ?? existing?.name ?? pid,
                        width: (p["w"] as? Int) ?? existing?.width ?? 800,
                        height: (p["h"] as? Int) ?? existing?.height ?? 480,
                        thumbUrl: mergedThumb,
                        deviceIds: incomingDevices,
                        subtitle: (p["subtitle"] as? String) ?? existing?.subtitle ?? "",
                        refreshMinutes: (p["refresh"] as? Int) ?? existing?.refreshMinutes ?? 0,
                        missing: (p["missing"] as? Bool) ?? existing?.missing ?? false
                    )
                }
            }
            if target != "__new__", let editable = Self.parseEditableLineup(from: state) {
                lineups[editable.id] = editable
            }
        }

        try Task.checkCancellation()
        if !deckIds.isEmpty && lineups.isEmpty {
            throw TesseraeError.network("Server returned no editable lineups.")
        }

        // Enrich fallbackPageId from MCP API if token is configured
        if hasMCPToken, let mcpDecks = try? await fetchMCPDecksRaw() {
            for deckDict in mcpDecks {
                guard let id = deckDict["id"] as? String else { continue }
                if var existing = lineups[id], let fb = deckDict["advance_fallback_page_id"] as? String {
                    existing.fallbackPageId = fb
                    lineups[id] = existing
                }
            }
        }

        let dashboards = dashboardsById.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        return EditorFetchBundle(lineups: lineups, dashboards: dashboards, entityNames: entityNames)
    }

    public func fetchHAEntities() async throws -> [HAEntityOption] {
        let data = try await authedGET(endpoint("/api/conditions/ha-entities"))
        struct Wrapper: Decodable { let entities: [HAEntityOption] }
        return (try? JSONDecoder().decode(Wrapper.self, from: data).entities) ?? []
    }

    public func testConditions(_ conditions: [LineupCondition]) async throws -> ConditionTestResponse {
        let payload: [String: Any] = [
            "conditions": conditions.map { $0.toTesseraeJSON() }
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        let (data, status) = try await authedSend(endpoint("/api/conditions/test"), method: "POST", body: body, contentType: "application/json")
        guard (200...299).contains(status) else {
            let msg = Self.extractErrorMessage(data) ?? "HTTP \(status)"
            throw TesseraeError.serverRefused(msg)
        }
        return try JSONDecoder().decode(ConditionTestResponse.self, from: data)
    }

    public func fetchBatterySeries(deviceId: String, hours: Int? = nil) async throws -> BatterySeriesResponse? {
        guard let seg = Self.encodePathSegment(deviceId) else {
            throw TesseraeError.invalidURL("Invalid device identifier")
        }
        if let hours {
            var cardComps = URLComponents(url: endpoint("/devices/battery/\(seg)/card.json"), resolvingAgainstBaseURL: false)!
            cardComps.queryItems = [URLQueryItem(name: "hours", value: "\(max(1, min(720, hours)))")]
            let (cardData, cardStatus) = try await authedRawGET(cardComps.url!)
            if (200...299).contains(cardStatus),
               var parsed = try? JSONDecoder().decode(BatterySeriesResponse.self, from: cardData) {
                if parsed.deviceId.isEmpty { parsed.deviceId = deviceId }
                parsed.windowDays = max(1, hours / 24)
                return parsed
            }
            if cardStatus == 404 || cardStatus == 503 { return nil }
        }
        let comps = URLComponents(url: endpoint("/devices/battery/\(seg)/series.json"), resolvingAgainstBaseURL: false)!
        let (data, status) = try await authedRawGET(comps.url!)
        if status == 404 || status == 503 { return nil }
        guard (200...299).contains(status) else { return nil }
        return try? JSONDecoder().decode(BatterySeriesResponse.self, from: data)
    }

    /// Fetches historical events from Tesserae's `/events` page (SSE `/events/stream` only emits future rows).
    public func fetchRecentEvents(limit: Int = 100) async throws -> [ServerEvent] {
        var comps = URLComponents(url: endpoint("/events"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "limit", value: "\(max(1, min(500, limit)))")]
        let data = try await authedGET(comps.url!)
        guard let html = String(data: data, encoding: .utf8) else { return [] }
        return Self.parseEventsHTML(html)
    }

    public static func parseEventsHTML(_ html: String) -> [ServerEvent] {
        let chunks = html.components(separatedBy: "data-event-id=\"")
        guard chunks.count > 1 else { return [] }
        var out: [ServerEvent] = []
        out.reserveCapacity(chunks.count - 1)

        func attr(_ name: String, in text: Substring) -> String {
            let marker = "\(name)=\""
            guard let r = text.range(of: marker) else { return "" }
            let after = text[r.upperBound...]
            guard let end = after.firstIndex(of: "\"") else { return "" }
            return String(after[..<end])
        }

        func spanText(classMarker: String, in text: Substring) -> String {
            guard let startTag = text.range(of: classMarker) else { return "" }
            let afterAttr = text[startTag.upperBound...]
            guard let gt = afterAttr.firstIndex(of: ">") else { return "" }
            let content = afterAttr[afterAttr.index(after: gt)...]
            guard let lt = content.firstIndex(of: "<") else { return "" }
            return decodeHTMLEntities(String(content[..<lt]).trimmingCharacters(in: .whitespacesAndNewlines))
        }

        for chunk in chunks.dropFirst() {
            guard let idEnd = chunk.firstIndex(of: "\""),
                  let evId = Int(chunk[..<idEnd]) else { continue }
            let bounded = chunk.prefix(32_000)
            let rowSlice: Substring = {
                for marker in ["<footer", "</ol>", "</body>"] {
                    if let r = bounded.range(of: marker, options: .caseInsensitive) {
                        return bounded[..<r.lowerBound]
                    }
                }
                return bounded
            }()
            let headSlice = rowSlice.prefix(2600)
            let ts = Double(attr("data-sort-time", in: headSlice)) ?? Date().timeIntervalSince1970
            let durRaw = Double(attr("data-sort-dur", in: headSlice)) ?? 0
            let type = spanText(classMarker: "dx-event-type", in: headSlice)
            let source = spanText(classMarker: "dx-event-source", in: headSlice)
            let target = spanText(classMarker: "dx-event-target", in: headSlice)
            let errorText = spanText(classMarker: "dx-event-err", in: headSlice)
            let digest = spanText(classMarker: "dx-event-digest", in: headSlice)
            let level = attr("data-lf-level", in: headSlice)
            // Attempt to extract explicit status pill text right after dx-event-type
            var status = level == "ok" ? "ok" : (level == "warn" ? "busy" : "error")
            if let headStart = headSlice.range(of: "dx-event-head"),
               let pillRange = headSlice[headStart.upperBound...].range(of: "dx-status-pill"),
               let gt = headSlice[pillRange.upperBound...].firstIndex(of: ">") {
                let after = headSlice[headSlice.index(after: gt)...]
                if let lt = after.firstIndex(of: "<") {
                    let s = String(after[..<lt]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !s.isEmpty { status = s }
                }
            }
            if status.isEmpty { status = "ok" }
            let extra = digest.isEmpty ? "" : "digest: \(digest)"
            let rawJSON = extractEventJSON(from: rowSlice)
            let conditionNotes = extractConditionNotes(from: rowSlice)
            out.append(ServerEvent(
                id: evId,
                type: type.isEmpty ? "event" : type,
                timestamp: ts,
                source: source,
                target: target,
                status: status,
                error: errorText.isEmpty ? nil : errorText,
                durationS: durRaw > 0 ? durRaw : nil,
                extraSummary: extra,
                rawPayloadJSON: rawJSON,
                conditionNotes: conditionNotes
            ))
        }
        return out.sorted { $0.timestamp > $1.timestamp }
    }

    private static func extractEventJSON(from rowSlice: Substring) -> String {
        guard let marker = rowSlice.range(of: "data-event-json"),
              let gt = rowSlice[marker.upperBound...].firstIndex(of: ">"),
              let close = rowSlice[rowSlice.index(after: gt)...].range(of: "</script>", options: .caseInsensitive) else {
            return ""
        }
        let raw = decodeHTMLEntities(String(rowSlice[rowSlice.index(after: gt)..<close.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines))
        guard !raw.isEmpty else { return "" }
        return prettyPrintJSON(raw)
    }

    public static func prettyPrintJSON(_ raw: String) -> String {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: pretty, encoding: .utf8) else {
            return raw
        }
        return str
    }

    private static func extractConditionNotes(from rowSlice: Substring) -> [String] {
        guard let start = rowSlice.range(of: "event-conditions") else { return [] }
        let block = rowSlice[start.lowerBound...]
        var notes: [String] = []

        if let headMarker = block.range(of: "event-conditions-head"),
           let gt = block[headMarker.upperBound...].firstIndex(of: ">"),
           let endDiv = block[block.index(after: gt)...].range(of: "</div>", options: .caseInsensitive) {
            let text = stripHTMLTags(String(block[block.index(after: gt)..<endDiv.lowerBound]))
            if !text.isEmpty { notes.append(text) }
        }

        var searchStart = block.startIndex
        while let liOpen = block[searchStart...].range(of: "<li", options: .caseInsensitive),
              let gt = block[liOpen.upperBound...].firstIndex(of: ">"),
              let liClose = block[block.index(after: gt)...].range(of: "</li>", options: .caseInsensitive) {
            let text = stripHTMLTags(String(block[block.index(after: gt)..<liClose.lowerBound]))
            if !text.isEmpty { notes.append(text) }
            searchStart = liClose.upperBound
        }

        return notes
    }

    private static func stripHTMLTags(_ html: String) -> String {
        let noTags = html.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        let decoded = decodeHTMLEntities(noTags)
        return decoded
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func decodeHTMLEntities(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
    }

    private static func extractConditionNotes(fromJSON data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let extra = root["extra"] as? [String: Any]
        guard let list = (root["conditions"] as? [[String: Any]]) ?? (extra?["conditions"] as? [[String: Any]]) else {
            return []
        }
        return list.compactMap { item in
            let passed = (item["passed"] as? Bool)
            let prefix = passed == true ? "PASS" : (passed == false ? "FAIL" : "INFO")
            let label = (item["source_id"] as? String) ?? (item["source_kind"] as? String) ?? (item["label"] as? String) ?? ""
            let op = (item["operator"] as? String) ?? ""
            let observed = (item["observed"] as? String) ?? (item["reason"] as? String) ?? ""
            let parts = [prefix, label, op, observed].filter { !$0.isEmpty }
            return parts.count > 1 ? parts.joined(separator: " · ") : nil
        }
    }

    public func fetchMCPDevices() async throws -> [DeviceHardwareInfo] {
        guard hasMCPToken else { return [] }
        var req = URLRequest(url: endpoint("/api/mcp/devices"))
        req.setValue("Bearer \(mcpToken)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return [] }
        struct Wrapper: Decodable { let devices: [DeviceHardwareInfo] }
        return (try? JSONDecoder().decode(Wrapper.self, from: data).devices) ?? []
    }

    /// Reads installed & latest available firmware status per device from Tesserae's `/settings/firmware` page (session cookie only).
    public func fetchFirmwareStatuses() async throws -> [DeviceFirmwareStatus] {
        let data = try await authedGET(endpoint("/settings/firmware"))
        guard let html = String(data: data, encoding: .utf8) else { return [] }
        return Self.parseFirmwareHTML(html)
    }

    public static func parseFirmwareHTML(_ html: String) -> [DeviceFirmwareStatus] {
        let chunks = html.components(separatedBy: "data-lf-item")
        guard chunks.count > 1 else { return [] }
        var out: [DeviceFirmwareStatus] = []

        func attr(_ name: String, in text: Substring) -> String {
            let marker = "\(name)=\""
            guard let r = text.range(of: marker) else { return "" }
            let after = text[r.upperBound...]
            guard let end = after.firstIndex(of: "\"") else { return "" }
            return decodeHTMLEntities(String(after[..<end]))
        }

        for chunk in chunks.dropFirst() {
            let rowSlice: Substring
            if let endTr = chunk.range(of: "</tr>", options: .caseInsensitive) {
                rowSlice = chunk[..<endTr.lowerBound]
            } else {
                rowSlice = chunk.prefix(6000)
            }
            let headSlice = rowSlice.prefix(1200)
            let name = attr("data-sort-name", in: headSlice)
            let installed = attr("data-sort-installed", in: headSlice)
            let available = attr("data-sort-available", in: headSlice)
            let status = attr("data-lf-status", in: headSlice).split(separator: " ").first.map(String.init) ?? "unknown"
            let searchText = attr("data-lf-text", in: headSlice)
            let autoOn = attr("data-lf-auto", in: headSlice) == "on"
            let visionectId = attr("data-fw-visionect-row", in: headSlice)
            guard !name.isEmpty || !visionectId.isEmpty else { continue }

            var releaseURL: String?
            if let hrefRange = rowSlice.range(of: "href=\"https://") {
                let start = rowSlice.index(hrefRange.lowerBound, offsetBy: 6)
                let after = rowSlice[start...]
                if let end = after.firstIndex(of: "\"") {
                    let candidate = decodeHTMLEntities(String(after[..<end]))
                    if URL(string: candidate)?.scheme?.lowercased() == "https" {
                        releaseURL = candidate
                    }
                }
            }

            out.append(DeviceFirmwareStatus(
                deviceId: visionectId,
                deviceName: name,
                installedVersion: installed,
                availableVersion: available,
                status: status,
                searchText: searchText,
                autoUpdate: autoOn,
                releaseURL: releaseURL
            ))
        }
        return out
    }

    private func fetchMCPDecksRaw() async throws -> [[String: Any]] {
        guard hasMCPToken else { return [] }
        var req = URLRequest(url: endpoint("/api/mcp/decks"))
        req.setValue("Bearer \(mcpToken)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else { return [] }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (json?["decks"] as? [[String: Any]]) ?? []
    }

    public func fetchImageData(relativeOrAbsolutePath path: String) async throws -> Data {
        guard let url = Self.resolveSameOriginImageURL(path, baseURL: baseURL) else {
            throw TesseraeError.invalidURL("Blocked cross-origin or invalid image path.")
        }
        return try await authedGET(url)
    }

    public static func resolveSameOriginImageURL(_ rawPath: String, baseURL: URL) -> URL? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("//") else { return nil }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            guard let abs = URL(string: trimmed),
                  let baseScheme = baseURL.scheme?.lowercased(),
                  let absScheme = abs.scheme?.lowercased(),
                  baseScheme == absScheme,
                  let baseHost = baseURL.host?.lowercased(),
                  let absHost = abs.host?.lowercased(),
                  baseHost == absHost else {
                return nil
            }
            let basePort = baseURL.port ?? (baseScheme == "https" ? 443 : 80)
            let absPort = abs.port ?? (absScheme == "https" ? 443 : 80)
            return basePort == absPort ? abs : nil
        }
        if trimmed.contains("://") { return nil }
        let relative = trimmed.hasPrefix("/") ? trimmed : "/\(trimmed)"
        return URL(string: baseURL.absoluteString + relative)
    }

    public static func encodePathSegment(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != ".", trimmed != ".." else { return nil }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: allowed),
              !encoded.contains("/") else {
            return nil
        }
        return encoded
    }

    // MARK: - Live SSE Events Stream (/events/stream)

    public func streamEvents() -> AsyncThrowingStream<ServerEvent, Error> {
        let url = endpoint("/events/stream")
        let baseSession = self.session
        return AsyncThrowingStream { continuation in
            let task = Task {
                var req = URLRequest(url: url)
                req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                req.timeoutInterval = 3600
                do {
                    let (bytes, resp) = try await baseSession.bytes(for: req)
                    if let http = resp as? HTTPURLResponse, http.statusCode == 302 {
                        continuation.finish(throwing: TesseraeError.authRequired)
                        return
                    }
                    let decoder = JSONDecoder()
                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        let trimmed = line.trimmingCharacters(in: .whitespaces)
                        guard trimmed.hasPrefix("data:") else { continue }
                        let jsonStr = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        guard let data = jsonStr.data(using: .utf8),
                              var ev = try? decoder.decode(ServerEvent.self, from: data) else {
                            continue
                        }
                        ev.rawPayloadJSON = Self.prettyPrintJSON(jsonStr)
                        ev.conditionNotes = Self.extractConditionNotes(fromJSON: data)
                        continuation.yield(ev)
                    }
                    continuation.finish()
                } catch {
                    if !Task.isCancelled {
                        continuation.finish(throwing: error)
                    } else {
                        continuation.finish()
                    }
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - Deploy Staged Changes

    public func deploy(change: StagedChange, consent: BindConsentMode = .none) async throws -> DeployResult {
        switch change.kind {
        case .deleted:
            try await deleteLineup(id: change.lineupId)
            return DeployResult(id: change.lineupId)
        case .added:
            guard let after = change.after else { throw TesseraeError.serverRefused("Missing draft for \(change.lineupId)") }
            if hasMCPToken && !after.fallbackPageId.isEmpty {
                return try await upsertViaMCP(lineup: after, consent: consent)
            }
            return try await createLineupViaWeb(lineup: after, consent: consent)
        case .modified:
            guard let after = change.after else { throw TesseraeError.serverRefused("Missing draft for \(change.lineupId)") }
            if hasMCPToken && (!after.fallbackPageId.isEmpty || after.fallbackPageId != (change.before?.fallbackPageId ?? "")) {
                return try await upsertViaMCP(lineup: after, consent: consent)
            }
            return try await saveLineupViaWeb(lineup: after, consent: consent)
        }
    }

    private func createLineupViaWeb(lineup: EditableLineup, consent: BindConsentMode) async throws -> DeployResult {
        var pairs: [(String, String)] = [
            ("name", lineup.name),
            ("intent", lineup.resolvedKind),
            ("interval_minutes", "\(max(1, lineup.intervalMinutes))"),
            ("advance_smart_sync", "0")
        ]
        if lineup.smartSync {
            pairs.append(("advance_smart_sync", "on"))
        }
        for did in lineup.deviceIds {
            pairs.append(("device_ids", did))
        }
        for step in lineup.steps {
            pairs.append(("page_ids", step.pageId))
            pairs.append(("dwell_minutes", "\(step.effectiveDwell(defaultInterval: lineup.intervalMinutes))"))
            let condJSON = Self.encodeConditions(step.conditions)
            pairs.append(("conditions[\(step.pageId)]", condJSON))
        }
        switch lineup.whenMode {
        case .at:
            pairs.append(("when", "at"))
            pairs.append(("start", lineup.startTime))
            pairs.append(("fires_at", lineup.startTime))
        case .between:
            pairs.append(("when", "between"))
            pairs.append(("start", lineup.startTime))
            pairs.append(("end", lineup.endTime.isEmpty ? "24:00" : lineup.endTime))
            for d in lineup.daysOfWeek.sorted() { pairs.append(("days", "\(d)")) }
        case .manual:
            pairs.append(("intent", "manual"))
        }
        if consent != .none {
            for pid in lineup.steps.map(\.pageId) {
                pairs.append((consent.rawValue, pid))
            }
        }

        let body = Data(formEncode(pairs).utf8)
        let (data, status) = try await authedSend(endpoint("/decks/new/lineup"), method: "POST", body: body, contentType: "application/x-www-form-urlencoded")
        if status == 409, let consentErr = parseBindConflict(data: data, lineup: lineup) {
            throw consentErr
        }
        guard (200...299).contains(status) else {
            throw TesseraeError.serverRefused(Self.extractErrorMessage(data) ?? "Create failed (HTTP \(status))")
        }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if let ok = json["ok"] as? Bool, !ok {
            throw TesseraeError.serverRefused((json["error"] as? String) ?? "Create refused.")
        }
        let newId = (json["id"] as? String) ?? lineup.id
        var warnings = (json["warnings"] as? [String]) ?? []

        // Apply advanced fields (enabled=false, priority, mode, minHold, overrides, readyCadence) via editor-save!
        if !lineup.enabled || lineup.advanceMode != .scheduled || lineup.priority != 0 || lineup.minHoldMinutes != 5 || lineup.smartSyncLeadS != 10 || lineup.steps.contains(where: { $0.refreshOverride != nil || $0.dwellMinutes != nil }) || lineup.whenMode == .at && lineup.daysOfWeek.sorted() != Array(0...6) {
            var followUp = lineup
            followUp.id = newId
            followUp.isNew = false
            followUp.revision = "" // freshly created
            let res = try await saveLineupViaWeb(lineup: followUp, consent: consent)
            warnings.append(contentsOf: res.warnings)
        }
        return DeployResult(id: newId, warnings: warnings)
    }

    private func saveLineupViaWeb(lineup: EditableLineup, consent: BindConsentMode) async throws -> DeployResult {
        var pairs: [(String, String)] = [
            ("respond", "json"),
            ("deck_id", lineup.id),
            ("name", lineup.name),
            ("enabled", "0"),
            ("pages", lineup.steps.map(\.pageId).joined(separator: ",")),
            ("advance_interval_minutes", "\(max(1, lineup.intervalMinutes))"),
            ("advance_smart_sync", "0"),
            ("advance_smart_sync_lead_s", "\(max(0, min(600, lineup.smartSyncLeadS)))"),
            ("advance_priority", "\(max(-1000, min(1000, lineup.priority)))"),
            ("advance_mode", lineup.advanceMode.rawValue),
            ("advance_min_hold_minutes", "\(max(0, min(120, lineup.minHoldMinutes)))"),
            ("refresh_interval_minutes", lineup.readyCadence),
            ("home", lineup.homePageId),
            ("entry", lineup.entryPageId),
            ("timeout", "\(max(0, min(120, lineup.homeTimeoutMinutes)))"),
            ("when_changed", "1"),
            ("when_mode", lineup.whenMode.rawValue),
            ("when_start", lineup.whenMode == .manual ? "" : lineup.startTime),
            ("when_end", lineup.whenMode == .between ? (lineup.endTime.isEmpty ? "24:00" : lineup.endTime) : ""),
            ("taps_flip", lineup.tapsFlip ? "on" : "0")
        ]
        if !lineup.revision.isEmpty {
            pairs.append(("revision", lineup.revision))
        }
        if lineup.enabled {
            pairs.append(("enabled", "on"))
        }
        if lineup.smartSync {
            pairs.append(("advance_smart_sync", "on"))
        }
        for did in lineup.deviceIds {
            pairs.append(("device_ids", did))
        }
        for d in lineup.daysOfWeek.sorted() {
            pairs.append(("advance_days", "\(d)"))
        }
        for step in lineup.steps {
            pairs.append(("dwell[\(step.pageId)]", step.dwellMinutes.map { "\($0)" } ?? ""))
            pairs.append(("override[\(step.pageId)]", step.refreshOverride ?? ""))
            pairs.append(("conditions[\(step.pageId)]", Self.encodeConditions(step.conditions)))
        }
        if consent != .none {
            for pid in lineup.steps.map(\.pageId) {
                pairs.append((consent.rawValue, pid))
            }
        }

        let body = Data(formEncode(pairs).utf8)
        let (data, status) = try await authedSend(endpoint("/decks/editor-save"), method: "POST", body: body, contentType: "application/x-www-form-urlencoded")
        if status == 409, let consentErr = parseBindConflict(data: data, lineup: lineup) {
            throw consentErr
        }
        guard (200...299).contains(status) else {
            throw TesseraeError.serverRefused(Self.extractErrorMessage(data) ?? "Save failed (HTTP \(status))")
        }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if let ok = json["ok"] as? Bool, !ok {
            throw TesseraeError.serverRefused((json["error"] as? String) ?? "Save refused by server.")
        }
        let warnings = (json["warnings"] as? [String]) ?? []
        return DeployResult(id: (json["id"] as? String) ?? lineup.id, warnings: warnings)
    }

    private func upsertViaMCP(lineup: EditableLineup, consent: BindConsentMode) async throws -> DeployResult {
        var deckObj: [String: Any] = [
            "id": lineup.id,
            "name": lineup.name,
            "enabled": lineup.enabled,
            "device_ids": lineup.deviceIds,
            "advance": lineup.whenMode == .manual ? "manual" : (lineup.tapsFlip ? "both" : "timer"),
            "advance_trigger": lineup.whenMode == .manual ? "cycle" : (lineup.whenMode == .at ? "daily" : (lineup.steps.count > 1 ? "cycle" : "interval")),
            "advance_interval_minutes": max(1, lineup.intervalMinutes),
            "advance_days_of_week": lineup.daysOfWeek.sorted(),
            "advance_smart_sync": lineup.smartSync,
            "advance_smart_sync_lead_s": lineup.smartSyncLeadS,
            "advance_priority": lineup.priority,
            "advance_mode": lineup.advanceMode.rawValue,
            "advance_min_hold_minutes": lineup.minHoldMinutes,
            "home_timeout_minutes": lineup.homeTimeoutMinutes,
            "refresh_interval_minutes": lineup.readyCadence == "request" ? 0 : (Int(lineup.readyCadence) ?? 15),
            "render_on_request": lineup.readyCadence == "request",
            "pages": lineup.steps.map { step -> [String: Any] in
                var p: [String: Any] = [
                    "page_id": step.pageId,
                    "links": [],
                    "conditions": step.conditions.map { $0.toTesseraeJSON() }
                ]
                if let d = step.dwellMinutes { p["dwell_minutes"] = d }
                if let ov = step.refreshOverride {
                    if ov == "request" {
                        p["refresh_interval_minutes"] = 0
                        p["render_on_request"] = true
                    } else if let m = Int(ov) {
                        p["refresh_interval_minutes"] = m
                    }
                }
                return p
            }
        ]
        if !lineup.homePageId.isEmpty { deckObj["home_page_id"] = lineup.homePageId }
        if !lineup.entryPageId.isEmpty { deckObj["entry_page_id"] = lineup.entryPageId }
        if !lineup.fallbackPageId.isEmpty { deckObj["advance_fallback_page_id"] = lineup.fallbackPageId }

        switch lineup.whenMode {
        case .at:
            deckObj["advance_fires_at"] = lineup.startTime
        case .between:
            if lineup.steps.count > 1 {
                deckObj["advance_anchor"] = lineup.startTime
                if !lineup.endTime.isEmpty && lineup.endTime != "24:00" {
                    deckObj["advance_end_at"] = lineup.endTime
                }
            } else {
                deckObj["advance_window_start"] = lineup.startTime
                if !lineup.endTime.isEmpty && lineup.endTime != "24:00" {
                    deckObj["advance_window_end"] = lineup.endTime
                }
            }
        case .manual:
            break
        }
        if consent != .none {
            deckObj[consent.rawValue] = lineup.steps.map(\.pageId)
        }

        var req = URLRequest(url: endpoint("/api/mcp/decks"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(mcpToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: deckObj)

        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse else { throw TesseraeError.network("No response") }
        if http.statusCode == 409, let consentErr = parseBindConflict(data: data, lineup: lineup) {
            throw consentErr
        }
        guard (200...299).contains(http.statusCode) else {
            throw TesseraeError.serverRefused(Self.extractErrorMessage(data) ?? "MCP deck save failed (HTTP \(http.statusCode))")
        }
        return DeployResult(id: lineup.id, viaMCP: true)
    }

    private func deleteLineup(id: String) async throws {
        guard let seg = Self.encodePathSegment(id) else {
            throw TesseraeError.invalidURL("Invalid lineup identifier")
        }
        if hasMCPToken {
            var req = URLRequest(url: endpoint("/api/mcp/decks/\(seg)"))
            req.httpMethod = "DELETE"
            req.setValue("Bearer \(mcpToken)", forHTTPHeaderField: "Authorization")
            let (_, resp) = try await perform(req)
            if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) { return }
        }
        let (_, status) = try await authedSend(endpoint("/decks/\(seg)/delete"), method: "POST", body: nil, contentType: "application/x-www-form-urlencoded")
        guard (200...399).contains(status) else {
            throw TesseraeError.serverRefused("Delete failed (HTTP \(status)).")
        }
    }

    // MARK: - Immediate Hardware Actions

    public func pushDeckNow(id: String) async throws {
        guard let seg = Self.encodePathSegment(id) else {
            throw TesseraeError.invalidURL("Invalid lineup identifier")
        }
        let (_, status) = try await authedSend(endpoint("/decks/\(seg)/push"), method: "POST", body: nil, contentType: "application/x-www-form-urlencoded")
        guard (200...399).contains(status) else {
            throw TesseraeError.serverRefused("Push failed (HTTP \(status)).")
        }
    }

    public func stepDeck(id: String, direction: String = "next") async throws {
        guard let seg = Self.encodePathSegment(id) else {
            throw TesseraeError.invalidURL("Invalid lineup identifier")
        }
        let body = Data(formEncode([("dir", direction)]).utf8)
        let (_, status) = try await authedSend(endpoint("/decks/\(seg)/step"), method: "POST", body: body, contentType: "application/x-www-form-urlencoded")
        guard (200...399).contains(status) else {
            throw TesseraeError.serverRefused("Step failed (HTTP \(status)).")
        }
    }

    public func pushStepNow(deckId: String, pageId: String, displayId: String? = nil) async throws {
        guard let seg = Self.encodePathSegment(deckId) else {
            throw TesseraeError.invalidURL("Invalid lineup identifier")
        }
        var obj: [String: Any] = ["page_id": pageId]
        if let displayId { obj["display_id"] = displayId }
        let body = try JSONSerialization.data(withJSONObject: obj)
        let (data, status) = try await authedSend(endpoint("/decks/\(seg)/push-step"), method: "POST", body: body, contentType: "application/json")
        guard (200...299).contains(status) else {
            throw TesseraeError.serverRefused(Self.extractErrorMessage(data) ?? "Push step failed (HTTP \(status)).")
        }
    }

    /// Force-publishes a saved dashboard directly to its bound display(s) via `/send/page` (no MCP token required).
    public func pushPageToBoundPanels(pageId: String, holdMinutes: Int? = nil) async throws {
        let cleanId = pageId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { throw TesseraeError.invalidURL("Invalid dashboard identifier") }
        var pairs: [(String, String)] = [
            ("page_id", cleanId),
            ("return_to", "dashboards")
        ]
        if let holdMinutes, holdMinutes > 0 {
            pairs.append(("hold_minutes", "\(min(10080, holdMinutes))"))
        }
        let body = Data(formEncode(pairs).utf8)
        let (data, status) = try await authedSend(
            endpoint("/send/page"),
            method: "POST",
            body: body,
            contentType: "application/x-www-form-urlencoded"
        )
        guard (200...399).contains(status) else {
            throw TesseraeError.serverRefused(Self.extractErrorMessage(data) ?? "Push dashboard failed (HTTP \(status)).")
        }
    }

    /// Renders and pushes a saved canvas dashboard directly to explicit device IDs via MCP (`/api/mcp/pages/<id>/push`).
    public func pushPageToDevicesViaMCP(pageId: String, deviceIds: [String]) async throws -> (sent: [String], errors: [String]) {
        guard hasMCPToken else {
            throw TesseraeError.serverRefused("An MCP Bearer token is required to push to arbitrary panels.")
        }
        guard let seg = Self.encodePathSegment(pageId) else {
            throw TesseraeError.invalidURL("Invalid dashboard identifier")
        }
        let cleanTargets = deviceIds.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !cleanTargets.isEmpty else {
            throw TesseraeError.serverRefused("Select at least one target panel.")
        }
        var req = URLRequest(url: endpoint("/api/mcp/pages/\(seg)/push"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(mcpToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["device_ids": cleanTargets])
        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse else {
            throw TesseraeError.network("No response")
        }
        guard (200...299).contains(http.statusCode) else {
            throw TesseraeError.serverRefused(Self.extractErrorMessage(data) ?? "MCP push failed (HTTP \(http.statusCode)).")
        }
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let sent = (json["sent"] as? [String]) ?? []
        let rawErrors = (json["errors"] as? [[String: Any]]) ?? []
        let errors = rawErrors.compactMap { item -> String? in
            let did = (item["device_id"] as? String) ?? "device"
            let msg = (item["error"] as? String) ?? (item["message"] as? String) ?? "failed"
            return "\(did): \(msg)"
        }
        return (sent, errors)
    }

    // MARK: - Authenticated HTTP Helpers

    private func endpoint(_ path: String) -> URL {
        URL(string: baseURL.absoluteString + path) ?? baseURL
    }

    private func perform(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            throw TesseraeError.network(error.localizedDescription)
        }
    }

    private func authedGET(_ url: URL) async throws -> Data {
        let (data, status) = try await authedRawGET(url)
        guard (200...299).contains(status) else {
            throw TesseraeError.httpError(status, Self.extractErrorMessage(data) ?? "Request failed")
        }
        return data
    }

    private func authedRawGET(_ url: URL, retried: Bool = false) async throws -> (Data, Int) {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse else {
            throw TesseraeError.network("No HTTP response")
        }
        if (300...399).contains(http.statusCode),
           (http.value(forHTTPHeaderField: "Location") ?? "").contains("/login") {
            if !retried && !password.isEmpty {
                try await signIn()
                return try await authedRawGET(url, retried: true)
            }
            throw TesseraeError.authRequired
        }
        return (data, http.statusCode)
    }

    private func authedSend(_ url: URL, method: String, body: Data?, contentType: String, retried: Bool = false) async throws -> (Data, Int) {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        req.setValue("application/json, text/html", forHTTPHeaderField: "Accept")
        req.setValue(baseURL.absoluteString, forHTTPHeaderField: "Origin")
        req.httpBody = body
        let (data, resp) = try await perform(req)
        guard let http = resp as? HTTPURLResponse else {
            throw TesseraeError.network("No HTTP response")
        }
        if (300...399).contains(http.statusCode),
           (http.value(forHTTPHeaderField: "Location") ?? "").contains("/login") {
            if !retried && !password.isEmpty {
                try await signIn()
                return try await authedSend(url, method: method, body: body, contentType: contentType, retried: true)
            }
            throw TesseraeError.authRequired
        }
        return (data, http.statusCode)
    }

    private func formEncode(_ pairs: [(String, String)]) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=/?#")
        return pairs.map { k, v in
            let ek = k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k
            let ev = v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v
            return "\(ek)=\(ev)"
        }.joined(separator: "&")
    }

    private func parseBindConflict(data: Data, lineup: EditableLineup) -> TesseraeError? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["code"] as? String) == "pages_not_bound" else {
            return nil
        }
        let unbound = (json["unbound_pages"] as? [[String: Any]]) ?? []
        let pageIds = unbound.compactMap { $0["id"] as? String }
        let names = unbound.compactMap { $0["name"] as? String }.joined(separator: ", ")
        let msg = "Dashboard(s) bound to another display: \(names). Choose whether to share them with this display or move them."
        return .bindConsentRequired(message: msg, deckId: lineup.id, pageIds: pageIds, deviceIds: lineup.deviceIds)
    }

    private static func extractErrorMessage(_ data: Data) -> String? {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = json["error"] as? String { return err }
            if let msg = json["message"] as? String { return msg }
        }
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : String(text.prefix(240))
    }

    private static func encodeConditions(_ conditions: [LineupCondition]) -> String {
        let arr = conditions.map { $0.toTesseraeJSON() }
        guard let data = try? JSONSerialization.data(withJSONObject: arr),
              let str = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return str
    }

    // MARK: - Parse `dxe-data` JSON Island (app/deck_routes.py._editor_state)

    public static func extractEditorStateJSON(from html: String) -> [String: Any]? {
        guard let markerRange = html.range(of: "id=\"dxe-data\">") else { return nil }
        let afterMarker = html[markerRange.upperBound...]
        guard let endRange = afterMarker.range(of: "</script>") else { return nil }
        let raw = afterMarker[..<endRange.lowerBound]
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&#34;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
        guard let data = raw.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    public static func parseEditableLineup(from state: [String: Any]) -> EditableLineup? {
        guard let id = state["deckId"] as? String, !id.isEmpty else { return nil }
        let name = (state["name"] as? String) ?? id
        let enabled = (state["enabled"] as? Bool) ?? true
        let revision = (state["revision"] as? String) ?? ""
        let when = (state["when"] as? [String: Any]) ?? [:]
        let whenMode = WhenMode(rawValue: (when["mode"] as? String) ?? "between") ?? .between
        let start = (when["start"] as? String) ?? (whenMode == .manual ? "" : "00:00")
        let end = (when["end"] as? String) ?? (whenMode == .between ? "24:00" : "")
        let days = (when["days"] as? [Int]) ?? Array(0...6)
        let kindHint = (when["kind"] as? String) ?? "cycle"

        let displays = (state["displays"] as? [String]) ?? {
            if let single = state["display"] as? String, !single.isEmpty { return [single] }
            return []
        }()

        let cadenceRaw: String
        if let cStr = state["cadence"] as? String {
            cadenceRaw = cStr
        } else if let cInt = state["cadence"] as? Int {
            cadenceRaw = "\(cInt)"
        } else {
            cadenceRaw = "15"
        }

        let rawSteps = (state["steps"] as? [[String: Any]]) ?? []
        let steps: [EditableStep] = rawSteps.compactMap { s in
            guard let pid = s["id"] as? String else { return nil }
            let dwell = s["dwell"] as? Int
            let override: String?
            if let oStr = s["override"] as? String, !oStr.isEmpty {
                override = oStr
            } else if let oInt = s["override"] as? Int {
                override = "\(oInt)"
            } else {
                override = nil
            }
            let rawConds = (s["conditions"] as? [[String: Any]]) ?? []
            let conds = rawConds.compactMap { LineupCondition.fromTesseraeJSON($0) }
            return EditableStep(pageId: pid, dwellMinutes: dwell, refreshOverride: override, conditions: conds)
        }

        return EditableLineup(
            id: id,
            isNew: false,
            revision: revision,
            name: name,
            enabled: enabled,
            deviceIds: displays,
            whenMode: whenMode,
            startTime: start,
            endTime: end,
            daysOfWeek: days.sorted(),
            advance: (state["advance"] as? String) ?? "timer",
            intervalMinutes: (state["interval"] as? Int) ?? 15,
            homePageId: (state["home"] as? String) ?? "",
            entryPageId: "",
            homeTimeoutMinutes: (state["timeout"] as? Int) ?? 0,
            smartSync: (state["smartSync"] as? Bool) ?? false,
            smartSyncLeadS: (state["lead"] as? Int) ?? 10,
            priority: (state["priority"] as? Int) ?? 0,
            advanceMode: AdvanceMode(rawValue: (state["mode"] as? String) ?? "scheduled") ?? .scheduled,
            minHoldMinutes: (state["minHold"] as? Int) ?? 5,
            readyCadence: cadenceRaw,
            fallbackPageId: "",
            steps: steps,
            kindHint: kindHint
        )
    }
}
