import SwiftUI

/// Render the bundled demo into the documentation without reading the screen or clipboard.
@main
struct Preview {
    @MainActor static func main() throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.prohibited)
        application.appearance = NSAppearance(named: .darkAqua)
        let store = Workspace()
        let rect = NSRect(x: 0, y: 0, width: 1300, height: 814)
        let view = NSHostingView(rootView: Editor(store: store))
        view.sizingOptions = []
        view.safeAreaRegions = []
        view.frame = rect
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = application.appearance
        window.contentView = view
        store.window = window
        window.layoutIfNeeded()
        view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: rect) else {
            throw SnapError("Could not render the demo editor.")
        }
        view.cacheDisplay(in: rect, to: rep)
        guard let preview = rep.representation(using: .png, properties: [:]) else {
            throw SnapError("Could not encode the demo editor.")
        }
        let docs = URL(fileURLWithPath: "docs", isDirectory: true)
        let demo = docs.appendingPathComponent("demo", isDirectory: true)
        try FileManager.default.createDirectory(at: demo, withIntermediateDirectories: true)
        try preview.write(to: docs.appendingPathComponent("editor.png"), options: .atomic)
        try store.exportImage().encoded().write(to: demo.appendingPathComponent("evidence.png"), options: .atomic)
        try store.markdown(attachment: true).write(
            to: demo.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)
        print("Updated the sample editor, report and PNG in docs/")
    }
}
