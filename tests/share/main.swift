// Sharing a project: packing it, taking one in, the hook that can stop an export, and the camera's pictures
// travelling inside it. Run by scripts/test-share.sh in a throwaway home folder.
import Foundation
func tr(_ key: String, _ values: CVarArg...) -> String { values.isEmpty ? key : String(format: key, arguments: values) }
struct SimError: Error, CustomStringConvertible { let description: String }

var failed = false
func check(_ good: Bool, _ what: String) { print(good ? "bien" : "MAL ", what); if !good { failed = true } }
let fm = FileManager.default
let work = fm.temporaryDirectory.appendingPathComponent("share-\(UUID().uuidString)")
try! fm.createDirectory(at: work, withIntermediateDirectories: true)

// A project with a mock and a camera picture that lies somewhere else on the Mac.
let w = Workspace.shared
w.use(bundle: "com.una")
let project = w.save(bundle: "com.una", name: "Una")!
let outside = work.appendingPathComponent("credencial.png")
try! Data("imagen".utf8).write(to: outside)
let inside = w.adopt(outside, into: "camara")
check(inside.path.hasPrefix(project.folder.path) || inside.standardizedFileURL.path.contains("/Ambientes/com.una/camara/"), "una imagen de cámara se copia dentro del proyecto")
check(w.note(inside) == "camara/credencial.png", "y se anota por su lugar en el proyecto, no por su ruta en esta Mac")
check(w.adopt(outside, into: "camara") == inside, "la misma imagen no se copia dos veces")
let other = work.appendingPathComponent("otra/credencial.png")
try! fm.createDirectory(at: other.deletingLastPathComponent(), withIntermediateDirectories: true)
try! Data("distinta".utf8).write(to: other)
check(w.adopt(other, into: "camara").lastPathComponent == "credencial 2.png", "otra imagen con el mismo nombre no pisa a la primera")
w.set("camera.images", [w.note(inside)])
w.set("push.title", "Oferta")
try! fm.createDirectory(at: w.folder("mocks/com.una"), withIntermediateDirectories: true)
try! Data("[]".utf8).write(to: w.folder("mocks/com.una").appendingPathComponent("mocks.json"))
w.flush()

// Packing and unpacking.
let file = work.appendingPathComponent("Una.saguru")
try! ProjectShare.pack(project.folder, to: file)
check(fm.fileExists(atPath: file.path), "el proyecto se empaqueta en un archivo")
let unpacked = try! ProjectShare.unpack(file)
check(Workspace.describe(unpacked)?.bundle == "com.una" && Workspace.describe(unpacked)?.name == "Una", "al abrirlo se reconoce de qué app es")
check(fm.fileExists(atPath: unpacked.appendingPathComponent("camara/credencial.png").path), "la imagen viaja dentro")
check(fm.fileExists(atPath: unpacked.appendingPathComponent("mocks/com.una/mocks.json").path), "y los mocks")

// Taking it in on "another Mac": the project is gone here, and comes back from the file.
w.forget(project)
check(w.project(for: "com.una") == nil, "sin proyecto antes de recibirlo")
let received = w.install(from: unpacked)
check(received?.bundle == "com.una", "recibirlo lo instala")
check(w.current?.bundle == "com.una", "y como es la app en uso, queda abierto")
check(w.value("push.title", as: String.self) == "Oferta", "con lo que traía")
let picture = (w.value("camera.images", as: [String].self) ?? []).map { w.file($0) }.first
check(picture.map { fm.fileExists(atPath: $0.path) } == true, "la imagen de cámara se encuentra en la Mac que lo recibe")

// What is not a project is refused.
let junk = work.appendingPathComponent("junk"); try! fm.createDirectory(at: junk, withIntermediateDirectories: true)
try! Data("hola".utf8).write(to: junk.appendingPathComponent("nota.txt"))
let junkFile = work.appendingPathComponent("junk.saguru"); try! ProjectShare.pack(junk, to: junkFile)
check((try? ProjectShare.unpack(junkFile)) == nil, "un archivo que no es un proyecto se rechaza")
let sneaky = work.appendingPathComponent("sneaky"); try! fm.copyItem(at: unpacked, to: sneaky)
try! fm.createSymbolicLink(at: sneaky.appendingPathComponent("camara/secreto"), withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
let sneakyFile = work.appendingPathComponent("sneaky.saguru"); try! ProjectShare.pack(sneaky, to: sneakyFile)
check((try? ProjectShare.unpack(sneakyFile)) == nil, "un proyecto con un enlace hacia fuera se rechaza")
let bad = work.appendingPathComponent("bad"); try! fm.createDirectory(at: bad, withIntermediateDirectories: true)
try! JSONSerialization.data(withJSONObject: ["nombre": "x", "app": "../../fuera", "valores": [:]]).write(to: bad.appendingPathComponent("ambiente.json"))
check(w.install(from: bad) == nil, "un proyecto cuyo nombre de app intenta salirse de la carpeta se rechaza")

// The hook.
check(ProjectShare.askHook(project: project.folder, app: "com.una", findings: []) == nil, "sin hook, no se pregunta a nadie")
try! fm.createDirectory(at: ProjectShare.hook.deletingLastPathComponent(), withIntermediateDirectories: true)
func hook(_ script: String) { try! Data(script.utf8).write(to: ProjectShare.hook); try! fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ProjectShare.hook.path) }
let finding = ProjectLint.Finding(kind: "Token de sesión (JWT)", place: "Mock GET /me · cuerpo", glimpse: "eyJhbG…", secret: true)
hook("#!/bin/sh\necho \"proyecto=$1 app=$SAGURU_APP hallazgos=$SAGURU_FINDINGS $(grep -c tipo \"$2\")\"\nexit 0\n")
let yes = ProjectShare.askHook(project: project.folder, app: "com.una", findings: [finding])
check(yes?.allowed == true, "un hook que termina bien deja exportar")
check(yes?.said.contains("app=com.una hallazgos=1 1") == true, "el hook recibe la carpeta, la app y lo que Saguru encontró (\(yes?.said ?? ""))")
hook("#!/bin/sh\necho 'hay un token: no se comparte'\nexit 3\n")
let no = ProjectShare.askHook(project: project.folder, app: "com.una", findings: [finding])
check(no?.allowed == false && no?.said == "hay un token: no se comparte", "un hook que termina mal detiene la exportación y dice por qué")
try? fm.removeItem(at: work)
print(failed ? "FALLA" : "OK")
exit(failed ? 1 : 0)
