import AppKit

struct Ink: Codable, Equatable, Hashable {
    var r, g, b: Double
    init(_ rgb: Int) {
        r = Double(rgb >> 16 & 255) / 255
        g = Double(rgb >> 8 & 255) / 255
        b = Double(rgb & 255) / 255
    }
    init(_ color: NSColor) {
        let c = color.usingColorSpace(.sRGB) ?? .black
        r = c.redComponent
        g = c.greenComponent
        b = c.blueComponent
    }
    var color: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    static let pink = Ink(0xEE365A)
    static let mint = Ink(0x71E2C0)
    static let blue = Ink(0x3864FF)
    static let white = Ink(0xFFFFFF)
}

enum Backdrop: String, CaseIterable, Codable {
    case desktop = "Desktop"
    case cool = "Cool"
    case beach = "Beach"
    case violet = "Violet"
    case rose = "Rose"
    case love = "Love"
    case flower = "Flower"
    case sky = "Sky"
    case none = "None"
    case custom = "Color"
    case photo = "Image"
    var palette: [Int] {
        switch self {
        case .desktop: return [0x236099, 0x92D4F1, 0xFFF2C8, 0x347F9D]
        case .cool: return [0x498FE3, 0x91D7CE]
        case .beach: return [0x46ACB0, 0x66CFA3]
        case .violet: return [0x526CE0, 0x8558E9]
        case .rose: return [0xFFB490, 0xEE6D94, 0xFFDED2, 0x9DDDF8, 0xAC5BE3]
        case .love: return [0x3E1194, 0xFF71B1, 0x9463FF, 0xE7286D, 0x902DBC]
        case .flower: return [0x9C79FC, 0x96CAFF, 0xC6E8FF, 0xFFAEBE, 0xFFD2E9]
        case .sky: return [0x89EBD6, 0x8190F3, 0x59B8DD, 0xBEF6E0, 0x8CC3FF]
        default: return []
        }
    }
}

enum Aspect: String, CaseIterable, Codable {
    case auto = "Auto"
    case classic = "4:3"
    case photo = "3:2"
    case wide = "16:9"
    case square = "1:1"
    case twitter = "Twitter"
    case facebook = "Facebook"
    case instagram = "Instagram"
    case linkedIn = "LinkedIn"
    case youtube = "YouTube"
    case pinterest = "Pinterest"
    case reddit = "Reddit"
    case snapchat = "Snapchat"
    case custom = "Custom"
    var units: CGSize? {
        switch self {
        case .auto, .custom: return nil
        case .classic: return CGSize(width: 4, height: 3)
        case .photo: return CGSize(width: 3, height: 2)
        case .wide, .youtube, .twitter: return CGSize(width: 16, height: 9)
        case .square, .reddit: return CGSize(width: 1, height: 1)
        case .facebook, .linkedIn: return CGSize(width: 300, height: 157)
        case .instagram: return CGSize(width: 4, height: 5)
        case .pinterest: return CGSize(width: 2, height: 3)
        case .snapchat: return CGSize(width: 9, height: 16)
        }
    }
}
struct Style: Equatable, Codable {
    var padding: Double = 110
    var inset: Double = 0
    var radius: Double = 26
    var shadow: Double = 28
    var balance = false
    var insetColor: Ink?
    var background = Backdrop.sky
    var fill = Ink(0xE9E9EF)
    var aspect = Aspect.auto
    var width = 1440
    var height = 900
    var watermark = false
    var signature = "TheTestingAcademy"
    static let plain = Style(padding: 0, radius: 0, shadow: 0, background: .none)
    static let presets = [
        Preset(name: "Studio", style: Style()),
        Preset(name: "QA • Original pixels", style: .plain),
        Preset(
            name: "X",
            style: Style(
                padding: 0, inset: 39, radius: 29, shadow: 18, balance: true, background: .none, watermark: true)),
        Preset(
            name: "Presentation", style: Style(padding: 96, radius: 20, shadow: 32, background: .sky, aspect: .wide)),
    ]
}
struct Preset: Codable, Identifiable {
    var id = UUID()
    let name: String
    var style: Style
}

