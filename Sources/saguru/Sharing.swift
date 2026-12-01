import AppKit
import UniformTypeIdentifiers

/// Passing a project on: packing it into one file for someone else, and taking in one that was received.
///
/// A project is a folder, so sharing it is packing the folder. What matters is the moment before: a project fills
/// up from real use, and may hold what should not leave this Mac. So before anything is written, the project is
/// looked through (`ProjectLint`), what was found is shown, and the person says whether to go on. Their own
/// check can be added as a hook, which can also stop the export.
enum ProjectShare {
    static let fileExtension = "saguru"
    static var fileType: UTType { UTType(filenameExtension: fileExtension) ?? .zip }

    /// A program of the person's own that is asked before every export: `pre-export` in Saguru's hooks folder.
    /// It is run with the project's folder and a JSON file of what Saguru found; ending with anything but zero
    /// stops the export, and what it printed is shown as the reason.
    ///
    /// It lives outside every project on purpose: a project comes from other people, and nothing that comes
    /// with one is ever run.
    static var hook: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Saguru/hooks/pre-export")
    }

    struct HookAnswer {
        let allowed: Bool
        let said: String
    }

    /// Asks the hook, if there is one that can be run. Nil when there is none.
    static func askHook(project folder: URL, app: String, findings: [ProjectLint.Finding]) -> HookAnswer? {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: hook.path) else { return nil }
        let report = fm.temporaryDirectory.appendingPathComponent("saguru-hallazgos-\(UUID().uuidString).json")
        let list = findings.map { ["tipo": $0.kind, "lugar": $0.place, "muestra": $0.glimpse, "secreto": $0.secret] as [String: Any] }
        try? JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted]).write(to: report)
        defer { try? fm.removeItem(at: report) }

        let process = Process()
        process.executableURL = hook
        process.arguments = [folder.path, report.path]
        var environment = ProcessInfo.processInfo.environment
        environment["SAGURU_PROJECT"] = folder.path
        environment["SAGURU_APP"] = app
        environment["SAGURU_FINDINGS"] = "\(findings.count)"
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return HookAnswer(allowed: false, said: tr("No se pudo ejecutar el hook: %@", error.localizedDescription)) }
        // A hook that hangs must not hang the export with it.
        let limit = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 30, execute: limit)
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        limit.cancel()
        let said = String(decoding: output.prefix(4000), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return HookAnswer(allowed: process.terminationStatus == 0, said: said)
    }

    private static func ditto(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        let said = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SimError(description: String(decoding: said, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Packs a project's folder into one file.
    static func pack(_ folder: URL, to file: URL) throws {
        try? FileManager.default.removeItem(at: file)
        try ditto(["-c", "-k", "--norsrc", folder.path, file.path])
    }

    /// Unpacks a received file into a temporary folder and answers the folder that holds the project. Throws
    /// when it is not a project, or holds a link that points somewhere: a project is plain files and nothing else.
    static func unpack(_ file: URL) throws -> URL {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("saguru-recibido-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try ditto(["-x", "-k", file.path, folder.path])
        } catch {
            try? fm.removeItem(at: folder)
            throw SimError(description: tr("el archivo no se pudo abrir como proyecto"))
        }
        let walker = fm.enumerator(at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey])
        while let item = walker?.nextObject() as? URL {
            let values = try? item.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey])
            if values?.isSymbolicLink == true || (values?.isRegularFile != true && values?.isDirectory != true) {
                try? fm.removeItem(at: folder)
                throw SimError(description: tr("el archivo trae enlaces a otros lugares, y un proyecto no los lleva"))
            }
        }
        // Packed by hand in Finder, the project comes inside a folder of its own.
        var home = folder
        if Workspace.describe(home) == nil,
           let inner = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?.filter({ !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != "__MACOSX" }),
           inner.count == 1, Workspace.describe(inner[0]) != nil {
            home = inner[0]
        }
        guard Workspace.describe(home) != nil else {
            try? fm.removeItem(at: folder)
            throw SimError(description: tr("el archivo no es un proyecto de Saguru"))
        }
        return home
    }
}

extension PanelModel {
    /// Shares the project in use: looks through it first, asks, and only then writes the file.
    func shareProject() {
        let workspace = Workspace.shared
        guard let place = workspace.current else { return }
        workspace.flush()
        let findings = ProjectLint.scan(project: place.folder)

        if let answer = ProjectShare.askHook(project: place.folder, app: place.bundle, findings: findings), !answer.allowed {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = tr("Tu hook detuvo la exportación")
            alert.informativeText = answer.said.isEmpty ? tr("No dijo por qué.") : answer.said
            alert.addButton(withTitle: tr("Aceptar"))
            alert.addButton(withTitle: tr("Mostrar en Finder"))
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.activateFileViewerSelecting([place.folder]) }
            return
        }

