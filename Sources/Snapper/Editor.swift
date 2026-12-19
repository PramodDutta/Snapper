import SwiftUI
import UniformTypeIdentifiers

enum Panel: String, CaseIterable {
    case report = "Report"
    case compare = "Compare"
    case style = "Style"
    var symbol: String {
        switch self {
        case .report: return "doc.text"
        case .compare: return "rectangle.split.2x1"
        case .style: return "slider.horizontal.3"
        }
    }
}

extension Color {
    static let aqua = Color(nsColor: Ink.mint.color)
    static let surface = Color(nsColor: Ink(0x1C1F24).color)
    static let workspace = Color(nsColor: Ink(0x131519).color)
    static let ink = Color(nsColor: Ink(0x0E2822).color)
    static let subtle = Color(nsColor: Ink(0xA5AAB4).color)
    static let quiet = Color.white.opacity(0.063)
    static let line = Color.white.opacity(0.105)
    static let coral = Color(nsColor: Ink(0xFF8488).color)
}

struct Hairline: View {
    var vertical = false
    var body: some View {
        Rectangle().fill(Color.line).frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}

extension View {
    func controlBox(primary: Bool = false) -> some View {
        self.font(.system(size: 13, weight: .semibold))
            .foregroundStyle(primary ? Color.ink : Color.primary)
            .padding(.horizontal, 13).frame(height: 32)
            .background(primary ? Color.aqua : Color.quiet, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(primary ? Color.clear : Color.line))
            .contentShape(Rectangle())
    }
}

struct Editor: View {
    @ObservedObject var store: Workspace
    var body: some View {
        VStack(spacing: 0) {
            Header(store: store)
            Hairline()
            HStack(spacing: 0) {
                ToolRail(store: store)
                Hairline(vertical: true)
                VStack(spacing: 0) {
                    ZStack(alignment: .bottom) {
                        CanvasHost(store: store)
                        if store.zoom == nil || store.toast != nil {
                            Text(store.toast ?? hint)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(store.toast == nil ? Color.subtle : Color.ink)
                                .padding(.horizontal, 12).frame(height: 28)
                                .background(
                                    store.toast == nil ? Color.workspace : Color.aqua,
                                    in: RoundedRectangle(cornerRadius: 8)
                                )
                                .padding(.bottom, 10).allowsHitTesting(false)
                        }
                    }
                    Hairline()
                    StatusLine(store: store)
                }
                Hairline(vertical: true)
                Inspector(store: store)
            }
        }
        .frame(minWidth: 980, minHeight: 610)
        .background(Color.surface.ignoresSafeArea())
        .tint(.aqua)
        .preferredColorScheme(.dark)
    }
    var hint: String {
        if let n = store.placingStep { return "Click the screenshot to place step \(n)   ·   Esc to cancel" }
        if store.tool != .select { return store.tool.tip }
        if store.selection != nil { return "Drag to move   ·   Delete to remove   ·   Esc to deselect" }
        return store.example
            ? "Try the sample, drop an image or paste with ⌘V" : "Double-click outside the image to copy and close"
    }
}

struct Header: View {
    @ObservedObject var store: Workspace
    var body: some View {
        HStack(spacing: 13) {
            HStack(spacing: 8) {
                ZStack {
                    Image(systemName: "viewfinder").font(.system(size: 22, weight: .semibold))
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy))
                }.foregroundStyle(Color.aqua)
                Text("Snapper").font(.system(size: 16, weight: .bold))
            }
            Hairline(vertical: true).frame(height: 20).padding(.horizontal, 4)
            HStack(spacing: 0) {
                Button {
                    store.capture(.region)
                } label: {
                    Label("Capture", systemImage: "camera").padding(.leading, 13).padding(.trailing, 10)
                        .frame(height: 32).contentShape(Rectangle())
                }.help("Capture area ⌃⌥4")
                Rectangle().fill(Color.ink.opacity(0.25)).frame(width: 1, height: 16)
                Menu {
                    ForEach(Capture.allCases, id: \.self) { capture in
                        Button(capture.rawValue) { store.capture(capture) }
                    }
                } label: {
                    Chevron().frame(width: 28, height: 32).contentShape(Rectangle())
                }.accessibilityLabel("Capture options")
            }
            .foregroundStyle(Color.ink)
            .background(Color.aqua, in: RoundedRectangle(cornerRadius: 8)).disabled(store.capturing)
            Button {
                store.openImage()
            } label: {
                Label("Open", systemImage: "folder").frame(height: 32).contentShape(Rectangle())
            }.help("Open image or project ⌘O").padding(.leading, 3)
            Spacer(minLength: 0)
            Menu {
                Button("Open Image or Project…") { store.openImage() }
                Button("Paste Screenshot") { store.importPasteboard() }
                Button("Open Checkout Example") { store.showExample() }
                Divider()
                Button("Save Editable Project…") { store.saveProject() }
                Button("Copy Visible Text (OCR)") { store.copyText() }.disabled(store.reading)
                Button("Copy and Close") { store.copyImage(close: true) }
                Divider()
                Button("Clear Annotations") {
                    store.checkpoint()
                    store.art.marks = []
                    store.selection = nil
                }.disabled(store.art.marks.isEmpty)
            } label: {
                HStack(spacing: 7) {
                    if store.example {
                        Text("Sample").font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.subtle)
                            .padding(.horizontal, 6).frame(height: 19).background(
                                Color.quiet, in: RoundedRectangle(cornerRadius: 5))
                    }
                    Text(store.name).lineLimit(1).truncationMode(.middle)
                    if store.dirty { Circle().fill(Color.aqua).frame(width: 5, height: 5) }
                    Chevron().foregroundStyle(Color.subtle)
                }.frame(height: 32).contentShape(Rectangle())
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button {
                    store.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward").frame(width: 30, height: 30)
                }
                .help("Undo ⌘Z").disabled(!store.canUndo)
                Button {
                    store.undo(true)
                } label: {
                    Image(systemName: "arrow.uturn.forward").frame(width: 30, height: 30)
                }
                .help("Redo ⇧⌘Z").disabled(!store.canRedo)
            }.foregroundStyle(Color.subtle)
            Hairline(vertical: true).frame(height: 20)
            Button {
                store.copyImage()
            } label: {
                Label("Copy", systemImage: "doc.on.doc").frame(height: 32)
            }.help("Copy image ⌘C").disabled(!store.canExport)
            Menu {
                Button("Save Image") { store.save() }
                Button("Save PNG As…") { store.save(as: .png) }
                Button("Save JPEG As…") { store.save(as: .jpeg) }
                Button("Share Image…") { store.share() }
                Divider()
                Button("QA Evidence Folder…") { store.exportReport() }
                Button("Editable Project…") { store.saveProject() }
            } label: {
                HStack(spacing: 8) {
                    Label("Export", systemImage: "square.and.arrow.up")
                    Chevron()
                }.controlBox()
            }
        }
        .font(.system(size: 13, weight: .semibold)).buttonStyle(.plain)
        .menuStyle(.button).menuIndicator(.hidden)
        .padding(.leading, 90).padding(.trailing, 17).frame(height: 57)
    }
}

