import AppKit
import SwiftUI

struct Project: Codable {
    let version: Int
    let image: Data
    let photo: Data?
    let marks: [Mark]
    let style: Style
    let report: Report
    let autoRedact: Bool
    let masks: [CGRect]
    let options: ScanOptions

    init(_ art: Composition, report: Report, autoRedact: Bool, options: ScanOptions) throws {
        version = 1
        image = try art.source.image.encoded()
        photo = try art.photo?.encoded()
        marks = art.marks
        style = art.style
        self.report = report
        self.autoRedact = autoRedact
        self.options = options
        masks = autoRedact ? art.masks : []
    }

    func restore() throws -> Composition {
        guard version == 1, (1...32768).contains(style.width), (1...32768).contains(style.height),
            [style.padding, style.inset, style.radius, style.shadow].allSatisfy({ (0...4096).contains($0) }),
            marks.allSatisfy({ (0.1...256).contains($0.weight) }),
            style.background != .photo || photo != nil
        else {
            throw SnapError("This project is damaged or uses an unsupported format.")
        }
        return try Composition(
            source: Source(.load(image)), style: style, marks: marks,
            photo: photo.map { try .load($0) }, masks: autoRedact ? masks : [])
    }
}

struct Edit {
    let source: Source
    let style: Style
    let marks: [Mark]
    let photo: CGImage?
    let steps: String?
    let masks: [CGRect]
    let scanOptions: ScanOptions?
    init(_ art: Composition, steps: String?, scanOptions: ScanOptions?) {
        self.steps = steps
        masks = art.masks
        self.scanOptions = scanOptions
        source = art.source
        style = art.style
        marks = art.marks
        photo = art.photo
    }
}

@MainActor final class Workspace: ObservableObject {
    weak var window: NSWindow?
    private(set) var revision = UUID()
    @Published var art = Example.art { didSet { revision = UUID() } }
    @Published var name = "Checkout"
    @Published var example = true
    @Published var panel = Panel.report
    @Published var placingStep: Int?
    @Published var tool = Tool.select {
        didSet {
            if tool != .select { selection = nil }
            if tool != .pin { placingStep = nil }
        }
    }
    @Published var selection: UUID?
    @Published var ink = Ink.pink
    @Published var weight = 5.0
    var fitZoom: CGFloat = 1
    func zoomBy(_ factor: CGFloat) { zoom = max(0.01, min(6, (zoom ?? fitZoom) * factor)) }
    @Published var zoom: CGFloat? = nil
    @Published var report = Example.report { didSet { if oldValue != report { dirty = true } } }
    @Published var presets: [Preset] = []
    @Published var presetID: UUID?
    @Published var toast: String?
    @Published var dirty = false
    var savedReport = Example.report
    @Published var canUndo = false
    @Published var canRedo = false
    @Published var capturing = false
    @Published var autoRedact = false
    @Published var options = ScanOptions()
    @Published var scanning = false
    @Published var scanError = false
    @Published var reading = false
    @Published var comparing = false
    @Published var diff: Difference?
    @Published var baselineName: String?
    @Published var tolerance = 10.0
    @Published var highlight = true { didSet { art.difference = highlight ? diff?.mask : nil } }

