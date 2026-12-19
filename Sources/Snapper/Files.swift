import AppKit
import UniformTypeIdentifiers

extension UTType {
    static let snapper = UTType(exportedAs: "com.thetestingacademy.snapper.project", conformingTo: .data)
}

enum Capture: String, CaseIterable {
    case region = "Capture Area"
    case window = "Capture Window"
    case screen = "Capture Main Screen"
    case delayed = "Main Screen in 5 Seconds"
    var arguments: [String] {
        switch self {
        case .region: return ["-i"]
        case .window: return ["-i", "-W", "-o"]
        case .screen, .delayed: return ["-m"]
        }
    }
    var shortcut: String {
        switch self {
        case .region: return "4"
        case .window: return "5"
        case .screen: return "3"
        case .delayed: return ""
        }
    }
}

enum Evidence {
    static func write(png: Data, markdown: String, folder: URL) throws {
        let files = FileManager.default
        let temp = folder.deletingLastPathComponent().appendingPathComponent(".snapper-" + UUID().uuidString)
        try files.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: temp) }
        try png.write(to: temp.appendingPathComponent("evidence.png"))
        try markdown.write(to: temp.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)
        try files.moveItem(at: temp, to: folder)
    }
}

extension Workspace {
    func confirmReplace() -> Bool {
        guard dirty else { return true }
        let panel = NSAlert()
        panel.messageText = "Keep your edits to “\(name)”?"
        panel.informativeText =
            "Save a private project to edit it later. It includes the original, unredacted screenshot."
        panel.addButton(withTitle: "Save Project…")
        panel.addButton(withTitle: "Cancel")
        panel.addButton(withTitle: "Discard Edits").hasDestructiveAction = true
        switch panel.runModal() {
        case .alertFirstButtonReturn: return saveProject()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }
    var baseName: String { name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-") }
    func loadImage(_ image: CGImage, name: String) {
        // Pixel-faithful styling is the default for new evidence.
        load(Composition(source: Source(image), style: .plain), name: name)
    }
    func showExample() {
        guard confirmReplace() else { return }
        load(Example.art, name: "Checkout", example: true)
    }
    func chooseImage(_ label: String, projects: Bool = false) -> URL? {
        let panel = NSOpenPanel()
        panel.message = label
        panel.allowedContentTypes = projects ? [.image, .snapper] : [.image]
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }
    func openImage() {
        if let url = chooseImage("Open a screenshot or a Snapper project", projects: true) { open(url) }
    }
    func open(_ url: URL) {
        guard url.isFileURL else { return }
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            let name = url.deletingPathExtension().lastPathComponent
            if url.pathExtension.lowercased() == "snapper" {
                let project = try PropertyListDecoder().decode(Project.self, from: data)
                let art = try project.restore()
                guard confirmReplace() else { return }
                load(art, name: name, project: project, url: url)
            } else {
                let image = try CGImage.load(data)
                guard confirmReplace() else { return }
                loadImage(image, name: name)
            }
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
        } catch { alert("Can’t open “\(url.lastPathComponent)”", detail: error.localizedDescription) }
    }
    func chooseBaseline() {
        guard let url = chooseImage("Select a baseline with the same pixel dimensions as the source") else { return }
        readBaseline(url)
    }
    func readBaseline(_ url: URL) {
        do { compare(try .load(Data(contentsOf: url, options: .mappedIfSafe)), name: url.lastPathComponent) } catch {
            alert(error.localizedDescription)
        }
    }
    func choosePhoto() {
        guard let url = chooseImage("Choose a background photo") else { return }
        do {
            background(.photo, photo: try .load(Data(contentsOf: url, options: .mappedIfSafe), maxSide: 4096))
        } catch { alert(error.localizedDescription) }
    }
    func importPasteboard(_ board: NSPasteboard = .general) {
        if let url =
            (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first
        {
            open(url)
            return
        }
        guard
            let data = board.data(forType: .png) ?? board.data(forType: .tiff)
                ?? NSImage(pasteboard: board)?.tiffRepresentation
        else {
            alert("No image found", detail: "Copy an image or a file in Finder, then paste again.")
            return
        }
        do {
            let image = try CGImage.load(data)
            guard confirmReplace() else { return }
            loadImage(image, name: "Pasted screenshot")
        } catch { alert(error.localizedDescription) }
    }

    func exportImage(flatten: Bool = false) throws -> CGImage {
        guard canExport else {
            throw SnapError(
                "Finish the scan or comparison before exporting. If a scan failed, retry or turn it off and review the image manually."
            )
        }
        return try art.render(flatten: flatten)
    }
    func copyImage(close: Bool = false) {
        do {
            let data = try exportImage().encoded()
            let board = NSPasteboard.general
            board.clearContents()
            guard board.setData(data, forType: .png) else { throw SnapError("Couldn’t copy this image.") }
            notify("Image copied")
            if close {
                if projectURL == nil && savedReport == report { dirty = false }
                window?.orderOut(nil)
            }
        } catch { alert(error.localizedDescription) }
    }
    func copyString(_ value: String, message: String) {
        let board = NSPasteboard.general
        board.clearContents()
        if board.setString(value, forType: .string) { notify(message) }
    }
    func copyText() {
        guard !reading else { return }
        do {
            let image = try exportImage()
            let readRevision = revision
            reading = true
            Task {
                defer { reading = false }
                do {
                    let lines = try await Task.detached(priority: .userInitiated) { try TextLine.read(image) }.value
                    guard revision == readRevision else {
                        notify("Image changed. Run text recognition again.")
                        return
                    }
                    if lines.isEmpty {
                        notify("No readable text found")
                    } else {
                        copyString(lines.map(\.text).joined(separator: "\n"), message: "Visible text copied")
                    }
                } catch { alert(error.localizedDescription) }
            }
        } catch { alert(error.localizedDescription) }
    }
    func save(as type: UTType? = nil) {
        let format: UTType =
            type ?? (["jpg", "jpeg"].contains(outputURL?.pathExtension.lowercased() ?? "") ? .jpeg : .png)
        var target = outputURL
        if type != nil || target == nil {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [format]
            panel.nameFieldStringValue = baseName + "-annotated." + (format == .jpeg ? "jpg" : "png")
            guard panel.runModal() == .OK, let url = panel.url else { return }
            target = url
        }
        guard let target else { return }
        do {
            try exportImage(flatten: format == .jpeg).encoded(format).write(to: target, options: .atomic)
            outputURL = target
            if projectURL == nil && savedReport == report { dirty = false }
            notify("Saved \(target.lastPathComponent)")
        } catch { alert("Couldn’t save the screenshot", detail: error.localizedDescription) }
    }

    @discardableResult func saveProject() -> Bool {
        guard !scanning && !scanError else {
            alert("Finish the privacy scan before saving the project.")
            return false
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.snapper]
        panel.nameFieldStringValue = (projectURL?.deletingPathExtension().lastPathComponent ?? baseName) + ".snapper"
        panel.directoryURL = projectURL?.deletingLastPathComponent()
        panel.message =
            "Private project • Includes the original unredacted image and notes. Baselines are session-only. Share a flattened PNG or QA bundle instead."
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        do {
            let project = try Project(art, report: report, autoRedact: autoRedact, options: options)
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            try encoder.encode(project).write(to: url, options: .atomic)
            projectURL = url
            savedReport = report
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            dirty = false
            notify("Project saved")
            return true
        } catch {
            alert(error.localizedDescription)
            return false
        }
    }

    func markdown(attachment: Bool) -> String {
        report.markdown(size: art.source.image.pixelSize, comparison: diff?.summary, attachment: attachment)
    }
    func exportReport() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.message =
            "Create a folder with the flattened screenshot and Markdown report. Review the image and your notes for private information before sharing."
        panel.prompt = "Export Here"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let folder = url.appendingPathComponent("QA " + baseName.prefix(60) + " " + stamp.string(from: Date()))
        do {
            try Evidence.write(png: exportImage().encoded(), markdown: markdown(attachment: true), folder: folder)
            if projectURL == nil {
                savedReport = report
                dirty = false
            }
            NSWorkspace.shared.activateFileViewerSelecting([folder])
            notify("Report and screenshot exported")
        } catch { alert("Couldn’t export the report", detail: error.localizedDescription) }
    }
    func share() {
        guard let view = window?.contentView else { return }
        do {
            let image = try exportImage()
            let picker = NSSharingServicePicker(items: [NSImage(cgImage: image, size: image.pixelSize)])
            picker.show(
                relativeTo: NSRect(
                    x: view.bounds.maxX - 45, y: view.isFlipped ? 36 : view.bounds.maxY - 36, width: 25, height: 10),
                of: view, preferredEdge: .minY)
        } catch { alert(error.localizedDescription) }
    }

    func capture(_ kind: Capture) {
        guard !capturing, NSApp.modalWindow == nil else { return }
        if dirty { present() }
        guard confirmReplace() else { return }
        if !CGPreflightScreenCaptureAccess() && !CGRequestScreenCaptureAccess() {
            permissionAlert()
            return
        }
        capturing = true
        NSApp.hide(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + (kind == .delayed ? 5.0 : 0.32)) { [self] in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let url = dir.appendingPathComponent("capture.png")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-x", "-t", "png"] + kind.arguments + [url.path]
            process.terminationHandler = { task in
                DispatchQueue.main.async {
                    defer { try? FileManager.default.removeItem(at: dir) }
                    self.capturing = false
                    self.present()
                    if FileManager.default.fileExists(atPath: url.path) {
                        do {
                            let image = try CGImage.load(Data(contentsOf: url))
                            let stamp = DateFormatter()
                            stamp.dateFormat = "yyyy-MM-dd HH.mm.ss"
                            self.loadImage(image, name: "Capture " + stamp.string(from: Date()))
                        } catch { self.alert(error.localizedDescription) }
                    } else if kind == .region || kind == .window {
                        self.notify("Capture cancelled")
                    } else {
                        self.alert(
                            "Capture failed", detail: "Check Screen Recording permission and relaunch Snapper.")
                    }
                }
            }
            do {
                try FileManager.default.createDirectory(
                    at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                try process.run()
            } catch {
                try? FileManager.default.removeItem(at: dir)
                capturing = false
                present()
                alert(error.localizedDescription)
            }
        }
    }
    func present() {
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    private func permissionAlert() {
        present()
        let panel = NSAlert()
        panel.messageText = "Allow screen capture for Snapper"
        panel.informativeText =
            "Enable Snapper under Privacy & Security → Screen & System Audio Recording, then quit and reopen the app. You can also open, paste or drop a screenshot."
        panel.addButton(withTitle: "Open System Settings")
        panel.addButton(withTitle: "Later")
        if panel.runModal() == .alertFirstButtonReturn,
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
        {
            NSWorkspace.shared.open(url)
        }
    }
}