struct Chevron: View {
    var body: some View { Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)) }
}

struct StatusLine: View {
    @ObservedObject var store: Workspace
    @State private var privacy = false
    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up.on.square").font(.system(size: 13))
                Text(store.sizeText).monospacedDigit()
                Text("Drag PNG").font(.system(size: 10.5, weight: .medium)).padding(.horizontal, 6).padding(
                    .vertical, 3
                )
                .background(Color.quiet, in: RoundedRectangle(cornerRadius: 4))
            }.contentShape(Rectangle()).overlay { ExportDrag(store: store) }
                .help("Drag a flattened PNG to Finder or another app")
            Spacer(minLength: 0)
            HStack(spacing: 9) {
                Button {
                    store.zoomBy(0.8)
                } label: {
                    Image(systemName: "minus").frame(width: 20, height: 24)
                }
                Menu {
                    Button("Fit to Window") { store.zoom = nil }
                    ForEach([25, 50, 75, 100, 150, 200, 300, 400], id: \.self) { percent in
                        Button("\(percent)%") { store.zoom = CGFloat(percent) / 100 }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(store.zoom.map { "\(Int(($0*100).rounded()))%" } ?? "Fit").monospacedDigit()
                        Chevron()
                    }.frame(minWidth: 41).contentShape(Rectangle())
                }
                Button {
                    store.zoomBy(1.25)
                } label: {
                    Image(systemName: "plus").frame(width: 20, height: 24)
                }
            }.font(.system(size: 12, weight: .medium))
            Spacer(minLength: 0)
            Button {
                privacy.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.autoRedact ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                    Text(store.autoRedact ? store.redactionStatus : "Privacy scan")
                    Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(store.scanError ? Color.coral : store.autoRedact ? Color.aqua : Color.subtle)
                .frame(height: 28)
            }
            .popover(isPresented: $privacy) { ScanSettings(store: store, options: store.options) }
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
        .foregroundStyle(Color.subtle).font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 17).frame(height: 42)
    }
}

