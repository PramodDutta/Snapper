import SwiftUI

struct CanvasHost: NSViewRepresentable {
    @ObservedObject var store: Workspace
    func makeNSView(context: Context) -> EditorScroll {
        EditorScroll(store)
    }
    func updateNSView(_ nsView: EditorScroll, context: Context) {
        nsView.refresh()
    }
}

final class EditorScroll: NSScrollView {
    private let sheet: DrawingView
    init(_ store: Workspace) {
        sheet = DrawingView(store)
        super.init(frame: .zero)
        hasHorizontalScroller = true
        hasVerticalScroller = true
        autohidesScrollers = true
        scrollerStyle = .overlay
        drawsBackground = false
        documentView = sheet
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        refresh()
    }
    func refresh() {
        let viewport = contentView.bounds.size
        guard viewport.width > 1 && viewport.height > 1 else { return }
        let layout = sheet.store.art.layout
        let size = layout.canvas.size
        let fit = min(max(1, viewport.width - 112) / size.width, max(1, viewport.height - 100) / size.height, 1)
        let scale = sheet.store.zoom.map { $0 * layout.output.width / size.width } ?? fit
        let width = size.width * scale
        let height = size.height * scale
        let extent = CGSize(
            width: max(viewport.width, ceil(width) + 48), height: max(viewport.height, ceil(height) + 48))
        let changed = sheet.scale != scale
        sheet.store.fitZoom = fit * size.width / layout.output.width
        sheet.scale = scale
        sheet.origin = CGPoint(x: floor((extent.width - width) / 2), y: floor((extent.height - height) / 2))
        if sheet.frame.size != extent { sheet.setFrameSize(extent) }
        if changed {
            contentView.scroll(
                to: CGPoint(x: (extent.width - viewport.width) / 2, y: (extent.height - viewport.height) / 2))
            reflectScrolledClipView(contentView)
        }
        sheet.updateCursor()
        sheet.needsDisplay = true
    }
    override func magnify(with event: NSEvent) {
        let factor = sheet.store.art.layout.canvas.width / sheet.store.art.layout.output.width
        let current = sheet.store.zoom ?? (sheet.scale * factor)
        sheet.store.zoom = max(0.05, min(6, current * (1 + event.magnification)))
    }
}

