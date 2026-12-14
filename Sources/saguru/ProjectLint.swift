import Foundation

/// Looks through a project for what should not leave this Mac, before it is shared.
///
/// A project is meant to hold test data, but what gets into it comes from real use: a mock is made from a real
/// answer of the server, a favourite link is one that was really opened. So a token, a password or somebody's
/// e-mail may be in there without anyone having put it there on purpose. This finds the likely ones and says
/// where; whether to share is still the person's to decide.
enum ProjectLint {
    struct Finding: Equatable {
        /// What kind of thing it looks like, in the interface's language ("Token de sesión (JWT)").
        let kind: String
        /// Where it is, as a person would look for it: "Mock GET https://… · cabecera Authorization".
        let place: String
        /// The start of it, with the rest hidden: enough to recognise it, not enough to use it.
        let glimpse: String
        /// Real secrets, as opposed to personal data that only wants a second look.
        let secret: Bool
    }

    private struct Rule {
        let kind: String
        let secret: Bool
        let pattern: NSRegularExpression
        /// Which captures may hold the value itself (0 for the whole match): the first that caught something.
        var groups = [0]
        var accepts: (String) -> Bool = { _ in true }
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [])
    }

    private static let rules: [Rule] = [
        Rule(kind: "Clave privada", secret: true, pattern: regex(#"-----BEGIN [A-Z ]*PRIVATE KEY-----"#)),
        Rule(kind: "Token de sesión (JWT)", secret: true, pattern: regex(#"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{6,}"#)),
        Rule(kind: "Token de autorización", secret: true, pattern: regex(#"(?i)\b(?:bearer|basic)\s+([A-Za-z0-9._~+/=-]{16,})"#), groups: [1]),
        Rule(kind: "Clave de un servicio", secret: true,
             pattern: regex(#"\b(?:sk_live_[A-Za-z0-9]{16,}|rk_live_[A-Za-z0-9]{16,}|sk-[A-Za-z0-9_-]{24,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|ya29\.[A-Za-z0-9_-]{20,})"#)),
        Rule(kind: "Clave de API de Google", secret: false, pattern: regex(#"\bAIza[0-9A-Za-z_-]{35}\b"#)),
        // "password": "…", token=…, client_secret: … — a name that says secret, with something after it.
        Rule(kind: "Contraseña o secreto", secret: true,
             // The value in quotes is taken whole; without quotes, up to what ends it in a query or a list.
             pattern: regex(#"(?i)["']?\b(?:pass(?:word|wd)?|contrase[nñ]a|secret|client[_-]?secret|api[_-]?key|access[_-]?token|refresh[_-]?token|id[_-]?token|auth[_-]?token|session[_-]?id|token)\b["']?\s*[:=]\s*(?:"([^"]{6,})"|'([^']{6,})'|([^\s"'&,;{}\[\]]{6,}))"#),
             groups: [1, 2, 3], accepts: { value in !["true", "false", "null", "undefined", "string", "<redacted>", "password", "changeme"].contains(value.lowercased()) && !value.allSatisfy { $0 == "*" || $0 == "x" || $0 == "X" || $0 == "•" } }),
        Rule(kind: "Número de tarjeta", secret: true, pattern: regex(#"\b(?:\d[ -]?){13,19}\b"#), accepts: luhn),
        Rule(kind: "Correo electrónico", secret: false, pattern: regex(#"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#),
             accepts: { value in
                 let lower = value.lowercased()
                 return !["example.com", "example.org", "example.net", "test.com", "ejemplo.com", "prueba.com", "apple.com", "localhost"].contains { lower.hasSuffix("@" + $0) || lower.hasSuffix("." + $0) }
                     && !lower.hasPrefix("test@") && !lower.hasPrefix("prueba@") && !lower.hasSuffix(".png") && !lower.hasSuffix(".jpg")
             }),
    ]

    /// The check that tells a card number from any long run of digits.
    private static func luhn(_ text: String) -> Bool {
        let digits = text.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count), Set(digits).count > 1 else { return false }
        var sum = 0
        for (index, digit) in digits.reversed().enumerated() {
            let doubled = index % 2 == 1 ? digit * 2 : digit
            sum += doubled > 9 ? doubled - 9 : doubled
        }
        return sum % 10 == 0
    }

    // MARK: Test values

    /// What stands in for a real token when a project is shared "with test tokens": one fixed value, the same
    /// everywhere, that no server ever gave out. Shaped like a JWT, for the app that looks inside its tokens.
    static let testJWT = "eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0.eyJzdWIiOiJzYWd1cnUtdGVzdCIsImlzcyI6InNhZ3VydSIsIm5vdGUiOiJ0ZXN0IHRva2VuLCBub3QgZnJvbSBhbnkgc2VydmVyIn0.c2FndXJ1LXRlc3Q"
    /// The same, for tokens, keys and passwords that are not JWTs.
    static let testToken = "saguru-test-token"
    /// The card number payment providers publish for tests.
    static let testCard = "4111111111111111"

    private static func isTestValue(_ value: String) -> Bool {
        value == testJWT || value.contains("saguru-test") || value.filter(\.isNumber) == testCard
    }

    private static func caught(_ match: NSTextCheckingResult, _ rule: Rule, in text: String) -> Range<String.Index>? {
        for group in rule.groups where match.range(at: group).location != NSNotFound {
            return Range(match.range(at: group), in: text)
        }
        return nil
    }

    private static func glimpse(_ value: String) -> String {
        let shown = value.count > 12 ? 6 : max(2, value.count / 3)
        return String(value.prefix(shown)) + "…"
    }

    /// What `text` holds that looks sensitive. One finding for each kind at most: the place is what matters.
    static func scan(_ text: String, place: String) -> [Finding] {
        var found: [Finding] = []
        let whole = NSRange(text.startIndex..., in: text)
        for rule in rules {
            for match in rule.pattern.matches(in: text, range: whole) {
                guard let range = caught(match, rule, in: text) else { continue }
                let value = String(text[range])
                guard rule.accepts(value), !isTestValue(value) else { continue }
                // A JWT is found as a JWT: sent as "Bearer eyJ…" or kept under "access_token", it is one thing, not two.
                if rule.kind != "Token de sesión (JWT)", value.hasPrefix("eyJ") { continue }
                found.append(Finding(kind: rule.kind, place: place, glimpse: glimpse(value), secret: rule.secret))
                break
            }
        }
        return found
    }

    /// `text` with every secret in it replaced by the fixed test value of its kind. Personal data that is not a
    /// secret (an e-mail address) is left as it is.
    static func sanitize(_ text: String) -> String {
        var text = text
        for rule in rules where rule.secret {
            let found = rule.pattern.matches(in: text, range: NSRange(text.startIndex..., in: text))
            // From the end, so the places found stay where they are while the earlier ones are replaced.
            for match in found.reversed() {
                guard let range = caught(match, rule, in: text) else { continue }
                let value = String(text[range])
                guard rule.accepts(value), !isTestValue(value) else { continue }
                if rule.kind != "Token de sesión (JWT)", value.hasPrefix("eyJ") { continue }
                switch rule.kind {
                case "Token de sesión (JWT)": text.replaceSubrange(range, with: testJWT)
                case "Número de tarjeta": text.replaceSubrange(range, with: testCard)
                case "Clave privada": text.replaceSubrange(range, with: "-----BEGIN SAGURU TEST KEY-----")
                default: text.replaceSubrange(range, with: testToken)
                }
            }
        }
        return text
    }

    /// A header that carries credentials, with them replaced: "Bearer …" keeps its word, a cookie keeps its name.
    static func sanitize(header name: String, value: String) -> String {
        switch name.lowercased() {
        case "cookie":
            // "sid=abc; theme=dark" → "sid=saguru-test-token; theme=saguru-test-token": every pair is a cookie.
            return value.components(separatedBy: ";").map(testCookie).joined(separator: ";")
        case "set-cookie":
            // "sid=abc; Path=/" → "sid=saguru-test-token; Path=/". The system hands over several Set-Cookie as one,
            // joined by commas ("sid=abc; Path=/, refresh=def; HttpOnly"), and an Expires date has a comma of its own:
            // a piece starts a new cookie only when it opens with a name and "=".
            var cookies: [String] = []
            for piece in value.components(separatedBy: ",") {
                let pair = piece.prefix { $0 != ";" }
                let cookie = pair.firstIndex(of: "=").map { pair[..<$0].trimmingCharacters(in: .whitespaces) } ?? ""
                if cookies.isEmpty || (!cookie.isEmpty && !cookie.contains(" ")) { cookies.append(piece) } else { cookies[cookies.count - 1] += "," + piece }
            }
            return cookies.map { cookie in
                var pieces = cookie.components(separatedBy: ";")
                pieces[0] = testCookie(pieces[0])
                return pieces.joined(separator: ";")
            }.joined(separator: ",")
        case "authorization", "proxy-authorization":
            let words = value.split(separator: " ", maxSplits: 1).map(String.init)
            guard words.count == 2 else { return testToken }
            return words[0] + " " + (words[1].hasPrefix("eyJ") ? testJWT : testToken)
        case "x-api-key", "x-auth-token": return testToken
        default: return sanitize("\(name): \(value)").dropFirst(name.count + 2).description
        }
    }

    /// One "name=value" with the value replaced; the name, and the space before it, are kept.
    private static func testCookie(_ pair: String) -> String {
        guard let equals = pair.firstIndex(of: "=") else { return pair }
        return String(pair[...equals]) + testToken
    }

    /// Rewrites a project's folder in place with its secrets replaced by test values. Meant for a copy that is
    /// about to be shared, never for the project in use.
    static func sanitize(project folder: URL) {
        let fm = FileManager.default
        func walk(_ value: Any) -> Any {
            if let text = value as? String { return sanitize(text) }
            if let list = value as? [Any] { return list.map(walk) }
            if let table = value as? [String: Any] { return table.mapValues(walk) }
            return value
        }
        let file = folder.appendingPathComponent("ambiente.json")
        if let data = try? Data(contentsOf: file), var document = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if let values = document["valores"] { document["valores"] = walk(values) }
            if let out = try? JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) { try? out.write(to: file, options: .atomic) }
        }
        let mocks = folder.appendingPathComponent("mocks", isDirectory: true)
        for app in (try? fm.contentsOfDirectory(at: mocks, includingPropertiesForKeys: nil)) ?? [] {
            let list = app.appendingPathComponent("mocks.json")
            guard let data = try? Data(contentsOf: list), var saved = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { continue }
            func clean(_ answer: inout [String: Any]) {
                if let condition = answer["whenContains"] as? String { answer["whenContains"] = sanitize(condition) }
                if var headers = answer["headers"] as? [[String: Any]] {
                    for position in headers.indices {
                        let name = headers[position]["name"] as? String ?? "", value = headers[position]["value"] as? String ?? ""
                        headers[position]["value"] = sanitize(header: name, value: value)
                    }
                    answer["headers"] = headers
                }
                if let id = answer["id"] as? String {
                    let body = app.appendingPathComponent("\(id).body")
                    if let size = (try? fm.attributesOfItem(atPath: body.path))?[.size] as? Int, size <= 2_000_000,
                       let raw = try? Data(contentsOf: body), let text = String(data: raw, encoding: .utf8) {
                        try? Data(sanitize(text).utf8).write(to: body, options: .atomic)
                    }
                }
            }
            for index in saved.indices {
                if let url = saved[index]["url"] as? String { saved[index]["url"] = sanitize(url) }
                if var answers = saved[index]["responses"] as? [[String: Any]] {
                    for position in answers.indices { clean(&answers[position]) }
                    saved[index]["responses"] = answers
                } else {
                    clean(&saved[index])
                }
            }
            if let out = try? JSONSerialization.data(withJSONObject: saved) { try? out.write(to: list, options: .atomic) }
        }
    }

    /// Everything in a project's folder: what is kept in its file, and each mock with its headers and its body.
    static func scan(project folder: URL) -> [Finding] {
        var found: [Finding] = []
        let fm = FileManager.default
        if let data = try? Data(contentsOf: folder.appendingPathComponent("ambiente.json")),
           let document = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let values = document["valores"] as? [String: Any] {
            for key in values.keys.sorted() {
                guard let value = values[key], JSONSerialization.isValidJSONObject([value]),
                      let text = (try? JSONSerialization.data(withJSONObject: [value], options: [.withoutEscapingSlashes])).map({ String(decoding: $0, as: UTF8.self) })
                else { continue }
                found += scan(text, place: name(of: key))
            }
        }
        let mocks = folder.appendingPathComponent("mocks", isDirectory: true)
        for app in (try? fm.contentsOfDirectory(at: mocks, includingPropertiesForKeys: nil)) ?? [] {
            guard let data = try? Data(contentsOf: app.appendingPathComponent("mocks.json")),
                  let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { continue }
            for mock in list {
                let route = "Mock \(mock["method"] as? String ?? "") \(mock["url"] as? String ?? "")"
                found += scan(mock["url"] as? String ?? "", place: "\(route) · dirección")
                // A mock is a route with its answers; one saved before that is its own single answer.
                let answers = mock["responses"] as? [[String: Any]] ?? [mock]
                for answer in answers {
                    let name = answer["name"] as? String ?? ""
                    let title = answers.count > 1 || !name.isEmpty ? "\(route) · \(name.isEmpty ? "\(answer["status"] as? Int ?? 200)" : name)" : route
                    found += scan(answer["whenContains"] as? String ?? "", place: "\(title) · regla")
                    for header in answer["headers"] as? [[String: Any]] ?? [] {
                        let name = header["name"] as? String ?? "", value = header["value"] as? String ?? ""
                        let lower = name.lowercased()
                        if ["authorization", "proxy-authorization", "cookie", "set-cookie", "x-api-key", "x-auth-token"].contains(lower), !value.isEmpty, !isTestValue(value) {
                            found.append(Finding(kind: "Cabecera con credenciales", place: "\(title) · cabecera \(name)", glimpse: glimpse(value), secret: true))
                        } else {
                            found += scan("\(name): \(value)", place: "\(title) · cabecera \(name)")
                        }
                    }
                    // Bodies are text more often than not; one that is not, or is huge, is left alone.
                    if let id = answer["id"] as? String,
                       let size = (try? fm.attributesOfItem(atPath: app.appendingPathComponent("\(id).body").path))?[.size] as? Int, size <= 2_000_000,
                       let body = try? Data(contentsOf: app.appendingPathComponent("\(id).body")), let text = String(data: body, encoding: .utf8) {
                        found += scan(text, place: "\(title) · cuerpo")
                    }
                }
            }
        }
        return found
    }

    /// A key of the project's file, as the interface names that thing.
    private static func name(of key: String) -> String {
        if key.hasPrefix("push.") { return "Notificación push" }
        if key.hasPrefix("links.") || key == "url" { return "Deep links" }
        if key.hasPrefix("location.") { return "Ubicación" }
        if key.hasPrefix("camera.") { return "Cámara" }
        if key == "statusBar" { return "Barra de estado" }
        return key
    }
}
