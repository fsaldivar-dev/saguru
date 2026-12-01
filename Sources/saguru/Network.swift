import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The network monitor. There is no proxy and no certificate: Saguru launches the app with a small
// library inside it (agent/SaguruAgent.m) that reports every URLSession request and can answer chosen
// ones with a saved response. The two talk through a folder (see the agent for the format).

struct NetHeader: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var value: String
}

/// One request the app made, and its response once it arrives.
struct NetEntry: Identifiable, Equatable {
    let id: String
    var method = "GET"
    var url = ""
    var started = Date()
    var requestHeaders: [NetHeader] = []
    var requestSize = 0
    var requestBody: URL?
    var finished = false
    var status: Int?
    var duration: Double?
    var responseHeaders: [NetHeader] = []
    var responseSize = 0
    var responseBody: URL?
    var mime = ""
    var error: String?
    var mocked = false
    /// "HTTP/2", when the request really went to the network.
    var version = ""

    var parts: URLComponents? { URLComponents(string: url) }
    var host: String { parts?.host ?? "" }
    var path: String {
        guard let parts else { return url }
        return parts.path.isEmpty ? "/" : parts.path
    }
    var query: [NetHeader] { (parts?.queryItems ?? []).map { NetHeader(name: $0.name, value: $0.value ?? "") } }
    /// What a mock is matched against: the URL without its query.
    var route: String {
        guard var parts else { return url }
        parts.query = nil
        parts.fragment = nil
        return parts.string ?? url
    }

    /// The message as it travels: start line, headers, an empty line and the body (when it is text).
    func raw(request: Bool) -> String {
        let file = request ? requestBody : responseBody
        var lines: [String]
        if request {
            let target = path + (parts?.percentEncodedQuery.map { "?\($0)" } ?? "")
            lines = ["\(method) \(target)" + (version.isEmpty ? "" : " \(version)")]
            if !requestHeaders.contains(where: { $0.name.lowercased() == "host" }), !host.isEmpty { lines.append("Host: \(host)") }
            lines += requestHeaders.map { "\($0.name): \($0.value)" }
        } else {
            lines = [(version.isEmpty ? "HTTP" : version) + " \(status.map(String.init) ?? "")"]
            lines += responseHeaders.map { "\($0.name): \($0.value)" }
        }
        guard let file, let data = try? Data(contentsOf: file), !data.isEmpty else { return lines.joined(separator: "\n") }
        lines.append("")
        if case .text(let text, _) = BodyContent.read(data, mime: request ? "" : mime) {
            lines.append(text)
        } else {
            lines.append(tr("(%@ de contenido binario)", "\(NetFormat.size(data.count))"))
        }
        return lines.joined(separator: "\n")
    }

    /// "JSON", "Imagen", "HTML"…: what the table shows as the kind of answer.
    var kind: String {
        let type = mime.lowercased()
        if type.contains("json") { return "JSON" }
        if type.hasPrefix("image/") { return "Imagen" }
        if type.contains("html") { return "HTML" }
        if type.contains("xml") { return "XML" }
        if type.contains("javascript") { return "JS" }
        if type.hasPrefix("text/") { return "Texto" }
        if type.hasPrefix("video/") { return "Video" }
        if type.hasPrefix("audio/") { return "Audio" }
        if type.contains("pdf") { return "PDF" }
        if type.contains("zip") || type.contains("octet-stream") { return "Binario" }
        return type.isEmpty ? "" : (type.split(separator: "/").last.map(String.init) ?? type)
    }
}

/// One of the answers a mock can give.
struct NetResponse: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    /// What tells it from the others of its route: "pagado", "sin saldo".
    var name = ""
    var status = 200
    var headers: [NetHeader] = []
    /// Milliseconds the answer waits, to imitate the network.
    var delay = 0
    /// Given only to the requests that hold `whenContains` in this part: "query", "header" or "body". Empty for no rule.
    var whenIn = ""
    var whenContains = ""
    /// Instead of an answer, the network failing: "offline", "timeout" or "lost". Empty for a normal answer.
    var fault = ""

    static let parts: [(id: String, name: String)] = [("", "Sin regla"), ("query", "La query contiene"), ("header", "Una cabecera contiene"), ("body", "El cuerpo contiene")]
    static let faults: [(id: String, name: String)] = [("", "Responder con normalidad"), ("offline", "Sin conexión"), ("timeout", "Tiempo agotado"), ("lost", "Conexión perdida")]

    var hasRule: Bool { !whenIn.isEmpty && !whenContains.isEmpty }

    /// How it is listed: "200 · pagado", or what fails when it is a failure.
    var title: String {
        let what = fault.isEmpty ? "\(status)" : tr(Self.faults.first { $0.id == fault }?.name ?? "")
        return name.isEmpty ? what : "\(what) · \(name)"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try box.decodeIfPresent(String.self, forKey: .name) ?? ""
        status = try box.decodeIfPresent(Int.self, forKey: .status) ?? 200
        headers = try box.decodeIfPresent([NetHeader].self, forKey: .headers) ?? []
        delay = try box.decodeIfPresent(Int.self, forKey: .delay) ?? 0
        whenIn = try box.decodeIfPresent(String.self, forKey: .whenIn) ?? ""
        whenContains = try box.decodeIfPresent(String.self, forKey: .whenContains) ?? ""
        fault = try box.decodeIfPresent(String.self, forKey: .fault) ?? ""
    }
}

/// A mock: an address of the app's server, and the answers Saguru can give in its place.
struct NetMock: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    /// GET, POST… or ANY for whichever.
    var method: String
    /// The address it answers for, without the query. "*" stands for anything and ":name" for one piece of the
    /// path ("https://api.example.com/users/:id"); one that starts with "/" is for any server.
    var url: String
    /// What this route is for, in the tester's words.
    var note = ""
    var enabled = true
    /// Never empty.
    var responses: [NetResponse]
    /// The answer given when no rule of another one fits: the route's answer, unless something says otherwise.
    var chosen: String
    /// How the answer is picked: "" by rules, "sequence" one after another on each request, "random".
    var mode = ""

    static let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "ANY"]
    static let modes: [(id: String, name: String)] = [("", "Por reglas"), ("sequence", "Una tras otra"), ("random", "Al azar")]

    /// The answer the route gives by default.
    var main: NetResponse { responses.first { $0.id == chosen } ?? responses[0] }

    init(method: String, url: String, response: NetResponse) {
        self.method = method; self.url = url; responses = [response]; chosen = response.id
    }

    private enum Keys: String, CodingKey { case id, method, url, note, enabled, responses, chosen, mode, status, headers, delay, whenIn, whenContains, fault }

    // Read by hand: a mock saved when each one had a single answer becomes a route with that answer.
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        id = try box.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        method = try box.decode(String.self, forKey: .method)
        url = try box.decode(String.self, forKey: .url)
        note = try box.decodeIfPresent(String.self, forKey: .note) ?? ""
        enabled = try box.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        mode = try box.decodeIfPresent(String.self, forKey: .mode) ?? ""
        if let saved = try box.decodeIfPresent([NetResponse].self, forKey: .responses), !saved.isEmpty {
            responses = saved
            chosen = try box.decodeIfPresent(String.self, forKey: .chosen) ?? saved[0].id
        } else {
            var only = NetResponse()
            // Its body is kept under the old mock's name.
            only.id = id
            only.status = try box.decodeIfPresent(Int.self, forKey: .status) ?? 200
            only.headers = try box.decodeIfPresent([NetHeader].self, forKey: .headers) ?? []
            only.delay = try box.decodeIfPresent(Int.self, forKey: .delay) ?? 0
            only.whenIn = try box.decodeIfPresent(String.self, forKey: .whenIn) ?? ""
            only.whenContains = try box.decodeIfPresent(String.self, forKey: .whenContains) ?? ""
            only.fault = try box.decodeIfPresent(String.self, forKey: .fault) ?? ""
            responses = [only]
            chosen = only.id
        }
        if !responses.contains(where: { $0.id == chosen }) { chosen = responses[0].id }
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy: Keys.self)
        try box.encode(id, forKey: .id); try box.encode(method, forKey: .method); try box.encode(url, forKey: .url)
        try box.encode(note, forKey: .note); try box.encode(enabled, forKey: .enabled); try box.encode(responses, forKey: .responses)
        try box.encode(chosen, forKey: .chosen); try box.encode(mode, forKey: .mode)
    }

    /// Whether this mock's address fits a request's route (its URL without the query).
    func fits(method: String, route: String) -> Bool {
        guard self.method == "ANY" || self.method == method.uppercased() else { return false }
        return MockPattern.matches(url, route)
    }
}

