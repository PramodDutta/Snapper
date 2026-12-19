import SwiftUI

extension Binding where Value == Ink {
    var asColor: Binding<Color> {
        Binding<Color>(get: { Color(nsColor: wrappedValue.color) }, set: { wrappedValue = Ink(NSColor($0)) })
    }
}

struct Bubble: View {
    let value: String
    init(_ value: String) { self.value = value }
    var body: some View {
        Text(value).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(Color.subtle)
            .padding(.horizontal, 6).frame(height: 18).background(Color.quiet, in: RoundedRectangle(cornerRadius: 5))
    }
}

struct Track: View {
    @Binding var value: Double
    let maxValue: Double
    let name: String
    var commit: () -> Void = {}
    func change(_ new: Double) { value = min(maxValue, max(0, new.rounded())) }
    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width - 20)
            let offset = min(1, value / maxValue) * width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14)).frame(height: 4)
                Capsule().fill(Color.aqua).frame(width: offset + 8, height: 4)
                Circle().fill(.white).frame(width: 14, height: 14).padding(.horizontal, 3)

                    .shadow(color: .black.opacity(0.17), radius: 3, y: 1).offset(x: offset)
            }
            .frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { event in
                    change((event.location.x - 10) / width * maxValue)
                }.onEnded { _ in commit() })
        }
        .frame(height: 22)
        .accessibilityElement().accessibilityLabel(name).accessibilityValue("\(Int(value))")
        .accessibilityAdjustableAction { direction in
            change(value + (direction == .increment ? 1 : -1))
            commit()
        }
    }
}

struct Adjustment: View {
    let name: String
    @Binding var value: Double
    let maxValue: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(name)
                Spacer()
                Bubble("\(Int(value))")
            }
            Track(value: $value, maxValue: maxValue, name: name)
        }
    }
}

struct Inspector: View {
    @ObservedObject var store: Workspace
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ForEach(Panel.allCases, id: \.self) { panel in
                    let active = store.panel == panel
                    Button {
                        store.window?.makeFirstResponder(nil)
                        store.panel = panel
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: panel.symbol)
                            Text(panel.rawValue)
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(active ? Color.aqua : Color.subtle)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .overlay(alignment: .bottom) {
                            if active { Rectangle().fill(Color.aqua).frame(height: 2) }
                        }
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 14)
            Hairline()
            ScrollView {
                switch store.panel {
                case .report: ReportView(store: store)
                case .compare: ComparisonView(store: store)
                case .style: StyleView(store: store).padding(.top, 20)
                }
            }.id(store.panel)
            if store.panel == .report { ReportActions(store: store) }
        }
        .font(.system(size: 13))
        .frame(width: 332)
        .background(Color.surface)
    }
}