final class DrawingView: NSView {
    let store: Workspace
    var scale: CGFloat = 1
    var origin = CGPoint.zero
    private var draft: Mark?
    private var moving: Mark?
    private var anchor = CGPoint.zero
    private var dropping = false
    private var previousTool: Tool?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    init(_ store: Workspace) {
        self.store = store
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL, .png, .tiff])
        setAccessibilityLabel("Screenshot editor")
        setAccessibilityRole(.group)
    }
    required init?(coder: NSCoder) { fatalError() }
    func updateCursor() {
        if store.tool != previousTool {
            previousTool = store.tool
            window?.invalidateCursorRects(for: self)
        }
    }
    override func resetCursorRects() {
        if store.tool != .select { addCursorRect(visibleRect, cursor: store.tool == .text ? .iBeam : .crosshair) }
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setFillColor(Ink(0x131519).color.cgColor)
        ctx.fill(dirtyRect)
        ctx.setFillColor(Ink(0x2B2D33).color.cgColor)
        for x in stride(from: floor(dirtyRect.minX / 19) * 19, through: dirtyRect.maxX, by: 19) {
            for y in stride(from: floor(dirtyRect.minY / 19) * 19, through: dirtyRect.maxY, by: 19) {
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: 1.35, height: 1.35))
            }
        }
        var art = store.art
        if let draft {
            if let i = art.marks.firstIndex(where: { $0.id == draft.id }) {
                art.marks[i] = draft
            } else {
                art.marks.append(draft)
            }
        }
        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.scaleBy(x: scale, y: scale)
        if art.style.background != .none {
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: -7), blur: 24, color: NSColor.black.withAlphaComponent(0.39).cgColor)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fill(art.layout.canvas)
            ctx.restoreGState()
        }
        art.draw(on: ctx, selected: store.selection)
        if art.style.background == .none {
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
            ctx.setLineWidth(1 / scale)
            ctx.stroke(art.layout.canvas.insetBy(dx: -0.5 / scale, dy: -0.5 / scale))
        }
        ctx.restoreGState()
        if dropping {
            ctx.setFillColor(Ink.mint.color.withAlphaComponent(0.08).cgColor)
            ctx.fill(visibleRect)
            ctx.setStrokeColor(Ink.mint.color.cgColor)
            ctx.setLineWidth(3)
            ctx.stroke(visibleRect.insetBy(dx: 3, dy: 3))
        }
    }
    func point(_ event: NSEvent) -> CGPoint {
        let local = convert(event.locationInWindow, from: nil)
        let r = store.art.layout.content
        return CGPoint(x: (local.x - origin.x) / scale - r.minX, y: (local.y - origin.y) / scale - r.minY)
    }
    func hit(_ point: CGPoint) -> Mark? {
        let tolerance = 6 / scale
        return store.art.marks.reversed().first { mark in
            let gap = mark.weight + tolerance
            guard mark.frame.insetBy(dx: -gap, dy: -gap).contains(point) else { return false }
            if mark.kind == .arrow {
                let a = mark.start
                let b = mark.end
                let dx = b.x - a.x
                let dy = b.y - a.y
                let t = min(1, max(0, ((point.x - a.x) * dx + (point.y - a.y) * dy) / max(1, dx * dx + dy * dy)))
                return hypot(point.x - a.x - t * dx, point.y - a.y - t * dy) <= gap
            }
            return true
        }
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = point(event)
        draft = nil
        moving = nil
        anchor = p
        guard store.art.source.image.pixelRect.contains(p) else {
            store.selection = nil
            let clip = store.art.layout.content
            if event.clickCount == 2
                && !store.art.layout.canvas.contains(CGPoint(x: p.x + clip.minX, y: p.y + clip.minY))
            {
                store.copyImage(close: true)
            }
            return
        }
        let kind = store.tool
        var mark = Mark(kind: kind, start: p, end: p, color: store.ink, weight: store.weight)
        switch kind {
        case .select:
            guard var found = hit(p) else {
                store.selection = nil
                return
            }
            store.selection = found.id
            store.ink = found.color
            store.weight = found.weight
            if event.clickCount == 2 && found.kind == .text {
                if let text = store.prompt("Edit annotation", initial: found.label, ok: "Update") {
                    found.label = text
                    store.changeMark(found)
                }
            } else {
                moving = found
            }
        case .pin:
            store.placePin(at: p)
        case .text:
            if let value = store.prompt("Add text", hint: "Annotation") {
                mark.label = value
                store.addMark(mark)
            }
        default:
            mark.oval = event.modifierFlags.contains(.option)
            draft = mark
        }
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        let raw = point(event)
        let rect = store.art.source.image.pixelRect
        let p = CGPoint(x: min(max(0, raw.x), rect.width), y: min(max(0, raw.y), rect.height))
        if let moving {
            draft = moving.moved(p.x - anchor.x, p.y - anchor.y)
        } else if draft != nil {
            draft?.end = p
            if draft?.kind == .pen { draft?.path.append(p) }
        }
        needsDisplay = true
        autoscroll(with: event)
    }
    override func mouseUp(with event: NSEvent) {
        defer {
            moving = nil
            draft = nil
            needsDisplay = true
        }
        guard let draft else { return }
        if moving != nil {
            store.changeMark(draft)
            return
        }
        if draft.kind == .crop {
            store.crop(draft.bounds)
            return
        }
        if [.box, .redact].contains(draft.kind) && min(draft.bounds.width, draft.bounds.height) < 1 { return }
        if draft.kind == .pen || hypot(draft.bounds.width, draft.bounds.height) * scale > 2 { store.addMark(draft) }
    }
    override func cancelOperation(_ sender: Any?) {
        moving = nil
        draft = nil
        store.selection = nil
        store.tool = .select
        needsDisplay = true
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let mark = hit(point(event)) else { return }
        store.tool = .select
        store.selection = mark.id
        let menu = NSMenu()
        menu.addItem(withTitle: "Delete \(mark.kind.rawValue)", action: #selector(removeMark), keyEquivalent: "")
            .target = self
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc private func removeMark() { store.removeSelected() }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        dropping = true
        needsDisplay = true
        return .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) {
        dropping = false
        needsDisplay = true
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        dropping = false
        needsDisplay = true
        store.importPasteboard(sender.draggingPasteboard)
        return true
    }
}
