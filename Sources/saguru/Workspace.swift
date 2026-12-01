import AppKit
import SwiftUI

/// Where the things worth keeping are kept: a project, which is an app the tester has chosen to keep.
///
/// Saguru is used in two ways. Looking at an app once, nothing should outlive the look: that is a review, and what
/// is set up during it (a notification's text, favourite links, mocks, the camera's pictures) starts from the
/// defaults and is gone when Saguru quits or another app is chosen. Working on an app day after day, those same
/// things are worth having again tomorrow: the app is saved as a project, and from then on what is set up for it
/// is kept in the project's folder (one readable file, the mocks beside it), and comes back whenever that app is
/// chosen. Which of the two it is depends only on the app chosen, so nothing has to be switched by hand and
/// nothing piles up unasked.
///
/// Everything a tool is set to belongs to the app: its grid, how the camera's picture sits, which tab of its data
/// was open. Only what is Saguru's own and cannot be an app's stays outside: the language of the interface,
/// whether the introduction was seen, which app each simulator had chosen, and the list of apps itself.
final class Workspace: ObservableObject {
    static let shared = Workspace()

    struct Place: Identifiable, Hashable {
        /// The app's name when it was saved.
        let name: String
        let folder: URL
        /// The app this project is: its bundle identifier.
        let bundle: String
        var id: String { bundle }
        // One project to an app: the same app is the same project, however its folder happens to be spelt.
        static func == (a: Place, b: Place) -> Bool { a.bundle == b.bundle }
        func hash(into hasher: inout Hasher) { hasher.combine(bundle) }
    }

    /// The project in use, or nil during a review.
    @Published private(set) var current: Place?
    @Published private(set) var places: [Place] = []
    /// Goes up when everything kept changes at once (another app was chosen, or it was saved): what was read from here must be read again.
    @Published private(set) var generation = 0

    private var values: [String: Any] = [:]
    private var saving = false
    private var bundleInUse = ""
    /// A review's files (its mocks) live here, and go with the temporary folder.
    private var scratch = Workspace.freshScratch()

