// What the look for sensitive data before sharing a project finds, and what it lets through.
// Run by scripts/test-lint.sh. Every "secret" below is made up.
import Foundation
var failed = false
func check(_ good: Bool, _ what: String) { print(good ? "bien" : "MAL ", what); if !good { failed = true } }
func kinds(_ text: String) -> [String] { ProjectLint.scan(text, place: "prueba").map(\.kind) }

// Things that must be found.
let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dBjftJeZ4CVPmB92K27uhbUJU1p1r_wW1gFWFOEjXk"
check(kinds("{\"session\":\"\(jwt)\"}") == ["Token de sesión (JWT)"], "un JWT")
check(kinds("Authorization: Bearer \(jwt)") == ["Token de sesión (JWT)"], "un JWT tras Bearer cuenta una vez")
check(kinds("Authorization: Bearer abcdef0123456789abcdef0123") == ["Token de autorización"], "un token Bearer opaco")
check(kinds("{\"password\": \"Tr0ub4dor&3xx\"}").contains("Contraseña o secreto"), "una contraseña en JSON")
check(kinds("{\"access_token\":\"\(jwt)\",\"password\":\"Inventada123\"}") == ["Token de sesión (JWT)", "Contraseña o secreto"]
      && ProjectLint.scan("{\"access_token\":\"\(jwt)\",\"password\":\"Inventada123\"}", place: "x").last?.glimpse.hasPrefix("Inv") == true, "un JWT en access_token no tapa la contraseña que viene después")
check(kinds("miapp://login?token=9f8e7d6c5b4a3f2e").contains("Contraseña o secreto"), "un token en un enlace")
check(kinds("client_secret=kq8Z2mmPz91LxA").contains("Contraseña o secreto"), "un client_secret")
check(kinds("-----BEGIN RSA PRIVATE KEY-----\nMIIE") == ["Clave privada"], "una clave privada")
check(kinds("key AKIAIOSFODNN7EXAMPLE here") == ["Clave de un servicio"], "una clave de AWS")
check(kinds("pago con 5555 5555 5555 4444") == ["Número de tarjeta"], "un número de tarjeta válido")
check(kinds("pago con 4111 1111 1111 1111").isEmpty, "la tarjeta de pruebas de siempre pasa")
check(kinds("escribe a maria.lopez@empresa.mx") == ["Correo electrónico"], "un correo real")
check(ProjectLint.scan("{\"password\": \"Tr0ub4dor&3xx\"}", place: "x").first?.glimpse.contains("3xx") == false, "lo encontrado se muestra recortado")
check(ProjectLint.scan("a@b.co", place: "x").first?.secret == false && ProjectLint.scan("-----BEGIN PRIVATE KEY-----", place: "x").first?.secret == true, "distingue secreto de dato personal")

// Things that are test data and must pass.
check(kinds("{\"name\":\"Ana\",\"total\":42,\"items\":[1,2,3]}").isEmpty, "JSON corriente")
check(kinds("{\"password\": \"\"}").isEmpty && kinds("{\"token\": null}").isEmpty, "un campo de contraseña vacío")
check(kinds("{\"password\": \"********\"}").isEmpty, "una contraseña ya tachada")
check(kinds("usuario test@example.com").isEmpty, "un correo de ejemplo")
check(kinds("pedido 1234567890123456").isEmpty, "16 cifras que no son una tarjeta")
check(kinds("miapp://producto/42?ref=home").isEmpty, "un enlace corriente")
check(kinds("{\"token_type\":\"Bearer\",\"expires_in\":3600}").isEmpty, "el tipo de token sin el token")

