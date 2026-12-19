import SwiftUI
import UniformTypeIdentifiers

struct ComparisonView: View {
    @ObservedObject var store: Workspace
    @State private var targeted = false
    var source: CGImage { store.art.source.image }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionLabel("Visual regression")
            VStack(alignment: .leading, spacing: 7) {
                Text("Compare screenshots").font(.system(size: 19, weight: .semibold))
                Text("Compare the source pixels before styling and annotation. Choose a baseline of the same size.")
                    .font(.system(size: 13)).foregroundStyle(Color.subtle).fixedSize(
                        horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 9) {
                Label(store.name, systemImage: "photo").lineLimit(1)
                Text("\(source.width) × \(source.height) px  ·  Current capture")
                    .font(.system(size: 12)).foregroundStyle(Color.subtle)
            }
            Button {
                store.chooseBaseline()
            } label: {
                VStack(spacing: 10) {
                    Image(systemName: "photo.badge.plus").font(.system(size: 23)).foregroundStyle(Color.aqua)
                    Text(store.baselineName ?? "Choose a baseline").lineLimit(1).truncationMode(.middle).fontWeight(
                        .medium)
                    Text("Click to browse or drop an image here").font(.system(size: 12)).foregroundStyle(
                        Color.subtle)
                }.padding(15).frame(maxWidth: .infinity)
                    .background(
                        targeted ? Color.aqua.opacity(0.11) : Color.workspace, in: RoundedRectangle(cornerRadius: 10)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10).strokeBorder(
                            Color.aqua.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            }
            .buttonStyle(.plain)
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first, url.isFileURL else { return false }
                store.readBaseline(url)
                return true
            } isTargeted: {
                targeted = $0
            }
            if store.example, store.baselineName == nil, source.width == 1060, source.height == 704 {
                Button {
                    store.compare(Example.make(corrected: true).source.image, name: "Correct checkout · $198.00")
                } label: {
                    Label("Try the corrected checkout", systemImage: "play.circle")
                        .foregroundStyle(Color.aqua).frame(maxWidth: .infinity)
                }.buttonStyle(.plain)
            }
            if store.baselineName != nil {
                Hairline()
                if let diff = store.diff {
                    VStack(alignment: .leading, spacing: 6) {
                        let count = diff.changed
                        let percent = Double(count) * 100 / Double(source.width * source.height)
                        Text(count == 0 ? "No changes" : String(format: "%.3f%% changed", percent))
                            .font(.system(size: 21, weight: .semibold)).foregroundStyle(
                                count == 0 ? Color.aqua : Color.coral)
                        Text("\(count) of \(source.width*source.height) pixels").font(.system(size: 12))
                            .foregroundStyle(Color.subtle)
                    }
                } else if store.comparing {
                    ProgressView("Comparing…").controlSize(.small)
                }
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Tolerance")
                        Spacer()
                        Bubble("\(Int(store.tolerance)) / 255")
                    }
                    Track(value: $store.tolerance, maxValue: 255, name: "Tolerance") { store.compare() }
                    Text("A pixel is counted when any color or alpha channel differs by more than the tolerance.")
                        .font(.caption).foregroundStyle(Color.subtle).fixedSize(horizontal: false, vertical: true)
                }
                Toggle("Show changes in pink", isOn: $store.highlight).toggleStyle(.checkbox)
                Text(
                    "Highlights are included in image exports when enabled. Reload the baseline after reopening a project."
                )
                .font(.caption).foregroundStyle(Color.subtle).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Remove") { store.clearDiff() }
                    Spacer()
                    Button {
                        store.panel = .report
                    } label: {
                        Text("View report").controlBox(primary: true)
                    }
                }.buttonStyle(.plain)
            }
        }.padding(21)
    }
}
