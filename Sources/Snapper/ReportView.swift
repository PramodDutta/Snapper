import SwiftUI

extension Workspace {
    var stepList: [String] {
        get { report.steps.components(separatedBy: "\n") }
        set { report.steps = newValue.joined(separator: "\n") }
    }
    func pin(_ number: Int) -> Mark? {
        art.marks.first { $0.kind == .pin && $0.label == String(number) }
    }
    func placePin(at point: CGPoint) {
        let n = placingStep ?? (1...max(1, art.marks.count + 1)).first { pin($0) == nil } ?? 1
        if var mark = pin(n) {
            mark.start = point
            mark.end = point
            changeMark(mark)
        } else {
            let grow = stepList.count < n
            checkpoint(steps: grow)
            if grow { stepList += Array(repeating: "", count: n - stepList.count) }
            art.marks.append(Mark(kind: .pin, start: point, end: point, color: ink, weight: weight, label: String(n)))
        }
        if placingStep != nil { tool = .select }
    }
    func targetPin(_ number: Int) {
        window?.makeFirstResponder(nil)
        if placingStep == number {
            tool = .select
        } else {
            tool = .pin
            placingStep = number
        }
    }
    func insertStep() {
        checkpoint(steps: true)
        stepList.append("")
        targetPin(stepList.count)
    }
    func deleteStep(_ index: Int) {
        guard stepList.indices.contains(index) else { return }
        checkpoint(steps: true)
        stepList.remove(at: index)
        art.marks.removeAll { $0.kind == .pin && $0.label == String(index + 1) }
        for i in art.marks.indices where art.marks[i].kind == .pin {
            if let number = Int(art.marks[i].label), number > index + 1 {
                art.marks[i].label = String(number - 1)
            }
        }
        tool = .select
        selection = nil
    }
}

struct SectionLabel: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(title.uppercased()).tracking(1.05).font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Color.subtle)
    }
}

struct ReportView: View {
    @ObservedObject var store: Workspace
    @State private var hoveredStep: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionLabel("Issue")
                    Spacer()
                    severity
                }
                TextField("Describe the issue", text: $store.report.title, axis: .vertical)
                    .textFieldStyle(.plain).lineLimit(1...5)
                    .font(.system(size: 19, weight: .semibold))
                    .accessibilityLabel("Issue title")
            }
            VStack(spacing: 11) {
                detail("number", "Test case", "Case ID", $store.report.caseID)
                detail("shippingbox", "Build", "Version or URL", $store.report.build)
                detail("desktopcomputer", "System", "OS and browser", $store.report.environment)
            }
            Hairline()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionLabel("Steps to reproduce")
                    Spacer()
                    Button {
                        store.insertStep()
                    } label: {
                        Label("Add", systemImage: "plus").foregroundStyle(Color.aqua).font(
                            .system(size: 12, weight: .medium))
                    }.buttonStyle(.plain).help("Add a step and place its pin")
                }
                ForEach(store.stepList.indices, id: \.self) { index in
                    step(index)
                }
            }
            Hairline()
            outcome("Expected", "checkmark.circle", "What should happen?", Color.aqua, $store.report.expected)
            outcome("Actual", "exclamationmark.circle", "What happened?", Color.coral, $store.report.actual)
            if let diff = store.diff {
                Text(diff.summary).font(.caption).foregroundStyle(Color.aqua)
            }
        }
        .padding(.horizontal, 21).padding(.vertical, 19)
    }

    func severityColor(_ name: String) -> Color {
        switch name {
        case "Critical": return .coral
        case "High": return Color(nsColor: Ink(0xFFB66F).color)
        case "Medium": return .yellow
        default: return .aqua
        }
    }
    var severity: some View {
        let color = severityColor(store.report.severity)
        return Menu {
            ForEach(["Low", "Medium", "High", "Critical"], id: \.self) { name in
                Button(name) { store.report.severity = name }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "flag.fill").font(.system(size: 10))
                Text(store.report.severity)
                Chevron()
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(color)
                .padding(.horizontal, 9).frame(height: 24).background(
                    color.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
        }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).help("Severity")
    }
    func detail(_ icon: String, _ label: String, _ prompt: String, _ value: Binding<String>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: icon).font(.system(size: 12)).frame(width: 16)
            Text(label).frame(width: 65, alignment: .leading)
            TextField(prompt, text: value, axis: .vertical).lineLimit(1...3)
                .textFieldStyle(.plain).foregroundStyle(Color.white.opacity(0.88)).accessibilityLabel(label)
        }
        .foregroundStyle(Color.subtle).font(.system(size: 12.5))
    }
    func step(_ index: Int) -> some View {
        let n = index + 1
        let pin = store.pin(n)
        let active = store.placingStep == n
        let binding = Binding<String>(
            get: {
                store.stepList.indices.contains(index) ? store.stepList[index] : ""
            },
            set: { value in
                guard store.stepList.indices.contains(index) else { return }
                store.stepList[index] = value
            })
        return HStack(alignment: .top, spacing: 10) {
            Button {
                store.targetPin(n)
            } label: {
                Text("\(n)").font(.system(size: 11, weight: .bold, design: .rounded))
                    .frame(width: 22, height: 22)
                    .foregroundStyle(active ? Color.ink : pin == nil ? Color.subtle : Color.white)
                    .background(
                        active ? Color.aqua : pin.map { Color(nsColor: $0.color.color) } ?? Color.quiet, in: Circle()
                    )
                    .overlay {
                        if pin == nil && !active {
                            Circle().strokeBorder(Color.subtle, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                        }
                    }
            }.buttonStyle(.plain).help("Click here, then on the image to place step \(n)")
                .accessibilityLabel("Place step \(n)")
            TextField("Describe step \(n)", text: binding, axis: .vertical)
                .textFieldStyle(.plain).lineLimit(1...8).padding(.top, 3)
                .accessibilityLabel("Step \(n)")
            Button {
                store.deleteStep(index)
            } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .medium)).frame(width: 14, height: 22)
            }.buttonStyle(.plain).opacity(hoveredStep == index ? 0.85 : 0.18).help("Remove step and renumber pins")
        }.contentShape(Rectangle()).onHover { inside in hoveredStep = inside ? index : nil }
    }

    func outcome(_ name: String, _ symbol: String, _ hint: String, _ color: Color, _ text: Binding<String>)
        -> some View
    {
        VStack(alignment: .leading, spacing: 8) {
            Label(name, systemImage: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
            TextField(hint, text: text, axis: .vertical).lineLimit(2...8).textFieldStyle(.plain)
                .accessibilityLabel(name).inputBox()
        }
    }
}

struct ReportActions: View {
    @ObservedObject var store: Workspace
    var body: some View {
        Hairline()
        HStack(spacing: 10) {
            Button {
                store.copyString(store.markdown(attachment: false), message: "Markdown report copied")
            } label: {
                Label("Copy report", systemImage: "doc.on.doc")
                    .frame(maxWidth: .infinity).controlBox()
            }.help("Copy report as Markdown").disabled(store.comparing)
            Button {
                store.exportReport()
            } label: {
                Label("Export QA", systemImage: "folder.badge.plus")
                    .frame(maxWidth: .infinity).controlBox(primary: true)
            }.help("Export a Markdown report with a flattened screenshot ⇧⌘E")
                .disabled(!store.canExport || store.comparing)
        }.buttonStyle(.plain).padding(.horizontal, 18).padding(.vertical, 15)
    }
}
