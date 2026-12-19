import SwiftUI
import UniformTypeIdentifiers

/// The destination can request either a file (Finder) or pixels (e.g. a message editor).
final class PNGPromise: NSFilePromiseProvider {
    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        super.writableTypes(for: pasteboard) + [.png]
    }
    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        if type == .png { return (userInfo as? PNGPayload)?.data }
        return super.pasteboardPropertyList(forType: type)
    }
}

final class PNGPayload: NSObject, NSFilePromiseProviderDelegate {
    let name: String
    let data: Data

    init(_ data: Data, name: String) {
        self.name = name
        self.data = data
    }
    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String
    {
        name
    }
    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
        completionHandler: @escaping (Error?) -> Void
    ) {
        do {
            try data.write(to: url, options: .withoutOverwriting)
            completionHandler(nil)
        } catch { completionHandler(error) }
    }
    func promise() -> PNGPromise {
        let promise = PNGPromise()
        promise.fileType = UTType.png.identifier
        promise.delegate = self
        promise.userInfo = self
        return promise
    }
}

struct ExportDrag: NSViewRepresentable {
    let store: Workspace
    func makeNSView(context: Context) -> DragView { DragView(store) }
    func updateNSView(_ view: DragView, context: Context) {}
}

final class DragView: NSView, NSDraggingSource {
    let store: Workspace
    private var origin: CGPoint?
    init(_ store: Workspace) {
        self.store = store
        super.init(frame: .zero)
        toolTip = "Drag a flattened PNG to Finder or another app"
    }
    required init?(coder: NSCoder) { fatalError() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) { origin = event.locationInWindow }
    override func mouseDragged(with event: NSEvent) {
        guard let start = origin, hypot(start.x - event.locationInWindow.x, start.y - event.locationInWindow.y) > 3
        else { return }
        origin = nil
        do {
            let image = try store.exportImage()
            let data = try image.encoded()
            let payload = PNGPayload(data, name: String(store.baseName.prefix(70)) + "-annotated.png")
            let drag = NSDraggingItem(pasteboardWriter: payload.promise())
            let scale = min(1, min(148 / image.pixelSize.width, 116 / image.pixelSize.height))
            let frame = NSRect(
                x: 0, y: 0, width: scale * image.pixelSize.width, height: scale * image.pixelSize.height)
            drag.setDraggingFrame(frame, contents: NSImage(cgImage: image, size: frame.size))
            beginDraggingSession(with: [drag], event: event, source: self)
        } catch { store.notify(error.localizedDescription) }
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext)
        -> NSDragOperation
    { .copy }
}