enum Tool: String, CaseIterable, Codable {
    case select = "Select"
    case text = "Text"
    case arrow = "Arrow"
    case redact = "Redact"
    case box = "Shape"
    case pin = "Step"
    case crop = "Crop"
    case pen = "Pen"
    var key: String { self == .select ? "V" : String(Self.allCases.firstIndex(of: self)!) }
    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .text: return "textformat.size"
        case .arrow: return "arrow.up.right"
        case .redact: return "eye.slash"
        case .box: return "square.on.circle"
        case .pin: return "1.circle"
        case .crop: return "crop"
        case .pen: return "pencil.tip"
        }
    }
    var tip: String {
        switch self {
        case .select: return "Click to select • Drag to move"
        case .text: return "Click to add text"
        case .arrow: return "Drag toward the target"
        case .redact: return "Drag to cover private data"
        case .box: return "Drag a box • ⌥ for ellipse"
        case .pin: return "Click to number a step"
        case .crop: return "Drag to crop • ⌘Z to undo"
        case .pen: return "Drag to draw"
        }
    }
}

extension CGRect {
    init(between a: CGPoint, and b: CGPoint) {
        self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }
}

struct Mark: Equatable, Codable, Identifiable {
    var id = UUID()
    var kind: Tool
    var start: CGPoint
    var end: CGPoint
    var color = Ink.pink
    var weight = 5.0
    var label = ""
    var oval = false
    var path: [CGPoint] = []
    var bounds: CGRect { CGRect(between: start, and: end) }
    var font: NSFont { .systemFont(ofSize: weight * 5.5, weight: .semibold) }
    var frame: CGRect {
        switch kind {
        case .pin:
            let radius = weight * 5
            return CGRect(x: start.x - radius, y: start.y - radius, width: radius * 2, height: radius * 2)
        case .text: return CGRect(origin: start, size: (label as NSString).size(withAttributes: [.font: font]))
        case .pen:
            return path.reduce(CGRect(origin: start, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
        default: return bounds
        }
    }
    func moved(_ dx: CGFloat, _ dy: CGFloat) -> Mark {
        var copy = self
        func shift(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + dx, y: p.y + dy) }
        copy.start = shift(start)
        copy.end = shift(end)
        copy.path = path.map(shift)
        return copy
    }
}

struct Report: Codable, Equatable {
    var title = ""
    var severity = "Medium"
    var caseID = ""
    var build = ""
    var steps = ""
    var expected = ""
    var actual = ""
    var environment: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion == 0 ? "" : ".\(v.patchVersion)")
    }()
    func markdown(size: CGSize, comparison: String? = nil, attachment: Bool = false) -> String {
        func field(_ value: String) -> String {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "—" : trimmed
        }
        let list = steps.components(separatedBy: "\n").enumerated()
            .map { "\($0.offset + 1). \(field($0.element))" }.joined(separator: "\n")
        var lines = [
            "# " + (title.isEmpty ? "Bug report" : title), "",
            "- **Severity** \(severity)", "- **Test case** \(field(caseID))",
            "- **Build** \(field(build))", "- **Environment** \(field(environment))",
            "- **Source** \(Int(size.width)) × \(Int(size.height)) px",
        ]
        if let comparison { lines.append("- **Visual comparison** " + comparison) }
        lines += [
            "", "## Steps to reproduce", "", field(list), "", "## Expected", "", field(expected),
            "", "## Actual", "", field(actual),
        ]
        if attachment { lines += ["", "![Annotated screenshot](evidence.png)"] }
        return lines.joined(separator: "\n") + "\n"
    }
}

struct ScanOptions: Codable, Equatable {
    var email = true
    var numbers = true
    var credentials = true
    var terms = ""
    func matches(_ line: String) -> Bool {
        let patterns = [
            (email, #"(?i)[\w.+-]+\s*@\s*[\w.-]+\.\w+"#),
            (numbers, #"(?:\+?\d[\s.()\-]*){7,}|\b(?:\d{1,3}\.){3}\d{1,3}\b"#),
            (
                credentials,
                #"(?i)\b(?:password|passcode|secret|api[ _-]?key|access[ _-]?token|authorization|bearer|private[ _-]?key)\b|\b(?:sk[-_]|ghp_|AKIA)\S{6,}"#
            ),
        ]
        if patterns.contains(where: { $0.0 && line.range(of: $0.1, options: .regularExpression) != nil }) {
            return true
        }
        return terms.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            .contains { !$0.isEmpty && line.localizedCaseInsensitiveContains($0) }
    }
}

struct SnapError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
