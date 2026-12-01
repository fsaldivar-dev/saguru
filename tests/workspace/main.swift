// What a project keeps and what a review forgets. Run by scripts/test-workspace.sh in a throwaway home folder.
import Foundation
var failed = false
func check(_ good: Bool, _ what: String) { print(good ? "bien" : "MAL ", what); if !good { failed = true } }
func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.7)) }
func onDisk(_ place: Workspace.Place) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: Data(contentsOf: place.folder.appendingPathComponent("ambiente.json")))) as? [String: Any] ?? [:]
}
struct Bar: Codable, Equatable { var time = "9:41"; var bars = 3 }

let w = Workspace.shared
check(w.current == nil && w.places.isEmpty, "arranca en revisión, sin proyectos")

// Looking at an app: what is set up can be used, and is forgotten with the look.
w.use(bundle: "com.una")
w.set("push.title", "Oferta")
w.set("links.favorites.com.una", ["a://1", "a://2"])
w.set("statusBar", Bar(time: "10:10", bars: 1))
check(w.value("push.title", as: String.self) == "Oferta", "en revisión, lo configurado se puede leer")
try! FileManager.default.createDirectory(at: w.folder("mocks/com.una"), withIntermediateDirectories: true)
try! Data("m".utf8).write(to: w.folder("mocks/com.una").appendingPathComponent("mocks.json"))
check(w.folder("mocks/com.una").path.contains("saguru-revision"), "los mocks de una revisión van a una carpeta temporal")

var before = w.generation
w.use(bundle: "com.otra")
check(w.generation == before + 1, "elegir otra app avisa para que se vuelva a leer")
check(w.current == nil, "otra app sin guardar sigue en revisión")
check(w.value("push.title", as: String.self) == nil, "otra app empieza con los valores por defecto")
check(!FileManager.default.fileExists(atPath: w.folder("mocks/com.una").appendingPathComponent("mocks.json").path), "y sin los mocks de la anterior")
w.use(bundle: "com.una")
check(w.value("push.title", as: String.self) == nil, "volver a una app sin guardar tampoco trae nada: no se guardó")

// Saving the app as a project: it keeps what the review has, and from then on what is set up for it.
w.set("push.title", "Oferta")
w.set("links.favorites.com.una", ["a://1"])
try! FileManager.default.createDirectory(at: w.folder("mocks/com.una"), withIntermediateDirectories: true)
try! Data("m".utf8).write(to: w.folder("mocks/com.una").appendingPathComponent("mocks.json"))
let project = w.save(bundle: "com.una", name: "Una")!
check(w.current == project && project.bundle == "com.una", "guardar la app la convierte en proyecto")
check(w.value("push.title", as: String.self) == "Oferta", "el proyecto nace con lo de la revisión")
check(FileManager.default.fileExists(atPath: w.folder("mocks/com.una").appendingPathComponent("mocks.json").path), "y con sus mocks")
w.set("push.title", "Nueva")
w.set("statusBar", Bar(time: "10:10", bars: 1))
settle()
check((onDisk(project)["valores"] as? [String: Any])?["push.title"] as? String == "Nueva", "lo que se cambia en el proyecto queda en su archivo")
check(onDisk(project)["app"] as? String == "com.una" && onDisk(project)["nombre"] as? String == "Una", "el archivo dice de qué app es")
check(w.project(for: "com.una") == project && w.project(for: "com.otra") == nil, "se sabe qué apps son proyecto")

// Another app is still a review; coming back to the project brings its things back.
w.use(bundle: "com.otra")
check(w.current == nil && w.value("push.title", as: String.self) == nil, "otra app sigue empezando por defecto")
w.set("push.title", "Basura")
w.use(bundle: "com.una")
check(w.current == project, "al elegir la app guardada se abre su proyecto")
check(w.value("push.title", as: String.self) == "Nueva", "con lo suyo")
check(w.value("links.favorites.com.una", as: [String].self) == ["a://1"], "sus favoritos")
check(w.value("statusBar", as: Bar.self) == Bar(time: "10:10", bars: 1), "y su barra de estado")
settle()
check((onDisk(project)["valores"] as? [String: Any])?["push.title"] as? String == "Nueva", "lo de la otra app no se coló en el proyecto")

// What a tool is set to is the app's too: the grid of one app is not the grid of another.
struct Pose: Codable, Equatable { var zoom = 1.0; var roll = 0.0 }
w.set("grid.columns", 4)
w.setQuietly("camera.pose", Pose(zoom: 2.5, roll: 30))
w.use(bundle: "com.otra")
check(w.value("grid.columns", as: Int.self) == nil && w.value("camera.pose", as: Pose.self) == nil, "la cuadrícula y el encuadre de la cámara no pasan a otra app")
w.use(bundle: "com.una")
check(w.value("grid.columns", as: Int.self) == 4, "la cuadrícula de la app vuelve con ella")
check(w.value("camera.pose", as: Pose.self) == Pose(zoom: 2.5, roll: 30), "y cómo estaba encuadrada la cámara")
settle()
check(((onDisk(project)["valores"] as? [String: Any])?["camera.pose"] as? [String: Any])?["zoom"] as? Double == 2.5, "lo guardado sin avisar a la interfaz también queda en el archivo")

// Letting go of it.
w.forget(project)
settle()
check(w.current == nil, "dejar de guardar vuelve a revisión")
check(!FileManager.default.fileExists(atPath: project.folder.path), "el proyecto ya no está en su carpeta")
check(w.places.isEmpty && w.value("push.title", as: String.self) == nil, "y la app vuelve a los valores por defecto")
print(failed ? "FALLA" : "OK")
exit(failed ? 1 : 0)