    private var baseline: CGImage?
    private var comparisonID = UUID()
    private var scanID = UUID()
    private var toastID = UUID()
    private var undoStack: [Edit] = []
    private var redoStack: [Edit] = []
    private var styleChange: Date = .distantPast
    private var styleKey: String?
    var outputURL: URL?
    var projectURL: URL?
    var allPresets: [Preset] { Style.presets + presets }
    var style: Style {
        get { art.style }
        set {
            guard style != newValue else { return }
            let key = changedField(newValue)
            if key == nil || key != styleKey || Date().timeIntervalSince(styleChange) > 0.6 { checkpoint() }
            styleChange = Date()
            styleKey = key
            art.style = newValue
            if newValue.background != .photo && newValue.background != .desktop { art.photo = nil }
            presetID = nil
        }
    }
    private func changedField(_ new: Style) -> String? {
        if new.padding != style.padding { return "padding" }
        if new.inset != style.inset { return "inset" }
        if new.radius != style.radius { return "radius" }
        if new.shadow != style.shadow { return "shadow" }
        if new.signature != style.signature { return "signature" }
        if new.fill != style.fill { return "fill" }
        if new.insetColor != style.insetColor { return "insetColor" }
        return nil
    }
    var sizeText: String {
        let s = art.layout.output
        return "\(Int(s.width)) × \(Int(s.height)) px"
    }
    var canExport: Bool { !scanning && !scanError && !(comparing && highlight) }
    var redactionStatus: String {
        if scanning { return "Scanning…" }
        if scanError { return "Scan failed" }
        return autoRedact ? "\(art.masks.count) found" : ""
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: "styles"),
            let saved = try? JSONDecoder().decode([Preset].self, from: data)
        {
            presets = saved
        }
        presetID = Style.presets.first?.id
    }

    func notify(_ text: String) {
        let id = UUID()
        toastID = id
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.toastID == id { self?.toast = nil }
        }
    }

    func alert(_ message: String, detail: String = "") {
        let panel = NSAlert()
        panel.messageText = message
        panel.informativeText = detail
        panel.runModal()
    }

    func prompt(_ message: String, initial: String = "", hint: String = "", ok: String = "Add") -> String? {
        let panel = NSAlert()
        panel.messageText = message
        let input = NSTextField(string: initial)
        input.frame = NSRect(x: 0, y: 0, width: 340, height: 26)
        input.placeholderString = hint
        panel.accessoryView = input
        panel.addButton(withTitle: ok)
        panel.addButton(withTitle: "Cancel")
        panel.window.initialFirstResponder = input
        guard panel.runModal() == .alertFirstButtonReturn else { return nil }
        let value = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private func snapshot(_ includeSteps: Bool) -> Edit {
        Edit(
            art, steps: includeSteps ? report.steps : nil,
            scanOptions: autoRedact && !scanning && !scanError ? options : nil)
    }
    func checkpoint(steps: Bool = false) {
        undoStack.append(snapshot(steps))
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
        canUndo = true
        canRedo = false
        dirty = true
        styleKey = nil
    }
    func undo(_ redo: Bool = false) {
        let snapshot = redo ? redoStack.popLast() : undoStack.popLast()
        guard let snapshot else { return }
        let inverse = self.snapshot(snapshot.steps != nil)
        if redo { undoStack.append(inverse) } else { redoStack.append(inverse) }
        if let steps = snapshot.steps {
            report.steps = steps
            tool = .select
        }
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
        selection = nil
        styleKey = nil
        let changed = art.source.id != snapshot.source.id
        art.source = snapshot.source
        art.marks = snapshot.marks
        art.style = snapshot.style
        art.photo = snapshot.photo
        presetID = allPresets.first(where: { $0.style == snapshot.style })?.id
        if changed {
            if autoRedact && snapshot.scanOptions == options {
                scanID = UUID()
                scanning = false
                scanError = false
                art.masks = snapshot.masks
            } else if autoRedact {
                scan(true)
            }
            clearDiff()
            zoom = nil
        }
        dirty = true
    }

    func load(
        _ composition: Composition, name: String, example: Bool = false, project: Project? = nil, url: URL? = nil
    ) {
        scanID = UUID()
        scanning = false
        scanError = false
        art = composition
        self.name = name
        self.example = example
        report = project?.report ?? (example ? Example.report : Report())
        savedReport = report
        options = project?.options ?? ScanOptions()
        autoRedact = project?.autoRedact ?? false
        tool = .select
        selection = nil
        zoom = nil
        undoStack.removeAll()
        redoStack.removeAll()
        canUndo = false
        canRedo = false
        styleKey = nil
        outputURL = nil
        projectURL = project == nil ? nil : url
        presetID = allPresets.first(where: { $0.style == composition.style })?.id
        clearDiff()
        dirty = false
        toast = nil
        window?.title = "Snapper — " + name
    }

    func addMark(_ mark: Mark) {
        checkpoint()
        art.marks.append(mark)
        selection = nil
    }
    func changeMark(_ mark: Mark) {
        guard let index = art.marks.firstIndex(where: { $0.id == mark.id }),
            art.marks[index] != mark
        else { return }
        checkpoint()
        art.marks[index] = mark
    }
    func removeSelected() {
        guard let selection, art.marks.contains(where: { $0.id == selection }) else { return }
        checkpoint()
        art.marks.removeAll { $0.id == selection }
        self.selection = nil
    }
    func setInk(_ value: Ink) {
        ink = value
        if var m = art.marks.first(where: { $0.id == selection }), m.kind != .redact {
            m.color = value
            changeMark(m)
        }
    }
    func setWeight(_ value: Double) {
        weight = value
        if var m = art.marks.first(where: { $0.id == selection }), m.kind != .redact {
            m.weight = value
            changeMark(m)
        }
    }
    func crop(_ rect: CGRect) {
        let area = rect.integral.intersection(art.source.image.pixelRect)
        guard area.width >= 4, area.height >= 4, let image = art.source.image.cropping(to: area) else { return }
        checkpoint()
        art.source = Source(image)
        art.marks = art.marks.filter { $0.frame.insetBy(dx: -$0.weight, dy: -$0.weight).intersects(area) }
            .map { $0.moved(-area.minX, -area.minY) }
        // Translate existing protections even when only part of a sensitive line remains.
        art.masks = art.masks.compactMap { box in
            let clipped = area.intersection(box)
            return clipped.isEmpty ? nil : clipped.offsetBy(dx: -area.minX, dy: -area.minY)
        }
        if autoRedact && (scanning || scanError) { scan(true) }
        clearDiff()
        zoom = nil
        tool = .select
    }

    func scan(_ enabled: Bool) {
        scanID = UUID()
        let id = scanID
        let options = options
        let image = art.source.image
        scanning = enabled
        autoRedact = enabled
        art.masks = []
        scanError = false
        dirty = true
        guard enabled else { return }
        Task {
            do {
                let masks = try await Task.detached(priority: .userInitiated) {
                    try TextLine.read(image).filter { options.matches($0.text) }.map(\.rect)
                }.value
                guard id == scanID else { return }
                art.masks = masks
                scanning = false
                notify(
                    "Covered \(masks.count) matching \(masks.count == 1 ? "line" : "lines"). Check for missed details."
                )
            } catch {
                guard id == scanID else { return }
                scanning = false
                scanError = true
                alert(
                    "Text recognition failed",
                    detail: "Retry the scan or turn it off and use manual redaction.\n" + error.localizedDescription)
            }
        }
    }

    func clearDiff() {
        comparisonID = UUID()
        baseline = nil
        baselineName = nil
        diff = nil
        art.difference = nil
        comparing = false
    }
    func compare(_ image: CGImage? = nil, name: String? = nil) {
        if let image {
            guard image.pixelSize == art.source.image.pixelSize else {
                alert(
                    "Baseline size mismatch",
                    detail:
                        "Expected \(art.source.image.width) × \(art.source.image.height) px. Selected \(image.width) × \(image.height) px."
                )
                return
            }
            baseline = image
            baselineName = name
            highlight = true
        }
        guard let baseline else { return }
        let source = art.source.image
        let limit = Int(tolerance)
        let id = UUID()
        comparisonID = id
        diff = nil
        art.difference = nil
        comparing = true
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try Difference.compare(source, to: baseline, tolerance: limit)
                }.value
                guard comparisonID == id else { return }
                diff = result
                comparing = false
                art.difference = highlight ? result.mask : nil
            } catch {
                guard comparisonID == id else { return }
                clearDiff()
                alert(error.localizedDescription)
            }
        }
    }

    func apply(_ preset: Preset) {
        checkpoint()
        art.style = preset.style
        art.photo = preset.style.background == .desktop ? desktopImage() : nil
        presetID = preset.id
    }
    func savePreset() {
        guard style.background != .photo else {
            alert("Save a project to keep a custom background image.")
            return
        }
        guard let name = prompt("Save style preset", hint: "Preset name", ok: "Save") else { return }
        let preset = Preset(name: name, style: style)
        presets.append(preset)
        presetID = preset.id
        persistPresets()
    }
    func deletePreset() {
        guard let id = presetID, presets.contains(where: { $0.id == id }) else { return }
        presets.removeAll { $0.id == id }
        presetID = nil
        persistPresets()
    }
    private func persistPresets() {
        UserDefaults.standard.set(try? JSONEncoder().encode(presets), forKey: "styles")
    }
    func desktopImage() -> CGImage? {
        guard let screen = window?.screen ?? NSScreen.main,
            let url = NSWorkspace.shared.desktopImageURL(for: screen),
            let data = try? Data(contentsOf: url, options: .mappedIfSafe)
        else { return nil }
        return try? .load(data, maxSide: 4096)
    }
    func background(_ type: Backdrop, photo: CGImage? = nil) {
        checkpoint()
        if style.background == .none && style.padding == 0 && type != .none {
            art.style.padding = min(120, max(12, (art.source.image.pixelSize.width * 0.08).rounded()))
        }
        art.style.background = type
        art.photo = type == .desktop ? desktopImage() : photo
        presetID = nil
        if type == .desktop && art.photo == nil { notify("Desktop unavailable • Using mountain illustration") }
    }
}