    private static var root: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Saguru/Ambientes", isDirectory: true)
    }

    private static func freshScratch() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("saguru-revision/\(UUID().uuidString)", isDirectory: true)
    }

    private init() {
        keepWhatWasThere()
        scan()
    }

    // MARK: What is kept

    /// A value kept under `key`, if there is one of that type.
    func value<T: Codable>(_ key: String, as type: T.Type = T.self) -> T? {
        guard let raw = values[key], JSONSerialization.isValidJSONObject([raw]),
              let data = try? JSONSerialization.data(withJSONObject: [raw]) else { return nil }
        return (try? JSONDecoder().decode([T].self, from: data))?.first
    }

    /// Keeps `value` under `key`, or forgets the key when it is nil. In a review it lasts until another app is chosen.
    func set<T: Codable>(_ key: String, _ value: T?) {
        if let value, let data = try? JSONEncoder().encode([value]),
           let raw = (try? JSONSerialization.jsonObject(with: data)) as? [Any], let first = raw.first {
            values[key] = first
        } else {
            values[key] = nil
        }
        objectWillChange.send()
        save()
    }

    /// The same, without telling the interface: for what changes many times a second (the camera's picture being
    /// dragged), where nothing on screen depends on the value kept.
    func setQuietly<T: Codable>(_ key: String, _ value: T) {
        guard let data = try? JSONEncoder().encode([value]), let raw = (try? JSONSerialization.jsonObject(with: data)) as? [Any], let first = raw.first else { return }
        values[key] = first
        save()
    }

    /// A folder for files kept with the rest (an app's mocks): inside the project, or temporary during a review.
    func folder(_ path: String) -> URL {
        (current?.folder ?? scratch).appendingPathComponent(path, isDirectory: true)
    }

    // MARK: Files of the project's own

    /// Brings a file the project uses (a picture for the camera) inside the project, so the project is whole
    /// wherever it goes; answers where it now is. During a review the file is used where it lies.
    func adopt(_ file: URL, into path: String) -> URL {
        guard let current else { return file }
        let fm = FileManager.default
        let home = current.folder.appendingPathComponent(path, isDirectory: true)
        if file.standardizedFileURL.path.hasPrefix(home.standardizedFileURL.path + "/") { return file }
        try? fm.createDirectory(at: home, withIntermediateDirectories: true)
        var target = home.appendingPathComponent(file.lastPathComponent)
        var copy = 2
        while fm.fileExists(atPath: target.path) {
            if fm.contentsEqual(atPath: target.path, andPath: file.path) { return target }
            target = home.appendingPathComponent("\(file.deletingPathExtension().lastPathComponent) \(copy).\(file.pathExtension)")
            copy += 1
        }
        return (try? fm.copyItem(at: file, to: target)) == nil ? file : target
    }

    /// How a file is written down: by its place inside the project when it is in it, so it is found again on another Mac.
    func note(_ file: URL) -> String {
        guard let root = current?.folder.standardizedFileURL.path else { return file.path }
        let path = file.standardizedFileURL.path
        return path.hasPrefix(root + "/") ? String(path.dropFirst(root.count + 1)) : path
    }

    /// The file a note written by `note` stands for.
    func file(_ note: String) -> URL {
        note.hasPrefix("/") ? URL(fileURLWithPath: note) : (current?.folder ?? scratch).appendingPathComponent(note)
    }

    /// Writes down now what is waiting to be written, before the project's folder is read by something else.
    func flush() { write() }

    // Written a moment later, so typing does not write the file at every letter.
    private func save() {
        guard current != nil, !saving else { return }
        saving = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            self.saving = false
            self.write()
        }
    }

    private func write() {
        guard let current else { return }
        try? FileManager.default.createDirectory(at: current.folder, withIntermediateDirectories: true)
        let document: [String: Any] = ["nombre": current.name, "app": current.bundle, "valores": values]
        if let data = try? JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) {
            try? data.write(to: current.folder.appendingPathComponent("ambiente.json"), options: .atomic)
        }
    }

    private static func document(_ folder: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("ambiente.json")) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    // MARK: Projects

    private func scan() {
        let folders = (try? FileManager.default.contentsOfDirectory(at: Self.root, includingPropertiesForKeys: nil)) ?? []
        places = folders.compactMap { folder in
            // A folder with no app in it is not a project (what was kept before there were any is one such).
            guard let document = Self.document(folder), let bundle = document["app"] as? String, !bundle.isEmpty else { return nil }
            return Place(name: document["nombre"] as? String ?? bundle, folder: folder, bundle: bundle)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func project(for bundle: String) -> Place? { places.first { $0.bundle == bundle } }

    /// Another app was chosen: its project is opened if it has one, and otherwise a review starts from nothing.
    func use(bundle: String) {
        guard bundle != bundleInUse else { return }
        bundleInUse = bundle
        open(project(for: bundle))
    }

    private func open(_ place: Place?) {
        if current != nil { write() }
        current = place
        values = place.flatMap { Self.document($0.folder)?["valores"] as? [String: Any] } ?? [:]
        if place == nil { scratch = Self.freshScratch() }
        generation += 1
    }

    /// Saves the app in use as a project, which starts with everything set up for it in this review.
    @discardableResult
    func save(bundle: String, name: String) -> Place? {
        guard !bundle.isEmpty, current == nil, project(for: bundle) == nil else { return current }
        let fm = FileManager.default
        let folder = Self.root.appendingPathComponent(bundle, isDirectory: true)
        do {
            try fm.createDirectory(at: Self.root, withIntermediateDirectories: true)
            if fm.fileExists(atPath: folder.path) { try fm.trashItem(at: folder, resultingItemURL: nil) }
            // The review's files become the project's.
            if fm.fileExists(atPath: scratch.path) { try fm.copyItem(at: scratch, to: folder) }
            else { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        } catch { return nil }
        bringBack(bundle, into: folder)
        bundleInUse = bundle
        current = Place(name: name.isEmpty ? bundle : name, folder: folder, bundle: bundle)
        write()
        scan()
        generation += 1
        return current
    }

    /// Stops keeping an app: its project goes to the Trash (so a mistake can be undone) and the app is back to a review.
    func forget(_ place: Place) {
        if current == place {
            // Let go of it first: leaving a project writes it down, which would put it straight back.
            current = nil
            open(nil)
        }
        try? FileManager.default.trashItem(at: place.folder, resultingItemURL: nil)
        scan()
    }

    /// Takes in a project that came from someone else, already unpacked in `folder`. One there already for the
    /// same app goes to the Trash. Answers the project, or nil if the folder does not hold one.
    func install(from folder: URL) -> Place? {
        guard let document = Self.document(folder), let bundle = document["app"] as? String, !bundle.isEmpty,
              bundle.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else { return nil }
        let fm = FileManager.default
        let target = Self.root.appendingPathComponent(bundle, isDirectory: true)
        let inUse = current?.bundle == bundle
        // Let go of the one in use without writing it down: it is about to be replaced.
        if inUse { current = nil }
        do {
            try fm.createDirectory(at: Self.root, withIntermediateDirectories: true)
            if fm.fileExists(atPath: target.path) { try fm.trashItem(at: target, resultingItemURL: nil) }
            try fm.copyItem(at: folder, to: target)
        } catch { scan(); return nil }
        scan()
        if bundleInUse == bundle { open(project(for: bundle)) }
        return project(for: bundle)
    }

    /// What a project's file says, for one that is not in use (one being received).
    static func describe(_ folder: URL) -> (name: String, bundle: String)? {
        guard let document = document(folder), let bundle = document["app"] as? String, !bundle.isEmpty else { return nil }
        return (document["nombre"] as? String ?? bundle, bundle)
    }

    /// What Saguru had kept for this app before there were projects (its mocks, its favourite links, its camera
    /// permission) comes back with its project, unless the review already has its own.
    private func bringBack(_ bundle: String, into folder: URL) {
        let fm = FileManager.default
        let old = Self.root.appendingPathComponent("Anterior", isDirectory: true)
        let mocks = old.appendingPathComponent("mocks/\(bundle)", isDirectory: true), target = folder.appendingPathComponent("mocks/\(bundle)", isDirectory: true)
        if fm.fileExists(atPath: mocks.path), !fm.fileExists(atPath: target.path) {
            try? fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.copyItem(at: mocks, to: target)
        }
        for (key, value) in Self.document(old)?["valores"] as? [String: Any] ?? [:] where key.hasSuffix(".\(bundle)") && values[key] == nil {
            values[key] = value
        }
    }

    // MARK: What Saguru kept before there were projects

    /// Before projects, Saguru kept these things for good, wherever it was used. They are gathered once into a
    /// folder of their own, so nothing is lost: what belongs to an app comes back when that app is saved as a
    /// project, and the folder can be thrown away.
    private func keepWhatWasThere() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "ambiente.migrated") else { return }
        defaults.set(true, forKey: "ambiente.migrated")
        let fm = FileManager.default
        var old: [String: Any] = [:]
        let exact = ["push.title", "push.subtitle", "push.body", "push.badge", "push.sound", "push.data", "url",
                     "location.lat", "location.lon", "camera.images", "camera.image", "data.language", "data.region"]
        for (key, value) in defaults.dictionaryRepresentation() {
            guard exact.contains(key) || key.hasPrefix("links.favorites.") || key.hasPrefix("camera.permission.") else { continue }
            if JSONSerialization.isValidJSONObject([value]) { old[key] = value }
        }
        if let data = defaults.data(forKey: "statusBar"), let bar = try? JSONSerialization.jsonObject(with: data) { old["statusBar"] = bar }
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        let mocks = support?.appendingPathComponent("Saguru/mocks", isDirectory: true)
        let hasMocks = mocks.map { !((try? fm.contentsOfDirectory(atPath: $0.path)) ?? []).isEmpty } ?? false
        guard !old.isEmpty || hasMocks else { return }
        let folder = Self.root.appendingPathComponent("Anterior", isDirectory: true)
        guard !fm.fileExists(atPath: folder.path) else { return }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if hasMocks, let mocks { try? fm.copyItem(at: mocks, to: folder.appendingPathComponent("mocks", isDirectory: true)) }
        let document: [String: Any] = ["nombre": "Anterior", "valores": old]
        if let data = try? JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) {
            try? data.write(to: folder.appendingPathComponent("ambiente.json"), options: .atomic)
        }
    }
}