/// A mock's address as a pattern. The agent inside the app reads it the same way (Pattern in SaguruAgent.m).
enum MockPattern {
    static func regex(_ address: String) -> String {
        var regex = "^"
        if address.hasPrefix("/") { regex += "[A-Za-z][A-Za-z0-9+.-]*://[^/]+" }
        let characters = Array(address)
        var index = 0
        while index < characters.count {
            let c = characters[index]
            if c == "*" { regex += ".*"; index += 1; continue }
            if c == ":", index > 0, characters[index - 1] == "/", index + 1 < characters.count, characters[index + 1].isLetter {
                index += 1
                while index < characters.count, characters[index].isLetter || characters[index].isNumber || characters[index] == "_" { index += 1 }
                regex += "[^/]+"
                continue
            }
            regex += NSRegularExpression.escapedPattern(for: String(c))
            index += 1
        }
        return regex + "$"
    }

    static func matches(_ address: String, _ route: String) -> Bool {
        route.range(of: regex(address), options: .regularExpression) != nil
    }

    /// Whether the address is one place and no other: no "*" and no ":name".
    static func isExact(_ address: String) -> Bool { regex(address) == "^" + NSRegularExpression.escapedPattern(for: address) + "$" }
}

/// A situation with a name: "sin saldo", "servidor caído". It remembers which mocks are on and which answer
/// each one gives; choosing it puts them back that way, so a whole situation is one click away.
struct NetScenario: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    /// The mocks that are on.
    var mocks: [String]
    /// The answer each mock gives, by mock.
    var picks: [String: String] = [:]

    init(name: String, mocks: [String], picks: [String: String]) { self.name = name; self.mocks = mocks; self.picks = picks }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try box.decode(String.self, forKey: .name)
        mocks = try box.decodeIfPresent([String].self, forKey: .mocks) ?? []
        picks = try box.decodeIfPresent([String: String].self, forKey: .picks) ?? [:]
    }
}

enum NetFormat {
    static func duration(_ seconds: Double?) -> String {
        guard let seconds else { return "…" }
        return seconds < 1 ? "\(Int((seconds * 1000).rounded())) ms" : String(format: "%.2f s", seconds)
    }

    static func size(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024) }
        return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
    }

    static func color(status: Int?, error: String?) -> Color {
        if error != nil { return Color(nsColor: .systemRed) }
        guard let status else { return .secondary }
        switch status {
        case 200..<300: return Color(nsColor: .systemGreen)
        case 300..<400: return Color(nsColor: .systemTeal)
        case 400..<500: return Color(nsColor: .systemOrange)
        default: return Color(nsColor: .systemRed)
        }
    }
}

final class NetworkModel: ObservableObject {
    enum StatusFilter: String, CaseIterable { case all = "Todas", ok = "2xx", redirect = "3xx", client = "4xx", server = "5xx", failed = "Error", mocked = "Mock" }

    @Published var entries: [NetEntry] = []
    @Published var selection: NetEntry.ID?
    @Published var mocks: [NetMock] = []
    @Published var mockSelection: NetMock.ID?
    @Published var scenarios: [NetScenario] = []
    /// The scenario in use, if any: its mocks are the ones turned on, and turning one on or off changes it.
    @Published var scenario: NetScenario.ID?
    @Published var search = ""
    @Published var statusFilter = StatusFilter.all
    @Published var showingMocks = false
    /// "udid|bundle" of the app being watched, while it is.
    @Published private(set) var watching: String?
    @Published var problem: String?

    unowned let panel: PanelModel
    private var folder: URL?
    private var offset: UInt64 = 0
    private var pending = Data()
    private var timer: Timer?
    private var mocksOwner = ""
    private var index: [String: Int] = [:]

    init(panel: PanelModel) {
        self.panel = panel
    }

    private var key: String? {
        guard let udid = panel.selected, !panel.appID.isEmpty else { return nil }
        return "\(udid)|\(panel.appID)"
    }

    /// Whether the app chosen in the rail is the one being watched.
    /// The chosen app is running, launched by Saguru, and reporting its network.
    var isWatching: Bool { watching != nil && watching == key && panel.agentInside }

    var filtered: [NetEntry] {
        let text = search.trimmingCharacters(in: .whitespaces).lowercased()
        return entries.filter { entry in
            if !text.isEmpty, !entry.url.lowercased().contains(text), !entry.method.lowercased().contains(text) { return false }
            switch statusFilter {
            case .all: return true
            case .ok: return (200..<300).contains(entry.status ?? 0)
            case .redirect: return (300..<400).contains(entry.status ?? 0)
            case .client: return (400..<500).contains(entry.status ?? 0)
            case .server: return (entry.status ?? 0) >= 500
            case .failed: return entry.error != nil
            case .mocked: return entry.mocked
            }
        }
    }

    var selected: NetEntry? { selection.flatMap { id in index[id].map { entries[$0] } } }

    // MARK: Watching

    /// Shows the app's network. An app launched by Saguru is already reporting it; otherwise it is relaunched,
    /// because an app can only be watched from its launch.
    func start() {
        guard panel.selected != nil, !panel.appID.isEmpty else { problem = "Elige una app para ver su red."; return }
        if panel.agentInside, watching == key { return }
        relaunch()
    }

    /// Launches the app again, to capture from its start.
    func relaunch() {
        problem = nil
        panel.launchWithAgent { failure in if let failure { self.problem = failure } }
    }