// A whole project.
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lint-\(UUID().uuidString)")
let mocks = folder.appendingPathComponent("mocks/com.una")
try! FileManager.default.createDirectory(at: mocks, withIntermediateDirectories: true)
try! JSONSerialization.data(withJSONObject: ["nombre": "Una", "app": "com.una", "valores": [
    "push.title": "Oferta", "links.favorites.com.una": ["una://perfil?access_token=AbCdEf123456"], "location.lat": "19.4",
]]).write(to: folder.appendingPathComponent("ambiente.json"))
try! JSONSerialization.data(withJSONObject: [
    ["id": "A", "method": "GET", "url": "https://api.una.com/me", "status": 200, "delay": 0, "enabled": true,
     "headers": [["name": "Content-Type", "value": "application/json"], ["name": "Set-Cookie", "value": "sid=8a7b6c5d4e3f; Path=/"]]],
    ["id": "B", "method": "GET", "url": "https://api.una.com/catalogo", "status": 200, "delay": 0, "enabled": true, "headers": []],
]).write(to: mocks.appendingPathComponent("mocks.json"))
try! Data("{\"email\":\"cliente.real@gmail.com\",\"name\":\"Luis\"}".utf8).write(to: mocks.appendingPathComponent("A.body"))
try! Data("{\"productos\":[{\"id\":1,\"nombre\":\"Caja\"}]}".utf8).write(to: mocks.appendingPathComponent("B.body"))
let found = ProjectLint.scan(project: folder)
check(found.contains { $0.place == "Deep links" && $0.kind == "Contraseña o secreto" }, "proyecto: el token de un enlace favorito")
check(found.contains { $0.kind == "Cabecera con credenciales" && $0.place.contains("Set-Cookie") && $0.place.contains("/me") }, "proyecto: la cookie de un mock")
check(found.contains { $0.kind == "Correo electrónico" && $0.place.hasSuffix("cuerpo") }, "proyecto: el correo en el cuerpo de un mock")
check(!found.contains { $0.place.contains("catalogo") }, "proyecto: el mock de datos de prueba pasa limpio")
check(found.count == 3, "proyecto: nada más que eso (\(found.count))")

// Sharing "with test tokens": the secrets are replaced by one fixed value that no server gave out.
check(ProjectLint.sanitize("{\"access_token\":\"\(jwt)\"}") == "{\"access_token\":\"\(ProjectLint.testJWT)\"}", "un JWT se cambia por el JWT de prueba")
check(ProjectLint.sanitize("{\"a\":\"\(jwt)\",\"b\":\"\(jwt)\"}").components(separatedBy: ProjectLint.testJWT).count == 3, "el mismo en todas partes")
check(ProjectLint.sanitize("{\"password\": \"Tr0ub4dor&3xx\"}") == "{\"password\": \"saguru-test-token\"}", "una contraseña, por el token de prueba")
check(ProjectLint.sanitize("{\"email\":\"maria.lopez@empresa.mx\",\"total\":42}") == "{\"email\":\"maria.lopez@empresa.mx\",\"total\":42}", "lo que no es secreto no se toca")
check(ProjectLint.sanitize(header: "Set-Cookie", value: "sid=8a7b6c5d; Path=/; HttpOnly") == "sid=saguru-test-token; Path=/; HttpOnly", "una cookie conserva su nombre y sus atributos")
check(ProjectLint.sanitize(header: "Set-Cookie", value: "sid=8a7b6c5d; Path=/; Expires=Wed, 21 Oct 2026 07:28:00 GMT, refresh=f00dfeed99; Path=/; HttpOnly")
      == "sid=saguru-test-token; Path=/; Expires=Wed, 21 Oct 2026 07:28:00 GMT, refresh=saguru-test-token; Path=/; HttpOnly", "varias Set-Cookie en una: todas cambian, la fecha queda")
check(ProjectLint.sanitize(header: "Cookie", value: "sid=8a7b6c5d; csrftoken=f00dfeed99") == "sid=saguru-test-token; csrftoken=saguru-test-token", "una cabecera Cookie con dos cookies")
check(ProjectLint.sanitize(header: "Authorization", value: "Bearer \(jwt)") == "Bearer \(ProjectLint.testJWT)", "Authorization conserva «Bearer»")
check(kinds("Authorization: Bearer \(ProjectLint.testJWT)").isEmpty && kinds("{\"password\":\"saguru-test-token\"}").isEmpty, "los valores de prueba ya no se señalan")
ProjectLint.sanitize(project: folder)
let after = ProjectLint.scan(project: folder)
check(after.map(\.kind) == ["Correo electrónico"], "proyecto con tokens de prueba: solo queda el correo, que no es un secreto (\(after.map(\.kind)))")
let cleaned = (try? String(contentsOf: mocks.appendingPathComponent("mocks.json"), encoding: .utf8)) ?? ""
check(cleaned.contains("sid=saguru-test-token"), "y la cookie del mock quedó con el valor de prueba")
try? FileManager.default.removeItem(at: folder)
print(failed ? "FALLA" : "OK")
exit(failed ? 1 : 0)