/// A value of a form that belongs to the project: kept with it, and gone with a review. Used like `@AppStorage`.
@propertyWrapper
struct Kept<Value: Codable>: DynamicProperty {
    @ObservedObject private var workspace = Workspace.shared
    private let key: String
    private let fallback: Value

    init(wrappedValue: Value, _ key: String) {
        self.key = key
        fallback = wrappedValue
    }

    var wrappedValue: Value {
        get { workspace.value(key) ?? fallback }
        nonmutating set { workspace.set(key, newValue) }
    }

    var projectedValue: Binding<Value> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

/// Always in sight in the panel's bar: whether what is being set up for the app will be kept. It opens the
/// same choices as the menu.
struct WorkspaceChip: View {
    @ObservedObject var workspace = Workspace.shared
    @ObservedObject var model: PanelModel

    var body: some View {
        Menu {
            ProjectChoices(model: model)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: workspace.current == nil ? "clock.arrow.circlepath" : "folder.fill").font(.system(size: 10, weight: .semibold))
                // The bar has room for the words only when the panel is at full size.
                if model.expanded {
                    Text(workspace.current == nil ? tr("Sin guardar") : tr("Proyecto")).font(.system(size: 11, weight: .medium)).lineLimit(1)
                }
            }
            .padding(.horizontal, model.expanded ? 8 : 6).frame(height: 22)
            .background(.white.opacity(0.08), in: Capsule())
            .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .tint(workspace.current == nil ? Color(nsColor: .systemGray) : Color(nsColor: .systemBlue))
        .help(workspace.current == nil ? tr("Revisión temporal: lo que configures para esta app no se guarda") : tr("Proyecto: lo que configures para esta app se guarda"))
        .accessibilityLabel(workspace.current == nil ? tr("Revisión temporal") : tr("Proyecto guardado"))
    }
}