    /// A launch by Saguru is about to happen: a fresh folder for the agent to report to. Every such launch
    /// is watched, whichever tool asked for it.
    func beginSession(for key: String) -> URL {
        loadMocksIfNeeded()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("saguru-net/\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.folder = folder
        clear()
        offset = 0
        pending = Data()
        publishMocks()
        watching = key
        shownFor = key
        parked[key] = nil
        if timer == nil {
            let timer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in self?.poll() }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        return folder
    }

    // MARK: One app at a time

    /// What was captured from an app, put away while another app is chosen.
    private struct Capture {
        var entries: [NetEntry]
        var index: [String: Int]
        var selection: NetEntry.ID?
        var folder: URL?
        var offset: UInt64
        var pending: Data
        var problem: String?
        var search: String
        var filter: StatusFilter
    }

    private var parked: [String: Capture] = [:]
    /// The app whose requests are the ones in `entries`.
    private var shownFor: String?

    /// Another app (or another simulator) was chosen. The requests in sight were the other app's: they are put
    /// away with it, and this app's own come back if it had any. Coming back to an app still being captured,
    /// what it did meanwhile is read then.
    func appChanged() {
        let now = key
        guard now != shownFor else { return }
        if let old = shownFor {
            parked[old] = Capture(entries: entries, index: index, selection: selection, folder: folder, offset: offset, pending: pending, problem: problem, search: search, filter: statusFilter)
        }
        let back = now.flatMap { parked.removeValue(forKey: $0) }
        entries = back?.entries ?? []
        index = back?.index ?? [:]
        selection = back?.selection
        folder = back?.folder
        offset = back?.offset ?? 0
        pending = back?.pending ?? Data()
        problem = back?.problem
        search = back?.search ?? ""
        statusFilter = back?.filter ?? .all
        shownFor = now
        if folder != nil { poll() }
    }

    func agentWentAway() {
        guard watching != nil else { return }
        problem = "La app se cerró o se lanzó fuera de Saguru: ya no se captura."
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        watching = nil
    }

    func clear() {
        entries = []
        index = [:]
        selection = nil
    }

    /// Reads what the agent has written since the last look.
    private func poll() {
        guard let folder, let handle = try? FileHandle(forReadingFrom: folder.appendingPathComponent("events.jsonl")) else { return }
        defer { try? handle.close() }
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readToEnd(), !data.isEmpty else { return }
        offset += UInt64(data.count)
        pending.append(data)
        var changed = entries
        var touched = false
        while let newline = pending.firstIndex(of: 0x0A) {
            let line = pending.subdata(in: pending.startIndex..<newline)
            pending.removeSubrange(pending.startIndex...newline)
            guard let event = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let phase = event["phase"] as? String, let id = event["id"] as? String else { continue }
            let headers = ((event["headers"] as? [String: Any]) ?? [:])
                .map { NetHeader(name: $0.key, value: "\($0.value)") }
                .sorted { $0.name.lowercased() < $1.name.lowercased() }
            let body = (event["body"] as? String).map { URL(fileURLWithPath: $0) }
            if phase == "start" {
                var entry = NetEntry(id: id)
                entry.method = event["method"] as? String ?? "GET"
                entry.url = event["url"] as? String ?? ""
                entry.started = Date(timeIntervalSince1970: event["time"] as? Double ?? Date().timeIntervalSince1970)
                entry.requestHeaders = headers
                entry.requestSize = event["size"] as? Int ?? 0
                entry.requestBody = body
                index[id] = changed.count
                changed.append(entry)
                touched = true
            } else if phase == "end", let position = index[id] {
                changed[position].finished = true
                changed[position].status = event["status"] as? Int
                changed[position].duration = event["duration"] as? Double
                changed[position].responseHeaders = headers
                changed[position].responseSize = event["size"] as? Int ?? 0
                changed[position].responseBody = body
                changed[position].mime = event["mime"] as? String ?? ""
                changed[position].error = event["error"] as? String
                changed[position].mocked = event["mocked"] as? Bool ?? false
                if let name = event["protocol"] as? String {
                    changed[position].version = ["h2": "HTTP/2", "h3": "HTTP/3", "http/1.1": "HTTP/1.1"][name.lowercased()] ?? name.uppercased()
                }
                if let sent = event["sent"] as? [String: Any], !sent.isEmpty {
                    changed[position].requestHeaders = sent.map { NetHeader(name: $0.key, value: "\($0.value)") }
                        .sorted { $0.name.lowercased() < $1.name.lowercased() }
                }
                touched = true
            }
        }
        if touched { entries = changed }
    }

    // MARK: Mocks

    private var store: URL? {
        // With the ambiente in use, or for the review only.
        panel.appID.isEmpty ? nil : Workspace.shared.folder("mocks/\(panel.appID)")
    }

    /// Where an answer's body is kept: a file of its own, so images and other binaries stay whole.
    func bodyFile(of response: NetResponse) -> URL? { store?.appendingPathComponent("\(response.id).body") }

    /// Another project was opened: its mocks replace the ones at hand.
    func reloadMocks() {
        mocksOwner = ""
        loadMocksIfNeeded()
        publishMocks()
    }

    /// Mocks are kept per app, with its project.
    func loadMocksIfNeeded() {
        guard mocksOwner != panel.appID else { return }
        mocksOwner = panel.appID
        mockSelection = nil
        scenarios = []
        scenario = nil
        guard let store, let data = try? Data(contentsOf: store.appendingPathComponent("mocks.json")),
              let saved = try? JSONDecoder().decode([NetMock].self, from: data) else { mocks = []; return }
        // Answers that used to be separate mocks for one address are the answers of one route now.
        var routes: [NetMock] = [], moved: [String: String] = [:]
        for mock in saved {
            if let index = routes.firstIndex(where: { $0.method == mock.method && $0.url == mock.url }) {
                routes[index].responses += mock.responses
                if routes[index].main.hasRule, let plain = mock.responses.first(where: { !$0.hasRule }) { routes[index].chosen = plain.id }
                routes[index].enabled = routes[index].enabled || mock.enabled
                moved[mock.id] = routes[index].id
            } else {
                routes.append(mock)
            }
        }
        mocks = routes
        mockSelection = routes.first?.id
        if let data = try? Data(contentsOf: store.appendingPathComponent("scenarios.json")),
           let kept = try? JSONDecoder().decode(ScenarioFile.self, from: data) {
            scenarios = kept.scenarios.map { old in
                var scenario = old
                scenario.mocks = Array(NSOrderedSet(array: old.mocks.map { moved[$0] ?? $0 })) as? [String] ?? old.mocks
                return scenario
            }
            scenario = kept.scenarios.contains { $0.id == kept.active } ? kept.active : nil
        }
        if !moved.isEmpty { saveMocks() }
    }

    private struct ScenarioFile: Codable {
        var active: String?
        var scenarios: [NetScenario]
    }

    /// The mock a captured request would get: the same one the agent would pick.
    func mock(for entry: NetEntry) -> NetMock? {
        ordered(mocks).first { $0.fits(method: entry.method, route: entry.route) }
    }

    /// The order mocks are tried in: one for an exact address before one with "*" or ":name"; otherwise, the
    /// order of the list.
    private func ordered(_ list: [NetMock]) -> [NetMock] {
        list.enumerated().sorted { (MockPattern.isExact($0.element.url) ? 0 : 1, $0.offset) < (MockPattern.isExact($1.element.url) ? 0 : 1, $1.offset) }.map(\.element)
    }

    /// Of what a server sends with an answer, only these mean something to the app that gets a mock; the rest
    /// (its cache, its tracing, its own names) is noise in a mock and is left out.
    private static let keptHeaders: Set<String> = ["content-type", "content-disposition", "content-language", "location", "set-cookie", "www-authenticate", "retry-after"]

    /// Turns a captured request into a mock: from now on the app gets this same answer without the network.
    func createMock(from entry: NetEntry) {
        if let existing = mocks.first(where: { $0.method == entry.method.uppercased() && $0.url == entry.route }) {
            mockSelection = existing.id
            showingMocks = true
            return
        }
        guard let store else { return }
        var response = NetResponse()
        response.status = entry.status ?? 200
        response.headers = entry.responseHeaders.filter { Self.keptHeaders.contains($0.name.lowercased()) }.map { NetHeader(name: $0.name, value: $0.value) }
        if response.headers.isEmpty, !entry.mime.isEmpty { response.headers = [NetHeader(name: "Content-Type", value: entry.mime)] }
        try? FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        let target = store.appendingPathComponent("\(response.id).body")
        // The body was saved already decoded, so it is kept as it is read.
        if let body = entry.responseBody { try? FileManager.default.copyItem(at: body, to: target) } else { try? Data().write(to: target) }
        add(NetMock(method: entry.method.uppercased(), url: entry.route, response: response))
        panel.say(tr("Mock creado: %@ %@", "\(entry.method)", "\(entry.path)"))
    }

    /// A mock written from nothing, for an answer the server does not give yet.
    func createMock() {
        guard store != nil else { panel.say("Elige una app para crear mocks"); return }
        let response = newResponse(body: "{\n  \"ok\": true\n}")
        add(NetMock(method: "GET", url: "https://api.example.com/recurso/:id", response: response))
    }

    /// An answer ready to be added to a route, with its body written. `like` starts it as a copy of another.
    func newResponse(like other: NetResponse? = nil, body: String = "{}") -> NetResponse {
        var response = NetResponse()
        if let other {
            response = other
            response.id = UUID().uuidString
            response.headers = other.headers.map { NetHeader(name: $0.name, value: $0.value) }
            response.name = other.name.isEmpty ? "" : tr("%@ (copia)", other.name)
        } else {
            response.headers = [NetHeader(name: "Content-Type", value: "application/json")]
        }
        if let store {
            try? FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
            let target = store.appendingPathComponent("\(response.id).body")
            if let other, let source = bodyFile(of: other), FileManager.default.fileExists(atPath: source.path) { try? FileManager.default.copyItem(at: source, to: target) }
            else { try? Data(body.utf8).write(to: target) }
        }
        return response
    }

    private func add(_ mock: NetMock) {
        mocks.append(mock)
        // In a scenario, a new mock is part of it.
        if let position = scenarios.firstIndex(where: { $0.id == scenario }) {
            scenarios[position].mocks.append(mock.id)
            scenarios[position].picks[mock.id] = mock.chosen
        }
        saveMocks()
        mockSelection = mock.id
        showingMocks = true
    }

    func update(_ mock: NetMock) {
        guard let position = mocks.firstIndex(where: { $0.id == mock.id }), mocks[position] != mock else { return }
        // Answers taken out of the route take their bodies with them.
        for gone in mocks[position].responses where !mock.responses.contains(where: { $0.id == gone.id }) {
            if let file = bodyFile(of: gone) { try? FileManager.default.removeItem(at: file) }
        }
        mocks[position] = mock
        remember()
        saveMocks()
    }

    /// The scenario in use is how the mocks are now: turning one on or off, or changing the answer it gives,
    /// changes the scenario.
    private func remember() {
        guard let index = scenarios.firstIndex(where: { $0.id == scenario }) else { return }
        scenarios[index].mocks = mocks.filter(\.enabled).map(\.id)
        scenarios[index].picks = Dictionary(uniqueKeysWithValues: mocks.map { ($0.id, $0.chosen) })
    }

    func writeBody(_ data: Data, of response: NetResponse) {
        guard let file = bodyFile(of: response) else { return }
        try? data.write(to: file, options: .atomic)
        // The agent reads the file when it answers; nothing else to tell it.
    }

    func delete(_ mock: NetMock) {
        for response in mock.responses { if let file = bodyFile(of: response) { try? FileManager.default.removeItem(at: file) } }
        mocks.removeAll { $0.id == mock.id }
        for index in scenarios.indices { scenarios[index].mocks.removeAll { $0 == mock.id }; scenarios[index].picks[mock.id] = nil }
        if mockSelection == mock.id { mockSelection = mocks.first?.id }
        saveMocks()
    }

    // MARK: Scenarios

    /// Chooses a scenario: its mocks go on, the rest off, and each gives the answer the scenario remembers.
    /// Nil leaves the mocks as they are, to be set by hand.
    func choose(scenario id: NetScenario.ID?) {
        scenario = id
        if let chosen = scenarios.first(where: { $0.id == id }) {
            for index in mocks.indices {
                mocks[index].enabled = chosen.mocks.contains(mocks[index].id)
                if let pick = chosen.picks[mocks[index].id], mocks[index].responses.contains(where: { $0.id == pick }) { mocks[index].chosen = pick }
            }
            panel.say(tr("Escenario: %@", chosen.name))
        }
        saveMocks()
    }

    /// Keeps how the mocks are now as a scenario with a name, and chooses it.
    func saveScenario(named raw: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let made = NetScenario(name: name, mocks: mocks.filter(\.enabled).map(\.id), picks: Dictionary(uniqueKeysWithValues: mocks.map { ($0.id, $0.chosen) }))
        scenarios.append(made)
        scenario = made.id
        saveMocks()
        panel.say(tr("Escenario guardado: %@", name))
    }

    func deleteScenario(_ id: NetScenario.ID) {
        scenarios.removeAll { $0.id == id }
        if scenario == id { scenario = nil }
        saveMocks()
    }

    private func saveMocks() {
        guard let store else { return }
        try? FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(mocks) { try? data.write(to: store.appendingPathComponent("mocks.json"), options: .atomic) }
        let file = store.appendingPathComponent("scenarios.json")
        if scenarios.isEmpty { try? FileManager.default.removeItem(at: file) }
        else if let data = try? JSONEncoder().encode(ScenarioFile(active: scenario, scenarios: scenarios)) { try? data.write(to: file, options: .atomic) }
        publishMocks()
    }

    /// Hands the enabled mocks to the agent, in the order they are to be tried, each with its answers and the
    /// way one is picked. It notices the change on the app's next request.
    private func publishMocks() {
        guard let folder else { return }
        let list: [[String: Any]] = ordered(mocks.filter(\.enabled)).map { mock in
            let answers: [[String: Any]] = mock.responses.map { response in
                var headers: [String: String] = [:]
                for header in response.headers where !header.name.isEmpty { headers[header.name] = header.value }
                return ["status": response.status, "headers": headers, "body": bodyFile(of: response)?.path ?? "", "delay": response.delay,
                        "whenIn": response.hasRule ? response.whenIn : "", "whenContains": response.whenContains, "fault": response.fault]
            }
            return ["id": mock.id, "method": mock.method, "url": mock.url, "mode": mock.mode, "responses": answers,
                    "default": mock.responses.firstIndex { $0.id == mock.chosen } ?? 0]
        }
        if let data = try? JSONSerialization.data(withJSONObject: list) {
            try? data.write(to: folder.appendingPathComponent("mocks.json"), options: .atomic)
        }
    }

    // MARK: Sharing a request

    func curl(_ entry: NetEntry) -> String {
        var lines = ["curl -X \(entry.method) '\(entry.url)'"]
        for header in entry.requestHeaders { lines.append("  -H '\(header.name): \(header.value.replacingOccurrences(of: "'", with: "'\\''"))'") }
        if let body = entry.requestBody, let data = try? Data(contentsOf: body), let text = String(data: data, encoding: .utf8) {
            lines.append("  --data-binary '\(text.replacingOccurrences(of: "'", with: "'\\''"))'")
        }
        return lines.joined(separator: " \\\n")
    }
}

// MARK: - Window

final class NetworkWindow: NSObject, NSWindowDelegate {
    static let shared = NetworkWindow()
    private var window: NSWindow?
    private weak var panel: PanelModel?