        // With test data it is normal for a project to carry tokens, and for all of it to use the same one. So
        // this does not forbid: it shows what there is, reminds that a token from a server should be expired
        // by now, and offers to put one fixed test token in their place.
        var withTestTokens = false
        if !findings.isEmpty {
            let secrets = findings.filter(\.secret).count
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = tr("Revisa lo que lleva este proyecto")
            alert.informativeText = secrets > 0
                ? tr("Saguru encontró %@ datos de este tipo. Con datos de prueba es normal que viajen tokens; solo conviene que los que vinieron de un servidor ya hayan caducado. Si prefieres no compartirlos, Saguru puede cambiarlos por un token de prueba fijo, el mismo en todas partes, que no viene de ningún servidor.", "\(findings.count)")
                : tr("Saguru encontró %@ datos personales. No son secretos, pero quien reciba el proyecto los verá.", "\(findings.count)")
            alert.accessoryView = Self.list(findings)
            if secrets > 0 { alert.addButton(withTitle: tr("Compartir con tokens de prueba")) }
            alert.addButton(withTitle: tr("Compartir tal cual"))
            alert.addButton(withTitle: tr("Cancelar"))
            NSApp.activate(ignoringOtherApps: true)
            let answer = alert.runModal()
            if secrets > 0 {
                guard answer == .alertFirstButtonReturn || answer == .alertSecondButtonReturn else { return }
                withTestTokens = answer == .alertFirstButtonReturn
            } else {
                guard answer == .alertFirstButtonReturn else { return }
            }
        }

        let save = NSSavePanel()
        save.title = tr("Compartir proyecto")
        // The panel adds the extension itself.
        save.nameFieldStringValue = place.name
        save.allowedContentTypes = [ProjectShare.fileType]
        save.message = findings.isEmpty ? tr("Saguru no encontró datos sensibles en este proyecto.")
            : (withTestTokens ? tr("Los tokens y contraseñas se cambian por el token de prueba de Saguru. Tu proyecto no cambia.") : tr("Se comparte con lo que Saguru señaló."))
        NSApp.activate(ignoringOtherApps: true)
        guard save.runModal() == .OK, let file = save.url else { return }
        do {
            if withTestTokens {
                // On a copy: the project in use keeps what it has.
                let copy = FileManager.default.temporaryDirectory.appendingPathComponent("saguru-compartir-\(UUID().uuidString)", isDirectory: true)
                defer { try? FileManager.default.removeItem(at: copy) }
                try FileManager.default.copyItem(at: place.folder, to: copy)
                ProjectLint.sanitize(project: copy)
                try ProjectShare.pack(copy, to: file)
            } else {
                try ProjectShare.pack(place.folder, to: file)
            }
            say(tr("Proyecto guardado en %@", file.lastPathComponent))
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } catch {
            say(tr("No se pudo compartir: %@", "\(error)"))
        }
    }

    /// The findings as a list that can be read through and scrolled.
    private static func list(_ findings: [ProjectLint.Finding]) -> NSView {
        let text = NSMutableAttributedString()
        let body = NSFont.systemFont(ofSize: 12), strong = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let mono = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        for (index, finding) in findings.enumerated() {
            if index > 0 { text.append(NSAttributedString(string: "\n\n")) }
            text.append(NSAttributedString(string: (finding.secret ? "● " : "○ ") + tr(finding.kind),
                                           attributes: [.font: strong, .foregroundColor: finding.secret ? NSColor.systemRed : NSColor.systemOrange]))
            text.append(NSAttributedString(string: "\n" + finding.place, attributes: [.font: body, .foregroundColor: NSColor.labelColor]))
            text.append(NSAttributedString(string: "\n" + finding.glimpse, attributes: [.font: mono, .foregroundColor: NSColor.secondaryLabelColor]))
        }
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: min(260, CGFloat(findings.count) * 62 + 16)))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let view = NSTextView(frame: scroll.bounds)
        view.isEditable = false
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.autoresizingMask = [.width]
        view.textStorage?.setAttributedString(text)
        scroll.documentView = view
        return scroll
    }

    /// Takes in a project somebody shared: the file is chosen here unless one is given.
    func receiveProject(_ given: URL? = nil) {
        var file = given
        if file == nil {
            let open = NSOpenPanel()
            open.title = tr("Recibir un proyecto")
            open.allowedContentTypes = [ProjectShare.fileType, .zip]
            open.allowsMultipleSelection = false
            NSApp.activate(ignoringOtherApps: true)
            guard open.runModal() == .OK else { return }
            file = open.url
        }
        guard let file else { return }
        do {
            let folder = try ProjectShare.unpack(file)
            defer { try? FileManager.default.removeItem(at: folder) }
            guard let (name, bundle) = Workspace.describe(folder) else { return }
            if Workspace.shared.project(for: bundle) != nil {
                let alert = NSAlert()
                alert.messageText = tr("Ya tienes un proyecto de %@", name)
                alert.informativeText = tr("El que recibiste lo reemplaza. El tuyo se va a la Papelera, así que puedes recuperarlo.")
                alert.addButton(withTitle: tr("Cancelar"))
                alert.addButton(withTitle: tr("Reemplazar"))
                NSApp.activate(ignoringOtherApps: true)
                guard alert.runModal() == .alertSecondButtonReturn else { return }
            }
            guard Workspace.shared.install(from: folder) != nil else { say("No se pudo recibir el proyecto"); return }
            say(bundle == appID ? tr("Proyecto de %@ recibido", name) : tr("Proyecto de %@ recibido: elige esa app para usarlo", name))
        } catch {
            say(tr("No se pudo recibir: %@", "\(error)"))
        }
    }
}
