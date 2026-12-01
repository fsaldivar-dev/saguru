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
        /// Which capture holds the value itself (0 for the whole match).
        var group = 0
        var accepts: (String) -> Bool = { _ in true }
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [])
    }

    private static let rules: [Rule] = [
        Rule(kind: "Clave privada", secret: true, pattern: regex(#"-----BEGIN [A-Z ]*PRIVATE KEY-----"#)),
        Rule(kind: "Token de sesión (JWT)", secret: true, pattern: regex(#"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{6,}"#)),
        Rule(kind: "Token de autorización", secret: true, pattern: regex(#"(?i)\b(?:bearer|basic)\s+([A-Za-z0-9._~+/=-]{16,})"#), group: 1),
        Rule(kind: "Clave de un servicio", secret: true,
             pattern: regex(#"\b(?:sk_live_[A-Za-z0-9]{16,}|rk_live_[A-Za-z0-9]{16,}|sk-[A-Za-z0-9_-]{24,}|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{30,}|xox[baprs]-[A-Za-z0-9-]{10,}|ya29\.[A-Za-z0-9_-]{20,})"#)),
        Rule(kind: "Clave de API de Google", secret: false, pattern: regex(#"\bAIza[0-9A-Za-z_-]{35}\b"#)),
        // "password": "…", token=…, client_secret: … — a name that says secret, with something after it.
        Rule(kind: "Contraseña o secreto", secret: true,
             pattern: regex(#"(?i)["']?\b(pass(?:word|wd)?|contrase[nñ]a|secret|client[_-]?secret|api[_-]?key|access[_-]?token|refresh[_-]?token|id[_-]?token|auth[_-]?token|session[_-]?id|token)\b["']?\s*[:=]\s*["']?([^\s"'&,;{}\[\]]{6,})"#),
             group: 2, accepts: { value in !["true", "false", "null", "undefined", "string", "<redacted>", "password", "changeme"].contains(value.lowercased()) && !value.allSatisfy { $0 == "*" || $0 == "x" || $0 == "X" || $0 == "•" } }),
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
                guard let range = Range(match.range(at: rule.group), in: text) else { continue }
                let value = String(text[range])
                guard rule.accepts(value) else { continue }
                // A JWT is found as a JWT: sent as "Bearer eyJ…" or kept under "access_token", it is one thing, not two.
                if rule.kind != "Token de sesión (JWT)", value.hasPrefix("eyJ") { continue }
                found.append(Finding(kind: rule.kind, place: place, glimpse: glimpse(value), secret: rule.secret))
                break
            }
        }
        return found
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
                let title = "Mock \(mock["method"] as? String ?? "") \(mock["url"] as? String ?? "")"
                found += scan(mock["url"] as? String ?? "", place: "\(title) · dirección")
                for header in mock["headers"] as? [[String: Any]] ?? [] {
                    let name = header["name"] as? String ?? "", value = header["value"] as? String ?? ""
                    let lower = name.lowercased()
                    if ["authorization", "proxy-authorization", "cookie", "set-cookie", "x-api-key", "x-auth-token"].contains(lower), !value.isEmpty {
                        found.append(Finding(kind: "Cabecera con credenciales", place: "\(title) · cabecera \(name)", glimpse: glimpse(value), secret: true))
                    } else {
                        found += scan("\(name): \(value)", place: "\(title) · cabecera \(name)")
                    }
                }
                // Bodies are text more often than not; one that is not, or is huge, is left alone.
                if let id = mock["id"] as? String,
                   let size = (try? fm.attributesOfItem(atPath: app.appendingPathComponent("\(id).body").path))?[.size] as? Int, size <= 2_000_000,
                   let body = try? Data(contentsOf: app.appendingPathComponent("\(id).body")), let text = String(data: body, encoding: .utf8) {
                    found += scan(text, place: "\(title) · cuerpo")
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