    func toggle(_ panel: PanelModel) {
        if let window, window.isVisible {
            window.close()
        } else {
            show(panel)
        }
    }

    func show(_ panel: PanelModel) {
        self.panel = panel
        panel.network.loadMocksIfNeeded()
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 700),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Red"
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 820, height: 480)
            window.backgroundColor = NSColor(red: 0.11, green: 0.11, blue: 0.125, alpha: 1)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = NSHostingView(rootView: NetworkView(model: panel.network, panel: panel))
            window.delegate = self
            window.setFrameAutosaveName("saguru.network")
            if window.frame.origin == .zero { window.center() }
            self.window = window
            Self.installEditMenu()
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        panel.networkOpen = true
    }

    func windowWillClose(_ notification: Notification) {
        panel?.networkOpen = false
    }

    /// Saguru has no menu bar of its own; without an Edit menu, ⌘C, ⌘V and ⌘A do nothing in a window.
    static func installEditMenu() {
        guard NSApp.mainMenu == nil else { return }
        let main = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        appItem.submenu?.addItem(withTitle: tr("Salir de Saguru"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(appItem)
        let editItem = NSMenuItem()
        let edit = NSMenu(title: tr("Edición"))
        edit.addItem(withTitle: tr("Deshacer"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: tr("Rehacer"), action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: tr("Cortar"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: tr("Copiar"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: tr("Pegar"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: tr("Seleccionar todo"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }
}

// MARK: - Views

private let surface = Color(red: 0.11, green: 0.11, blue: 0.125)
private let raised = Color(red: 0.15, green: 0.15, blue: 0.17)
private let hairline = Color.white.opacity(0.09)

struct NetworkView: View {
    @ObservedObject var model: NetworkModel
    @ObservedObject var panel: PanelModel
    /// Inside the docked panel rather than in a window of its own.
    var embedded = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(hairline).frame(height: 1)
            if model.showingMocks {
                MocksView(model: model)
            } else if !model.isWatching && model.entries.isEmpty {
                welcome
            } else {
                VSplitView {
                    VStack(spacing: 0) {
                        filters
                        RequestTable(model: model)
                    }
                    .frame(minHeight: 150, idealHeight: 250)
                    Group {
                        if let entry = model.selected {
                            EntryDetail(model: model, entry: entry)
                        } else {
                            Text("Elige una petición para ver su detalle").foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(minHeight: 260, idealHeight: 430)
                    .background(surface)
                }
            }
        }
        .background(surface)
        .tint(Color(nsColor: .systemBlue))
        .environment(\.colorScheme, .dark)
        .onChange(of: panel.appID) { _, _ in model.loadMocksIfNeeded() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            AppBadge(app: panel.app, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(panel.app?.name ?? tr("Elige una app en el riel")).font(.headline)
                HStack(spacing: 5) {
                    Circle().fill(model.isWatching ? Color(nsColor: .systemGreen) : Color.secondary.opacity(0.6)).frame(width: 7, height: 7)
                    Text(model.isWatching ? tr("Capturando · %@ peticiones", "\(model.entries.count)") : tr("Sin capturar"))
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Segments(options: [(false, tr("Peticiones")), (true, model.mocks.isEmpty ? "Mocks" : tr("Mocks (%@)", "\(model.mocks.count)"))], selection: $model.showingMocks)
            Spacer()
            if embedded {
                IconButton(symbol: "macwindow", help: "Abrir en una ventana aparte") { NetworkWindow.shared.show(panel); panel.openTool = nil }
            }
            if model.isWatching {
                Button("Limpiar") { model.clear() }.buttonStyle(SoftButtonStyle())
                Button("Relanzar") { model.relaunch() }.buttonStyle(SoftButtonStyle())
                    .help("Vuelve a lanzar la app y captura desde su arranque")
            } else {
                Button("Capturar") { model.start() }
                    .buttonStyle(SoftButtonStyle(strong: true))
                    .disabled(panel.app == nil)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, embedded ? 12 : 30)
        .padding(.bottom, 12)
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(systemName: "network").font(.system(size: 34, weight: .light)).foregroundStyle(.secondary)
            Text("Mira lo que tu app le pide a la red").font(.title2.weight(.semibold))
            Text("Saguru relanza la app y captura cada petición: URL, tiempo, cabeceras, cuerpo y respuesta.\nSin proxy ni certificados. Si la lanzas desde Xcode, vuelve a pulsar Capturar.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).lineSpacing(3)
            Button(tr("Capturar %@", "\(panel.app?.name ?? "")")) { model.start() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(panel.app == nil)
                .padding(.top, 4)
            if let problem = model.problem {
                Text(tr(problem)).font(.callout).foregroundStyle(Color(nsColor: .systemOrange)).multilineTextAlignment(.center)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var filters: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Filtrar por URL o método", text: $model.search).textFieldStyle(.plain)
                if !model.search.isEmpty {
                    Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .frame(maxWidth: 380)
            HStack(spacing: 4) {
                ForEach(NetworkModel.StatusFilter.allCases, id: \.self) { filter in
                    Button { model.statusFilter = filter } label: {
                        Text(tr(filter.rawValue)).font(.callout.weight(.medium))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .foregroundStyle(model.statusFilter == filter ? Color.white : Color.secondary)
                            .background(model.statusFilter == filter ? Color(nsColor: .systemBlue).opacity(0.85) : raised,
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
            if let problem = model.problem {
                Text(tr(problem)).font(.callout).foregroundStyle(Color(nsColor: .systemOrange)).lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

private struct RequestTable: View {
    @ObservedObject var model: NetworkModel

    var body: some View {
        Table(model.filtered, selection: $model.selection) {
            TableColumn("Estado") { entry in
                HStack(spacing: 6) {
                    Circle().fill(NetFormat.color(status: entry.status, error: entry.error)).frame(width: 7, height: 7)
                    Text(entry.error != nil && entry.status == nil ? "Error" : entry.status.map(String.init) ?? "…")
                        .monospacedDigit()
                    if entry.mocked {
                        Text("mock").font(.caption2.weight(.bold)).padding(.horizontal, 5).padding(.vertical, 1)
                            .foregroundStyle(.white)
                            .background(Color(nsColor: .systemPurple), in: Capsule())
                    }
                }
            }
            .width(min: 70, ideal: 96, max: 130)
            TableColumn("Método") { entry in
                Text(tr(entry.method)).font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(entry.method == "GET" ? Color(nsColor: .systemBlue) : Color(nsColor: .systemOrange))
            }
            .width(min: 50, ideal: 64, max: 80)
            TableColumn("Servidor") { entry in Text(tr(entry.host)).lineLimit(1).foregroundStyle(.secondary) }
                .width(min: 80, ideal: 120)
            TableColumn("Ruta") { entry in
                Text(entry.path + (entry.parts?.query.map { "?\($0)" } ?? "")).lineLimit(1).truncationMode(.middle)
            }
            .width(min: 120, ideal: 170)
            TableColumn("Tipo") { entry in Text(tr(entry.kind)).foregroundStyle(.secondary) }
                .width(min: 50, ideal: 62, max: 100)
            TableColumn("Tamaño") { entry in
                Text(entry.finished ? NetFormat.size(entry.responseSize) : "").monospacedDigit().foregroundStyle(.secondary)
            }
            .width(min: 56, ideal: 66, max: 100)
            TableColumn("Tiempo") { entry in
                Text(NetFormat.duration(entry.duration)).monospacedDigit()
                    .foregroundStyle((entry.duration ?? 0) > 1 ? Color(nsColor: .systemOrange) : Color.secondary)
            }
            .width(min: 56, ideal: 66, max: 100)
        }
        .scrollContentBackground(.hidden)
        .background(surface)
        .contextMenu(forSelectionType: NetEntry.ID.self) { ids in
            if let entry = model.entries.first(where: { ids.contains($0.id) }) {
                Button("Copiar URL") { copy(entry.url) }
                Button("Copiar como cURL") { copy(model.curl(entry)) }
                Divider()
                Button(model.mock(for: entry) == nil ? "Crear mock" : tr("Editar mock")) { model.createMock(from: entry) }
                    .disabled(!entry.finished)
            }
        }
    }
}

private func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

/// Everything about one request: the line that sums it up, and request and response side by side.
private struct EntryDetail: View {
    @ObservedObject var model: NetworkModel
    let entry: NetEntry
    @State private var requestTab = "Cabeceras"
    @State private var responseTab = "Cuerpo"

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(tr(entry.method)).font(.system(.callout, design: .monospaced).weight(.bold))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(raised, in: RoundedRectangle(cornerRadius: 5))
                if let status = entry.status {
                    Text("\(status)").font(.callout.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .foregroundStyle(.white)
                        .background(NetFormat.color(status: status, error: nil).opacity(0.85), in: RoundedRectangle(cornerRadius: 5))
                }
                (Text((entry.parts?.scheme ?? "https") + "://").foregroundStyle(.secondary)
                    + Text(tr(entry.host)).foregroundStyle(Color(nsColor: Highlight.key))
                    + Text(tr(entry.path)).foregroundStyle(.primary)
                    + Text(entry.parts?.percentEncodedQuery.map { "?\($0)" } ?? "").foregroundStyle(Color(nsColor: Highlight.string)))
                    .font(.system(.callout, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
                Spacer(minLength: 8)
                Text(tr(summary)).font(.callout).foregroundStyle(.secondary).fixedSize()
                Button("Copiar cURL") { copy(model.curl(entry)); model.panel.say("cURL copiado") }
                Button(model.mock(for: entry) == nil ? "Crear mock" : tr("Editar mock")) { model.createMock(from: entry) }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!entry.finished)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            Rectangle().fill(hairline).frame(height: 1)
            HSplitView {
                side(title: tr("Petición"), tabs: ["Cabeceras", "Query", "Cuerpo", "Raw"], tab: $requestTab) {
                    switch requestTab {
                    case "Raw": RawView(entry: entry, request: true)
                    case "Query": HeaderList(headers: entry.query, empty: tr("La URL no lleva parámetros"))
                    case "Cuerpo": BodyView(file: entry.requestBody, mime: contentType(entry.requestHeaders), size: entry.requestSize,
                                            empty: tr("La petición no lleva cuerpo"))
                    default: HeaderList(headers: entry.requestHeaders, empty: tr("La app no añadió cabeceras"))
                    }
                }
                side(title: entry.mocked ? "Respuesta · mock" : tr("Respuesta"), tabs: ["Cabeceras", "Cuerpo", "Raw"], tab: $responseTab) {
                    if let error = entry.error, entry.status == nil {
                        VStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle").font(.title).foregroundStyle(Color(nsColor: .systemRed))
                            Text(tr(error)).multilineTextAlignment(.center).textSelection(.enabled)
                        }
                        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if !entry.finished {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if responseTab == "Raw" {
                        RawView(entry: entry, request: false)
                    } else if responseTab == "Cabeceras" {
                        HeaderList(headers: entry.responseHeaders, empty: tr("Sin cabeceras"))
                    } else {
                        BodyView(file: entry.responseBody, mime: entry.mime, size: entry.responseSize, empty: tr("La respuesta llegó sin cuerpo"))
                    }
                }
            }
        }
    }

    private var summary: String {
        guard entry.finished else { return "En curso…" }
        return "\(NetFormat.duration(entry.duration)) · \(NetFormat.size(entry.responseSize))"
    }

    private func contentType(_ headers: [NetHeader]) -> String {
        headers.first { $0.name.lowercased() == "content-type" }?.value ?? ""
    }

    private func side<Content: View>(title: String, tabs: [String], tab: Binding<String>, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(tr(title)).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                Spacer(minLength: 6)
                Picker("", selection: tab) { ForEach(tabs, id: \.self) { Text(tr($0)).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 260)
    }
}

private struct HeaderList: View {
    let headers: [NetHeader]
    let empty: String

    var body: some View {
        if headers.isEmpty {
            Text(tr(empty)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 7) {
                    ForEach(headers) { header in
                        GridRow {
                            Text(tr(header.name)).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                                .gridColumnAlignment(.trailing)
                            Text(tr(header.value)).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.bottom, 12)
            }
        }
    }
}

/// What a body turned out to be, so each kind is shown the way it is best read.
enum BodyContent {
    case image(NSImage)
    case text(String, json: Bool)
    case binary(preview: String)

    static let textLimit = 400_000

    /// Indents valid JSON without parsing it into objects, so keys keep the order the server sent
    /// and numbers keep their exact spelling.
    static func prettyJSON(_ source: String) -> String {
        var out = "", depth = 0, inString = false, escaped = false
        let characters = Array(source)
        func newline() { out += "\n" + String(repeating: "  ", count: depth) }
        for (position, character) in characters.enumerated() {
            if inString {
                out.append(character)
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" { inString = false }
                continue
            }
            switch character {
            case "\"": inString = true; out.append(character)
            case "{", "[":
                out.append(character)
                // Empty objects and lists stay on one line.
                let next = characters[(position + 1)...].first { !$0.isWhitespace }
                if next != "}" && next != "]" { depth += 1; newline() }
            case "}", "]":
                let previous = out.last
                if previous != "{" && previous != "[" { depth = max(depth - 1, 0); newline() }
                out.append(character)
            case ",": out.append(character); newline()
            case ":": out += ": "
            case let space where space.isWhitespace: break
            default: out.append(character)
            }
        }
        return out
    }

    static func read(_ data: Data, mime: String) -> BodyContent {
        let type = mime.lowercased()
        if type.hasPrefix("image/") || data.starts(with: [0x89, 0x50, 0x4E, 0x47]) || data.starts(with: [0xFF, 0xD8, 0xFF]) || data.starts(with: [0x47, 0x49, 0x46]),
           let image = NSImage(data: data), image.size.width > 0 {
            return .image(image)
        }
        let looksBinary = data.prefix(2048).contains(0)
        if !looksBinary, let text = String(data: data.prefix(textLimit), encoding: .utf8) ?? (data.count > textLimit ? String(decoding: data.prefix(textLimit), as: UTF8.self) : nil) {
            if data.count <= textLimit, let first = text.first(where: { !$0.isWhitespace }), first == "{" || first == "[",
               (try? JSONSerialization.jsonObject(with: data)) != nil {
                return .text(prettyJSON(text), json: true)
            }
            return .text(text, json: false)
        }
        // The first bytes, the way a hex viewer shows them.
        let rows = stride(from: 0, to: min(data.count, 256), by: 16).map { start -> String in
            let slice = data[data.startIndex + start..<data.startIndex + min(start + 16, data.count)]
            let hex = slice.map { String(format: "%02x", $0) }.joined(separator: " ")
            let ascii = String(slice.map { (32..<127).contains($0) ? Character(UnicodeScalar($0)) : "." })
            return String(format: "%04x  ", start) + hex.padding(toLength: 48, withPad: " ", startingAt: 0) + " " + ascii
        }
        return .binary(preview: rows.joined(separator: "\n"))
    }
}

private struct BodyView: View {
    let file: URL?
    let mime: String
    let size: Int
    let empty: String
    @State private var content: BodyContent?
    @State private var stored = 0
    @State private var filter = ""

    var body: some View {
        Group {
            if file == nil {
                Text(tr(empty)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let content {
                VStack(spacing: 0) {
                    switch content {
                    case .image(let image):
                        ZStack {
                            Checkerboard()
                            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                                .frame(maxWidth: image.size.width, maxHeight: image.size.height)
                                .padding(12)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .text(let text, let json):
                        CodeView(text: text, language: json ? .json : .plain, filter: filter)
                    case .binary(let preview):
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Contenido binario: no se puede leer como texto", systemImage: "doc.zipper").foregroundStyle(.secondary)
                            ScrollView([.vertical, .horizontal]) {
                                Text(tr(preview)).font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled)
                            }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    Rectangle().fill(hairline).frame(height: 1)
                    HStack(spacing: 10) {
                        Text(caption(content)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        if case .text(let text, _) = content {
                            LineFilter(text: $filter)
                            Button("Copiar") { copy(text) }
                        }
                        Button("Guardar…") { save() }
                    }
                    .controlSize(.small)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                }
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: file) {
            content = nil
            guard let file else { return }
            let mime = mime
            let loaded = await Task.detached { () -> (BodyContent, Int)? in
                guard let data = try? Data(contentsOf: file) else { return nil }
                return (BodyContent.read(data, mime: mime), data.count)
            }.value
            content = loaded?.0 ?? .binary(preview: tr("No se pudo leer el archivo"))
            stored = loaded?.1 ?? 0
        }
    }

    private func caption(_ content: BodyContent) -> String {
        var pieces = [NetFormat.size(size)]
        if !mime.isEmpty { pieces.append(mime) }
        switch content {
        case .image(let image):
            let pixels = image.representations.first.map { "\($0.pixelsWide) × \($0.pixelsHigh) px" } ?? ""
            if !pixels.isEmpty { pieces.append(pixels) }
        case .text(_, let json):
            if json { pieces.append("JSON con formato") }
        case .binary: break
        }
        if stored < size { pieces.append(tr("guardados los primeros %@", "\(NetFormat.size(stored))")) }
        return pieces.joined(separator: " · ")
    }

    private func save() {
        guard let file else { return }
        let panel = NSSavePanel()
        let type = UTType(mimeType: mime.components(separatedBy: ";").first ?? "")
        panel.nameFieldStringValue = "respuesta." + (type?.preferredFilenameExtension ?? "bin")
        if panel.runModal() == .OK, let target = panel.url {
            try? FileManager.default.removeItem(at: target)
            try? FileManager.default.copyItem(at: file, to: target)
        }
    }
}

/// The small field that narrows a body down to the lines containing a text.
private struct LineFilter: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "line.3.horizontal.decrease").foregroundStyle(.secondary)
            TextField("Filtrar líneas", text: $text).textFieldStyle(.plain).frame(width: 120)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
            }
        }
        .font(.callout)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(raised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// The request or the response as one text, the way it goes over the wire.
private struct RawView: View {
    let entry: NetEntry
    let request: Bool
    @State private var text = ""
    @State private var filter = ""

    var body: some View {
        VStack(spacing: 0) {
            CodeView(text: text, language: .http, filter: filter)
            Rectangle().fill(hairline).frame(height: 1)
            HStack(spacing: 10) {
                Spacer()
                LineFilter(text: $filter)
                Button("Copiar") { copy(text) }
            }
            .controlSize(.small)
            .padding(.horizontal, 14).padding(.vertical, 6)
        }
        .task(id: entry) {
            let entry = entry, request = request
            text = await Task.detached { entry.raw(request: request) }.value
        }
    }
}

/// Behind images, so transparent ones can be told from white ones.
private struct Checkerboard: View {
    var body: some View {
        Canvas { context, size in
            let side: CGFloat = 10
            for row in 0...Int(size.height / side) {
                for column in 0...Int(size.width / side) where (row + column).isMultiple(of: 2) {
                    context.fill(Path(CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side)),
                                 with: .color(.white.opacity(0.045)))
                }
            }
        }
    }
}

// MARK: - Mocks

private struct MocksView: View {
    @ObservedObject var model: NetworkModel

    var body: some View {
        VStack(spacing: 0) {
            bar
            Rectangle().fill(hairline).frame(height: 1)
            if model.mocks.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 30, weight: .light)).foregroundStyle(.secondary)
                    Text("Aún no hay mocks").font(.title2.weight(.semibold))
                    Text("Elige una petición capturada y pulsa «Crear mock», o escribe uno desde cero.\nLa app recibirá esa respuesta sin pasar por la red.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).lineSpacing(3)
                    Button("Nuevo mock") { model.createMock() }.buttonStyle(SoftButtonStyle(strong: true))
                }
                .padding(40).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(model.mocks) { mock in MockRow(model: model, mock: mock) }
                        }
                        .padding(10)
                    }
                    .frame(minWidth: 240, idealWidth: 300, maxWidth: 420)
                    Group {
                        if let mock = model.mocks.first(where: { $0.id == model.mockSelection }) {
                            MockEditor(model: model, mock: mock).id(mock.id)
                        } else {
                            Text("Elige un mock para editarlo").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(minWidth: 420)
                }
            }
        }
    }

    /// The scenario in use and the way to another, and a new mock.
    private var bar: some View {
        HStack(spacing: 10) {
            Text("Escenario").font(.callout).foregroundStyle(.secondary)
            MenuPlate(title: model.scenarios.first { $0.id == model.scenario }?.name ?? tr("Ninguno")) {
                var entries = [MenuEntry(title: tr("Ninguno: cada mock a mano"), checked: model.scenario == nil) { model.choose(scenario: nil) }]
                if !model.scenarios.isEmpty { entries.append(.divider) }
                for scenario in model.scenarios {
                    entries.append(MenuEntry(title: "\(scenario.name) · \(scenario.mocks.count)", checked: scenario.id == model.scenario) { model.choose(scenario: scenario.id) })
                }
                entries.append(.divider)
                entries.append(MenuEntry(title: tr("Guardar cómo están los mocks como escenario…"), enabled: !model.mocks.isEmpty) { nameScenario() })
                if let current = model.scenarios.first(where: { $0.id == model.scenario }) {
                    entries.append(MenuEntry(title: tr("Eliminar el escenario «%@»", current.name)) { model.deleteScenario(current.id) })
                }
                return entries
            }
            .help("Un escenario recuerda qué mocks están activos y qué respuesta da cada uno: al elegirlo, todo vuelve a quedar así")
            Text(tr("%@ de %@ activos", "\(model.mocks.filter(\.enabled).count)", "\(model.mocks.count)")).font(.callout).foregroundStyle(.secondary)
            Spacer()
            Button { model.createMock() } label: { Label("Nuevo mock", systemImage: "plus") }.buttonStyle(SoftButtonStyle())
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
    }

    private func nameScenario() {
        let alert = NSAlert()
        alert.messageText = tr("Nuevo escenario")
        alert.informativeText = tr("Guarda con un nombre los mocks que están activos ahora. Al elegirlo después, se activan esos y se apagan los demás.")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = tr("Por ejemplo: sin saldo")
        alert.accessoryView = field
        alert.addButton(withTitle: tr("Guardar"))
        alert.addButton(withTitle: tr("Cancelar"))
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { model.saveScenario(named: field.stringValue) }
    }
}

// MARK: Controls of the mocks' own

// The system's small buttons and pop-ups are grey bezels made for a light window; on this dark panel they look
// like parts of another app. These are the same few things drawn the way the rest of the panel is.

/// A quiet button: a soft plate that lights up under the pointer. `strong` is for the one that matters most.
private struct SoftButtonStyle: ButtonStyle {
    var strong = false
    var danger = false

    func makeBody(configuration: Configuration) -> some View { Plate(configuration: configuration, strong: strong, danger: danger) }

    private struct Plate: View {
        let configuration: Configuration
        let strong: Bool
        let danger: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.callout)
                .foregroundStyle(danger ? AnyShapeStyle(Color(nsColor: .systemRed)) : AnyShapeStyle(.white.opacity(strong ? 1 : 0.88)))
                .padding(.horizontal, 10).frame(height: 24)
                .background(strong ? AnyShapeStyle(Color(nsColor: .systemBlue).opacity(configuration.isPressed ? 0.7 : (hovering ? 1 : 0.85)))
                            : AnyShapeStyle(Color.white.opacity(configuration.isPressed ? 0.2 : (hovering ? 0.14 : 0.08))),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// A button that is only its symbol.
private struct IconButton: View {
    let symbol: String
    let help: String
    var danger = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                .foregroundStyle(danger && hovering ? AnyShapeStyle(Color(nsColor: .systemRed)) : AnyShapeStyle(.white.opacity(hovering ? 1 : 0.7)))
                .frame(width: 26, height: 24)
                .background(.white.opacity(hovering ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(tr(help))
        .accessibilityLabel(tr(help))
    }
}

/// One line of a menu opened by `MenuPlate`.
private struct MenuEntry {
    var title = ""
    var checked = false
    var enabled = true
    var action: (() -> Void)?
    /// A line between groups.
    static let divider = MenuEntry()
}

/// Runs a menu line's action: a menu item needs an object to call.
private final class MenuRunner: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func run() { action() }
}

/// A plate that opens a menu. A SwiftUI menu draws its own label its way (its tint, its arrow first), so this
/// is a button drawn like the rest of the panel that opens a menu of the system's under itself.
private struct MenuPlate: View {
    let title: String
    var color: Color?
    var mono = false
    let entries: () -> [MenuEntry]
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 5) {
                Text(title).font(mono ? .system(.callout, design: .monospaced).weight(.bold) : .callout).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).opacity(0.7)
            }
            .foregroundStyle(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.white.opacity(0.88)))
            .padding(.horizontal, 9).frame(height: 24)
            .background(.white.opacity(hovering ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hovering = $0 }
        .accessibilityAddTraits(.isButton)
    }

    private func open() {
        guard let event = NSApp.currentEvent, let view = event.window?.contentView else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        for entry in entries() {
            guard let action = entry.action else { menu.addItem(.separator()); continue }
            let runner = MenuRunner(action)
            let item = NSMenuItem(title: entry.title, action: #selector(MenuRunner.run), keyEquivalent: "")
            item.target = runner
            // The item keeps its runner alive for as long as the menu is up.
            item.representedObject = runner
            item.state = entry.checked ? .on : .off
            item.isEnabled = entry.enabled
            menu.addItem(item)
        }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
}

/// Choosing one of a few: what is chosen, on a soft plate, and the rest in a menu.
private struct Choice<Value: Hashable>: View {
    let options: [(value: Value, name: String)]
    @Binding var selection: Value
    var color: Color?
    var mono = false

    var body: some View {
        MenuPlate(title: options.first { $0.value == selection }?.name ?? "", color: color, mono: mono) {
            options.map { option in MenuEntry(title: option.name, checked: option.value == selection) { selection = option.value } }
        }
    }
}

/// A few choices side by side, the chosen one lit: for when all of them are worth seeing at once.
private struct Segments<Value: Hashable>: View {
    let options: [(value: Value, name: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let on = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.name).font(.callout).lineLimit(1)
                        .foregroundStyle(.white.opacity(on ? 1 : 0.65))
                        .padding(.horizontal, 10).frame(height: 22)
                        .background(on ? Color(nsColor: .systemBlue).opacity(0.75) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .fixedSize()
    }
}

/// Tabs as words with a line under the one in use.
private struct TabStrip<Value: Hashable>: View {
    let tabs: [(value: Value, name: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 18) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { _, tab in
                let on = tab.value == selection
                Button { selection = tab.value } label: {
                    Text(tab.name).font(.callout.weight(on ? .semibold : .regular)).lineLimit(1)
                        .foregroundStyle(.white.opacity(on ? 1 : 0.6))
                        .padding(.bottom, 6)
                        .overlay(alignment: .bottom) { Rectangle().fill(on ? Color(nsColor: .systemBlue) : .clear).frame(height: 2) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
            Spacer(minLength: 0)
        }
    }
}

/// Each method has its colour, so a list of routes is read at a glance.
private func methodColor(_ method: String) -> Color {
    switch method {
    case "GET": return Color(nsColor: .systemBlue)
    case "POST": return Color(nsColor: .systemGreen)
    case "PUT": return Color(nsColor: .systemOrange)
    case "PATCH": return Color(nsColor: .systemYellow)
    case "DELETE": return Color(nsColor: .systemRed)
    default: return Color(nsColor: .systemGray)
    }
}

private func methodName(_ method: String) -> String { method == "ANY" ? tr("Cualquiera") : method }

/// A route in the list: where it is, what it is for, and the answer it gives now.
private struct MockRow: View {
    @ObservedObject var model: NetworkModel
    let mock: NetMock

    var body: some View {
        let chosen = model.mockSelection == mock.id
        let parts = URLComponents(string: mock.url)
        let path = (parts?.path).flatMap { $0.isEmpty ? nil : $0 } ?? (mock.url.hasPrefix("/") ? mock.url : "/")
        let answer = mock.main
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { mock.enabled }, set: { on in var copy = mock; copy.enabled = on; model.update(copy) }))
                .toggleStyle(.switch).controlSize(.mini).labelsHidden()
            VStack(alignment: .leading, spacing: 2) {
                Text(path).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 6) {
                    Text(methodName(mock.method)).font(.system(.caption, design: .monospaced).weight(.bold)).foregroundStyle(methodColor(mock.method))
                    Text(mock.note.isEmpty ? (parts?.host ?? tr("cualquier servidor")) : mock.note)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                if answer.fault.isEmpty {
                    Text("\(answer.status)").font(.callout.weight(.semibold).monospacedDigit())
                        .foregroundStyle(NetFormat.color(status: answer.status, error: nil))
                } else {
                    Image(systemName: "wifi.exclamationmark").foregroundStyle(Color(nsColor: .systemRed))
                }
                if mock.responses.count > 1 {
                    Text(tr("%@ respuestas", "\(mock.responses.count)")).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .opacity(mock.enabled ? 1 : 0.55)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(chosen ? Color(nsColor: .systemBlue).opacity(0.28) : raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { model.mockSelection = mock.id }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.mockSelection = mock.id }
    }
}

/// A route and its answers. The route is at the top (method, address, what it is for); under it every answer
/// it can give is in sight, and the one chosen is edited below, each kind of thing in a tab of its own.
private struct MockEditor: View {
    enum Tab: String { case body, headers, rules, settings }

    @ObservedObject var model: NetworkModel
    @State var mock: NetMock
    /// The answer being edited.
    @State private var shown = ""
    @State private var tab = Tab.body
    @State private var bodyText = ""
    /// Bodies that are not text (an image, a file) stay as a file.
    @State private var binary: BodyContent?
    @State private var bodySize = 0
    @State private var loaded = false

    private var response: NetResponse { mock.responses.first { $0.id == shown } ?? mock.main }

    private func edit(_ change: (inout NetResponse) -> Void) {
        guard let index = mock.responses.firstIndex(where: { $0.id == response.id }) else { return }
        change(&mock.responses[index])
    }

    private func field<Value>(_ path: WritableKeyPath<NetResponse, Value>) -> Binding<Value> {
        Binding(get: { response[keyPath: path] }, set: { value in edit { $0[keyPath: path] = value } })
    }

    var body: some View {
        VStack(spacing: 0) {
            route
            Rectangle().fill(hairline).frame(height: 1)
            answers
            TabStrip(tabs: [(Tab.body, tr("Cuerpo")),
                            (Tab.headers, response.headers.isEmpty ? tr("Cabeceras") : tr("Cabeceras · %@", "\(response.headers.count)")),
                            (Tab.rules, response.hasRule ? tr("Regla · 1") : tr("Regla")),
                            (Tab.settings, tr("Ajustes"))], selection: $tab)
                .padding(.horizontal, 14).padding(.top, 2)
            Rectangle().fill(hairline).frame(height: 1)
            Group {
                switch tab {
                case .body: bodyTab
                case .headers: headersTab
                case .rules: rulesTab
                case .settings: settingsTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear { shown = mock.chosen; load() }
        .onChange(of: shown) { _, _ in load() }
        .onChange(of: bodyText) { _, changed in
            guard loaded, binary == nil else { return }
            model.writeBody(Data(changed.utf8), of: response)
        }
        .onChange(of: mock) { _, changed in model.update(changed) }
    }

    // MARK: The route

    private var route: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Choice(options: NetMock.methods.map { ($0, methodName($0)) }, selection: $mock.method, color: methodColor(mock.method), mono: true)
                    .help("El método al que contesta. «Cualquiera» contesta a todos")
                TextField("https://api.example.com/users/:id", text: $mock.url)
                    .textFieldStyle(.plain).font(.system(.callout, design: .monospaced))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
                    .background(raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .help("La dirección sin la query. «*» vale por cualquier cosa y «:nombre» por un tramo de la ruta; si empieza por «/», vale para cualquier servidor")
            }
            TextField("Para qué sirve esta ruta (opcional)", text: $mock.note)
                .textFieldStyle(.plain).font(.callout).foregroundStyle(.secondary)
                .padding(.horizontal, 8).padding(.vertical, 3)
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 6)
    }

    // MARK: Its answers

    /// Every answer of the route, in sight: the one being edited is marked, and so is the one the route gives.
    private var answers: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(mock.responses) { answer in
                        let editing = answer.id == response.id
                        Button { shown = answer.id } label: {
                            HStack(spacing: 5) {
                                if answer.id == mock.chosen, mock.responses.count > 1, mock.mode.isEmpty {
                                    Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(Color(nsColor: .systemGreen))
                                        .help("La respuesta que da la ruta cuando ninguna regla coincide")
                                }
                                Text(answer.title).lineLimit(1)
                                if answer.hasRule { Image(systemName: "line.3.horizontal.decrease").font(.caption2).foregroundStyle(.secondary).help("Tiene una regla") }
                            }
                            .font(.callout)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(editing ? Color(nsColor: .systemBlue).opacity(0.3) : raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(editing ? Color(nsColor: .systemBlue).opacity(0.7) : .clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    IconButton(symbol: "plus", help: "Otra respuesta para esta ruta") { add(model.newResponse()) }
                }
            }
            if mock.responses.count > 1 {
                HStack(spacing: 8) {
                    if !mock.mode.isEmpty {
                        Text(mock.mode == "sequence" ? "Se dan una tras otra, en este orden" : "Se da una al azar en cada petición").foregroundStyle(.secondary)
                    } else if response.id == mock.chosen {
                        Text("Esta es la que da la ruta").foregroundStyle(.secondary)
                    } else {
                        Button("Que la ruta dé esta") { mock.chosen = response.id }.buttonStyle(SoftButtonStyle())
                            .help("La respuesta de la ruta cuando ninguna regla de otra coincide. Un escenario recuerda cuál es")
                    }
                    Spacer(minLength: 4)
                    IconButton(symbol: "plus.square.on.square", help: "Duplicar esta respuesta") { add(model.newResponse(like: response)) }
                    IconButton(symbol: "trash", help: "Eliminar esta respuesta", danger: true) { remove() }
                }
                .font(.callout)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }

    private func add(_ answer: NetResponse) {
        mock.responses.append(answer)
        shown = answer.id
        tab = .body
    }

    private func remove() {
        guard mock.responses.count > 1 else { return }
        let gone = response.id
        mock.responses.removeAll { $0.id == gone }
        if mock.chosen == gone { mock.chosen = mock.responses[0].id }
        shown = mock.chosen
    }

    // MARK: Body

    private var bodyTab: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Choice(options: (MockDocument.statuses.contains { $0.code == response.status } ? [] : [(response.status, "\(response.status)")])
                       + MockDocument.statuses.map { ($0.code, "\($0.code) \($0.reason)") }, selection: field(\.status),
                       color: NetFormat.color(status: response.status, error: nil))
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Image(systemName: "clock").foregroundStyle(.secondary)
                    TextField("0", text: Binding(get: { String(response.delay) }, set: { text in edit { $0.delay = Int(text.filter(\.isNumber).prefix(6)) ?? 0 } }))
                        .textFieldStyle(.plain).frame(width: 40).multilineTextAlignment(.trailing)
                    Text("ms").foregroundStyle(.secondary).fixedSize()
                }
                .font(.callout.monospacedDigit())
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .fixedSize()
                .help("Espera antes de responder, para imitar una red lenta")
            }
            .padding(.horizontal, 14).padding(.top, 10)
            TextField("Nombre de esta respuesta: «pagado», «sin saldo»…", text: field(\.name))
                .textFieldStyle(.plain).font(.callout)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .padding(.horizontal, 14).padding(.vertical, 8)
            Rectangle().fill(hairline).frame(height: 1)

            if !response.fault.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark").font(.system(size: 26, weight: .light)).foregroundStyle(Color(nsColor: .systemRed))
                    Text(tr(NetResponse.faults.first { $0.id == response.fault }?.name ?? "")).font(.headline)
                    Text("Esta respuesta es la red fallando: la app no recibe estado ni cuerpo.\nSe cambia en Ajustes.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let binary {
                VStack(spacing: 10) {
                    if case .image(let image) = binary {
                        Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 260, maxHeight: 200)
                    } else {
                        Image(systemName: "doc.zipper").font(.system(size: 34, weight: .light)).foregroundStyle(.secondary)
                    }
                    Text("El cuerpo es un archivo").font(.callout.weight(.medium))
                    Text(NetFormat.size(bodySize)).font(.callout).foregroundStyle(.secondary)
                    Button("Cambiar archivo…") { replaceBody() }.buttonStyle(SoftButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HTTPEditor(text: $bodyText, bodyOnly: true)
                Rectangle().fill(hairline).frame(height: 1)
                HStack(spacing: 10) {
                    if jsonProblem {
                        Label("El JSON no es válido", systemImage: "exclamationmark.triangle").foregroundStyle(Color(nsColor: .systemOrange)).lineLimit(1)
                    } else {
                        Text(contentType.isEmpty ? tr("Sin Content-Type") : contentType).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if isJSON { Button("Formatear") { bodyText = BodyContent.prettyJSON(bodyText) }.buttonStyle(SoftButtonStyle()).disabled(jsonProblem) }
                    Button("Desde archivo…") { replaceBody() }.buttonStyle(SoftButtonStyle())
                }
                .font(.callout)
                .padding(.horizontal, 14).padding(.vertical, 7)
            }
        }
    }

    private var contentType: String { response.headers.first { $0.name.lowercased() == "content-type" }?.value ?? "" }
    private var isJSON: Bool { contentType.lowercased().contains("json") }
    private var jsonProblem: Bool {
        guard binary == nil, isJSON, !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return (try? JSONSerialization.jsonObject(with: Data(bodyText.utf8), options: [.fragmentsAllowed])) == nil
    }

    private func load() {
        loaded = false
        let data = model.bodyFile(of: response).flatMap { try? Data(contentsOf: $0) } ?? Data()
        bodySize = data.count
        var text = ""
        binary = nil
        if !data.isEmpty {
            switch BodyContent.read(data, mime: contentType) {
            case .text(let value, _) where data.count <= BodyContent.textLimit: text = value
            case let other: binary = other
            }
        }
        bodyText = text
        // The editor reports the text it was just given as a change; that one is not an edit.
        DispatchQueue.main.async { loaded = true }
    }

    private func replaceBody() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        model.writeBody(data, of: response)
        // A file says what it is: an image picked for a JSON answer is an image.
        if let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType {
            edit { answer in
                answer.headers.removeAll { $0.name.lowercased() == "content-type" }
                answer.headers.insert(NetHeader(name: "Content-Type", value: type), at: 0)
            }
        }
        load()
    }

    // MARK: Headers

    private var headersTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(response.headers) { header in
                    HStack(spacing: 6) {
                        TextField("Nombre", text: Binding(get: { header.name }, set: { value in edit { answer in if let i = answer.headers.firstIndex(where: { $0.id == header.id }) { answer.headers[i].name = value } } }))
                            .frame(maxWidth: 190)
                        TextField("Valor", text: Binding(get: { header.value }, set: { value in edit { answer in if let i = answer.headers.firstIndex(where: { $0.id == header.id }) { answer.headers[i].value = value } } }))
                        Button { edit { $0.headers.removeAll { $0.id == header.id } } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.plain).foregroundStyle(.secondary).help("Quitar esta cabecera")
                    }
                    .textFieldStyle(.plain).font(.system(.callout, design: .monospaced))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                Button { edit { $0.headers.append(NetHeader(name: "", value: "")) } } label: { Label("Añadir cabecera", systemImage: "plus") }
                    .buttonStyle(SoftButtonStyle())
                Text("Solo las que la app necesita. Al crear un mock de una petición capturada, Saguru deja fuera las propias del servidor (caché, trazas).")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            .padding(14)
        }
    }

    // MARK: Rule

    private var rulesTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cuándo se da esta respuesta").font(.headline)
            Text("Con una regla, esta respuesta solo contesta las peticiones que la cumplen. Las que no cumplen ninguna reciben la respuesta de la ruta.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Choice(options: NetResponse.parts.map { ($0.id, tr($0.name)) }, selection: field(\.whenIn))
                if !response.whenIn.isEmpty {
                    TextField(response.whenIn == "query" ? "tipo=premium" : (response.whenIn == "header" ? "x-rol: admin" : "\"monto\":999999"), text: field(\.whenContains))
                        .textFieldStyle(.plain).font(.system(.callout, design: .monospaced))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(raised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
            if !mock.mode.isEmpty {
                Label("Esta ruta no mira las reglas: da sus respuestas una tras otra o al azar. Se cambia en Ajustes.", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(Color(nsColor: .systemOrange)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Settings

    private var settingsTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Esta respuesta").font(.headline)
                Choice(options: NetResponse.faults.map { ($0.id, tr($0.name)) }, selection: field(\.fault),
                       color: response.fault.isEmpty ? nil : Color(nsColor: .systemRed))
                Text("En vez de un estado y un cuerpo, la app recibe el fallo de red elegido. La espera en ms se aplica antes.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Rectangle().fill(hairline).frame(height: 1)
            VStack(alignment: .leading, spacing: 6) {
                Text("La ruta").font(.headline)
                Segments(options: NetMock.modes.map { ($0.id, tr($0.name)) }, selection: $mock.mode)
                Text(mock.mode.isEmpty ? "Da la respuesta cuya regla cumple la petición y, si ninguna, la de la ruta."
                     : (mock.mode == "sequence" ? "Da sus respuestas una tras otra: la primera petición recibe la primera, la siguiente la segunda, y vuelta a empezar."
                        : "Da una de sus respuestas al azar en cada petición."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button { model.delete(mock) } label: { Label("Eliminar la ruta", systemImage: "trash") }
                    .buttonStyle(SoftButtonStyle(danger: true)).padding(.top, 4)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