struct StyleView: View {
    @ObservedObject var store: Workspace
    @State private var more = false
    @State private var size = false
    @State private var width = ""
    @State private var height = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            presets
            Divider()
            Adjustment(name: "Padding", value: $store.style.padding, maxValue: 240)
            inset
            HStack(spacing: 12) {
                Adjustment(name: "Rounded", value: $store.style.radius, maxValue: 80)
                Adjustment(name: "Shadow", value: $store.style.shadow, maxValue: 96)
            }
            backgrounds
            sizes
            VStack(alignment: .leading, spacing: 5) {
                Toggle("Show watermark text", isOn: $store.style.watermark)
                if store.style.watermark {
                    TextField("Watermark", text: $store.style.signature)
                        .textFieldStyle(.plain).inputBox()
                }
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 20)
        .toggleStyle(.checkbox)
    }

    var presets: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(store.allPresets) { preset in
                    Button(preset.name) { store.apply(preset) }
                }
                Divider()
                Button("Save Style as Preset…") { store.savePreset() }
            } label: {
                HStack {
                    Text(store.allPresets.first { $0.id == store.presetID }?.name ?? "Custom style")
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .padding(.horizontal, 11).frame(height: 32)
                .background(Color.quiet, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            Button {
                store.savePreset()
            } label: {
                Image(systemName: "plus").frame(width: 20, height: 24)
            }
            .buttonStyle(.plain).help("Save this style")
            Button {
                store.deletePreset()
            } label: {
                Image(systemName: "trash").frame(width: 20, height: 24)
            }
            .buttonStyle(.plain).disabled(!store.presets.contains { $0.id == store.presetID })
            .help("Delete the selected custom preset")
        }
    }

    var inset: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("Inset")
                Bubble("\(Int(store.style.inset))")
                Text(
                    store.style.insetColor != nil
                        ? "Custom color"
                        : store.art.source.edges.detected ? "Background detected" : "White background"
                )
                .font(.system(size: 11)).foregroundStyle(.secondary)
                if store.style.insetColor != nil {
                    Button {
                        store.style.insetColor = nil
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.plain).help("Restore detected color")
                }
            }
            HStack(spacing: 9) {
                Track(value: $store.style.inset, maxValue: 180, name: "Inset")
                Toggle("Balance", isOn: $store.style.balance).fixedSize().help(
                    "Extend uniform margins to center the screenshot content")
                ColorPicker(
                    "Inset color",
                    selection: Binding(
                        get: {
                            Color(nsColor: (store.style.insetColor ?? store.art.source.edges.color).color)
                        }, set: { store.style.insetColor = Ink(NSColor($0)) }), supportsOpacity: false
                ).labelsHidden().frame(width: 42)
            }
        }
    }
    static let thumbs: [Backdrop: NSImage] = {
        var result: [Backdrop: NSImage] = [:]
        for bg in Backdrop.allCases {
            let size = CGSize(width: 100, height: 100)
            let image = try! CGImage.bitmap(size) { ctx in
                if bg == .none {
                    for i in 0..<8 {
                        for j in 0..<8 {
                            ctx.setFillColor(Ink((i + j) % 2 == 0 ? 0xFFFFFF : 0xD0D0D3).color.cgColor)
                            ctx.fill(CGRect(x: Double(i) * 12.5, y: Double(j) * 12.5, width: 12.5, height: 12.5))
                        }
                    }
                } else if bg == .custom {
                    ctx.rotate(by: -.pi / 4)
                    for (i, hex) in [0xA2C4EE, 0xEEA88D, 0xF2E39E, 0xC6E58D, 0xE8AAEB].enumerated() {
                        ctx.setFillColor(Ink(hex).color.cgColor)
                        ctx.fill(CGRect(x: -75, y: Double(i) * 29, width: 150, height: 30))
                    }
                } else {
                    bg.paint(CGRect(origin: .zero, size: size), color: .white, photo: nil, ctx: ctx)
                }
            }
            result[bg] = NSImage(cgImage: image, size: size)
        }
        return result
    }()

    var backgrounds: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Background").fontWeight(.semibold)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 5), spacing: 10) {
                ForEach(Array(Backdrop.allCases.prefix(10)), id: \.self) { bg in
                    let active = store.style.background == bg || (bg == .custom && store.style.background == .photo)
                    Button {
                        if bg == .custom { more = true } else { store.background(bg) }
                    } label: {
                        VStack(spacing: 3) {
                            Image(nsImage: Self.thumbs[bg]!).resizable()
                                .frame(width: 48, height: 36).clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay {
                                    if active {
                                        RoundedRectangle(cornerRadius: 7).stroke(.white, lineWidth: 1.5).padding(-0.5)
                                        RoundedRectangle(cornerRadius: 8).stroke(Color.aqua, lineWidth: 1.7).padding(
                                            -1.5)
                                    }
                                }
                            Text(bg == .custom ? "More…" : bg.rawValue)
                                .font(.system(size: 11)).foregroundStyle(active ? Color.primary : Color.secondary)
                        }.frame(maxWidth: .infinity)
                    }.buttonStyle(.plain)
                }
            }
            .popover(isPresented: $more) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Custom background").font(.headline)
                    ColorPicker(
                        "Solid color",
                        selection: Binding(
                            get: { Color(nsColor: store.style.fill.color) },
                            set: {
                                if store.style.background != .custom { store.background(.custom) }
                                store.style.fill = Ink(NSColor($0))
                            }), supportsOpacity: false)
                    HStack {
                        Button("Use Color") {
                            store.background(.custom)
                            more = false
                        }
                        Button("Choose Image…") {
                            more = false
                            store.choosePhoto()
                        }
                    }
                }.padding(18)
            }
        }
    }
    var sizes: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Output size").fontWeight(.semibold)
                Spacer()
                Button {
                    width = String(Int(store.art.layout.output.width))
                    height = String(Int(store.art.layout.output.height))
                    size = true
                } label: {
                    Bubble(store.style.aspect == .custom ? "\(store.style.width) × \(store.style.height)" : "Custom…")
                }.buttonStyle(.plain)
                    .popover(isPresented: $size) { customSize }
            }
            row(Array(Aspect.allCases.prefix(5)))
            row(Array(Aspect.allCases[5..<9]))
            row(Array(Aspect.allCases[9..<13]))
        }
    }
    func row(_ aspects: [Aspect]) -> some View {
        HStack(spacing: 6) {
            ForEach(aspects, id: \.self) { aspect in
                Button {
                    store.style.aspect = aspect
                } label: {
                    Text(aspect.rawValue).font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .foregroundStyle(store.style.aspect == aspect ? Color.aqua : Color.subtle)
                        .frame(maxWidth: .infinity).frame(height: 25)
                        .background(Color.quiet, in: RoundedRectangle(cornerRadius: 5))
                        .overlay {
                            if store.style.aspect == aspect {
                                RoundedRectangle(cornerRadius: 5).strokeBorder(Color.aqua, lineWidth: 1)
                            }
                        }
                }.buttonStyle(.plain)
            }
        }
    }
    var customSize: some View {
        let w = Int(width) ?? 0
        let h = Int(height) ?? 0
        return VStack(alignment: .leading, spacing: 10) {
            Text("Output size in pixels").font(.headline)
            HStack {
                TextField("Width", text: $width)
                Text("×")
                TextField("Height", text: $height)
            }.textFieldStyle(.roundedBorder)
            Text("Fits the full image without stretching. Up to 64 MP.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { size = false }
                Button("Apply") {
                    var style = store.style
                    style.width = w
                    style.height = h
                    style.aspect = .custom
                    store.style = style
                    size = false
                }.keyboardShortcut(.defaultAction)
                    .disabled(
                        !(1...32768).contains(w) || !(1...32768).contains(h) || Double(w) * Double(h) > 64_000_000)
            }
        }.padding(18).frame(width: 254)
    }

}

struct ScanSettings: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: Workspace
    @State var options: ScanOptions
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Privacy scan", systemImage: "shield.lefthalf.filled").font(.headline)
            if store.autoRedact {
                HStack {
                    Text(store.redactionStatus).foregroundStyle(Color.aqua)
                    Spacer()
                    Button("Turn Off") {
                        store.scan(false)
                        dismiss()
                    }
                }
            }
            Text("Find sensitive text on this Mac").foregroundStyle(Color.subtle)
            Toggle("Email addresses", isOn: $options.email)
            Toggle("Long numbers and IP addresses", isOn: $options.numbers)
            Toggle("Credentials and API keys", isOn: $options.credentials)
            TextField("Other terms, comma separated", text: $options.terms).textFieldStyle(.roundedBorder)
            Text(
                "Matching lines are covered in black. OCR can miss details. Review every image and use tool 3 to cover anything else."
            )
            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Scan Image") {
                    store.options = options
                    store.scan(true)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }.padding(18).frame(width: 285)
    }
}

extension View {
    func inputBox() -> some View {
        padding(.horizontal, 8).padding(.vertical, 6)
            .background(Color.workspace, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.line))
    }
}