/// The project's entry in Saguru's menu.
struct WorkspaceMenu: View {
    @ObservedObject var workspace = Workspace.shared
    @ObservedObject var model: PanelModel

    var body: some View {
        Menu(workspace.current == nil ? tr("Proyecto: sin guardar") : tr("Proyecto: guardado")) {
            ProjectChoices(model: model)
        }
    }
}

/// Saving the app in use as a project, or letting go of it.
struct ProjectChoices: View {
    @ObservedObject var workspace = Workspace.shared
    @ObservedObject var model: PanelModel

    var body: some View {
        if let current = workspace.current {
            Text(tr("%@ es un proyecto: lo que configures se guarda", current.name))
            Divider()
            Button("Compartir…") { model.shareProject() }
            Button("Mostrar en Finder") { NSWorkspace.shared.activateFileViewerSelecting([current.folder]) }
            Button("Dejar de guardar esta app…") { model.forgetProject() }
            Divider()
            Button("Recibir un proyecto…") { model.receiveProject() }
        } else if let app = model.app {
            Text(tr("Revisión temporal: nada se guarda"))
            Divider()
            Button(tr("Guardar %@ como proyecto", app.name)) { model.saveProject() }
            Button("Recibir un proyecto…") { model.receiveProject() }
        } else {
            Text("Elige una app")
            Button("Recibir un proyecto…") { model.receiveProject() }
        }
    }
}

/// On the app's own page, in so many words: whether what is set up for this app is kept, and how to change that.
struct ProjectCard: View {
    @ObservedObject var workspace = Workspace.shared
    @ObservedObject var model: PanelModel

    var body: some View {
        let saved = workspace.current != nil
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: saved ? "folder.fill" : "clock.arrow.circlepath")
                    .foregroundStyle(saved ? Color(nsColor: .systemBlue) : Color(nsColor: .systemOrange))
                Text(saved ? "Proyecto guardado" : "Revisión temporal").font(.headline)
            }
            Text(saved
                 ? "Lo que configures para esta app (notificaciones, enlaces, mocks, imágenes de cámara, barra de estado) se guarda y vuelve cada vez que la elijas."
                 : "Lo que configures para esta app (notificaciones, enlaces, mocks, imágenes de cámara, barra de estado) empieza con los valores por defecto y se olvida al cerrar Saguru o elegir otra app. Así no se acumulan datos de apps que solo revisas una vez.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if saved {
                Text("Las demás apps siguen empezando con los valores por defecto hasta que las guardes.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text("Se puede compartir: antes de exportarlo, Saguru te muestra los tokens y datos personales que lleva, y puede cambiar los tokens por uno de prueba.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Compartir…") { model.shareProject() }
                    Button("Mostrar en Finder") { if let folder = workspace.current?.folder { NSWorkspace.shared.activateFileViewerSelecting([folder]) } }
                    Button("Dejar de guardar…") { model.forgetProject() }
                }
                .controlSize(.small)
            } else {
                Text("Guárdala como proyecto para conservar lo que configures; lo que ya preparaste en esta revisión se guarda con ella.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Guardar como proyecto") { model.saveProject() }.buttonStyle(PrimaryButtonStyle())
                    Button("Recibir un proyecto…") { model.receiveProject() }.controlSize(.small)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((saved ? Color(nsColor: .systemBlue) : Color(nsColor: .systemOrange)).opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder((saved ? Color(nsColor: .systemBlue) : Color(nsColor: .systemOrange)).opacity(0.30)))
    }
}

extension PanelModel {
    func saveProject() {
        guard let app else { return }
        if Workspace.shared.save(bundle: app.bundleID, name: app.name) != nil { say(tr("%@ guardada como proyecto", app.name)) }
        else { say("No se pudo guardar el proyecto") }
    }

    func forgetProject() {
        guard let place = Workspace.shared.current else { return }
        let alert = NSAlert()
        alert.messageText = tr("¿Dejar de guardar %@?", place.name)
        alert.informativeText = tr("Su proyecto se va a la Papelera con todo lo que guarda (enlaces, mocks, notificaciones, imágenes de cámara) y la app vuelve a los valores por defecto.")
        alert.addButton(withTitle: tr("Dejar de guardar"))
        alert.addButton(withTitle: tr("Cancelar"))
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Workspace.shared.forget(place)
        say(tr("%@ ya no se guarda", place.name))
    }
}