struct RailButton: View {
    let tool: Tool
    @ObservedObject var store: Workspace
    @State private var hover = false
    var body: some View {
        let active = store.tool == tool
        return Button {
            store.window?.makeFirstResponder(nil)
            store.placingStep = nil
            store.tool = tool
        } label: {
            Image(systemName: tool.symbol).font(.system(size: 17, weight: .medium))
                .frame(width: 38, height: 38)
                .foregroundStyle(active ? Color.aqua : hover ? Color.white : Color(nsColor: Ink(0xC6CAD2).color))
                .background(
                    active ? Color.aqua.opacity(0.13) : hover ? Color.quiet : Color.clear,
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .contentShape(Rectangle())
        }
        .onHover { hover = $0 }
        .help("\(tool.rawValue) (\(tool.key)) • \(tool.tip)")
        .accessibilityLabel(tool.rawValue)
    }
}

struct ToolRail: View {
    @ObservedObject var store: Workspace
    @State private var colors = false
    var body: some View {
        VStack(spacing: 6) {
            ForEach([Tool.select, .pin, .arrow, .box, .text, .pen, .redact, .crop], id: \.self) { tool in
                if tool == .pin || tool == .redact { Hairline().frame(width: 26).padding(.vertical, 4) }
                RailButton(tool: tool, store: store)
            }
            Hairline().frame(width: 26).padding(.vertical, 4)
            Button {
                colors = true
            } label: {
                VStack(spacing: 6) {
                    Circle().fill(Color(nsColor: store.ink.color)).frame(width: 22, height: 22)
                        .overlay(Circle().stroke(Color.white.opacity(0.36), lineWidth: 1.5).padding(-3))
                    Capsule().fill(Color.subtle).frame(width: 18, height: min(store.weight, 8))
                }.frame(width: 36, height: 47).contentShape(Rectangle())
            }.popover(isPresented: $colors, arrowEdge: .trailing) { inkOptions }
                .help("Annotation color and stroke width")
            Spacer(minLength: 0)
            Button {
                store.quickGuide()
            } label: {
                Image(systemName: "questionmark.circle").font(.system(size: 16)).foregroundStyle(Color.subtle)
                    .frame(width: 36, height: 30)
            }.help("Quick guide and shortcuts")
        }
        .buttonStyle(.plain).padding(.vertical, 13).frame(width: 60)
    }

    var inkOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Annotation").font(.headline)
                Spacer()
                ColorPicker(
                    "Color",
                    selection: Binding(
                        get: { Color(nsColor: store.ink.color) }, set: { store.setInk(Ink(NSColor($0))) }),
                    supportsOpacity: false
                )
                .labelsHidden()
            }
            HStack(spacing: 10) {
                ForEach([0xEE365A, 0xFE871F, 0xFFCD34, 0x16AA75, 0x3464F6, 0xAF36D5, 0x1A1920, 0xFFFFFF], id: \.self)
                { hex in
                    Button {
                        store.setInk(Ink(hex))
                    } label: {
                        Circle().fill(Color(nsColor: Ink(hex).color)).frame(width: 20, height: 20)
                            .overlay(Circle().strokeBorder(Color.line))
                            .overlay {
                                if store.ink == Ink(hex) { Circle().stroke(.secondary, lineWidth: 1.5).padding(-3) }
                            }
                    }.buttonStyle(.plain)
                }
            }
            Text("Stroke width").font(.system(size: 12, weight: .medium))
            HStack {
                ForEach([2, 3, 5, 7, 10, 14], id: \.self) { w in
                    Button {
                        store.setWeight(Double(w))
                    } label: {
                        Circle().fill(Color.primary).frame(width: CGFloat(w), height: CGFloat(w))
                            .frame(width: 30, height: 24)
                            .background(
                                store.weight == Double(w) ? Color.aqua.opacity(0.15) : Color.quiet,
                                in: RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(.plain)
                }
            }
        }.padding(16)
    }
}
