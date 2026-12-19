import AppKit
import XCTest

@testable import Snapper

final class CaptureTests: XCTestCase {
    func testNativePickerModesAndShortcutOrder() {
        // The Carbon hot key table is indexed by the order of Capture.allCases.
        XCTAssertEqual(Capture.allCases, [.region, .window, .screen, .delayed])
        XCTAssertEqual(Capture.allCases.map(\.shortcut), ["4", "5", "3", ""])
        XCTAssertEqual(Capture.region.arguments, ["-i"])
        XCTAssertEqual(Capture.window.arguments, ["-i", "-W", "-o"])
        XCTAssertEqual(Capture.screen.arguments, ["-m"])
        XCTAssertEqual(Capture.delayed.arguments, ["-m"])
    }

    @MainActor func testNewRegionStartsAtNativeSizeAndClearsPreviousDocument() async throws {
        let editor = Workspace()
        editor.targetPin(2)
        editor.autoRedact = true
        editor.art.masks = [CGRect(x: 10, y: 20, width: 30, height: 40)]
        editor.zoom = 2
        editor.outputURL = URL(fileURLWithPath: "/previous.png")
        editor.projectURL = URL(fileURLWithPath: "/previous.snapper")
        let region = try sample(width: 319, height: 157)
        editor.loadImage(try CGImage.load(region.encoded()), name: "Capture A")
        XCTAssertEqual(editor.sizeText, "319 × 157 px")
        XCTAssertFalse(editor.example)
        XCTAssertNil(editor.placingStep)
        XCTAssertFalse(editor.autoRedact)
        XCTAssertTrue(editor.art.masks.isEmpty)
        XCTAssertTrue(editor.art.marks.isEmpty)
        XCTAssertNil(editor.zoom)
        XCTAssertNil(editor.outputURL)
        XCTAssertNil(editor.projectURL)
        XCTAssertEqual(editor.report, Report())
        XCTAssertEqual(try editor.exportImage().rgba(), region.rgba())
    }

    @MainActor func testAreaAndWindowEvidenceStayIndependent() async throws {
        let editor = Workspace()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let window = try sample(width: 300, height: 180)
        let area = try XCTUnwrap(window.cropping(to: CGRect(x: 4, y: 8, width: 125, height: 91)))
        for (name, image) in [("Area", area), ("Window", window)] {
            editor.loadImage(try CGImage.load(image.encoded()), name: name)
            XCTAssertFalse(editor.canUndo)
            XCTAssertFalse(editor.dirty)
            XCTAssertEqual(editor.report.title, "")
            editor.report.title = name
            editor.addMark(Mark(kind: .redact, start: .zero, end: CGPoint(x: 25, y: 25)))
            let url = root.appendingPathComponent(name)
            try Evidence.write(
                png: editor.exportImage().encoded(), markdown: editor.markdown(attachment: true), folder: url)
            let png = try CGImage.load(Data(contentsOf: url.appendingPathComponent("evidence.png")))
            let report = try String(contentsOf: url.appendingPathComponent("report.md"))
            XCTAssertEqual(png.pixelSize, image.pixelSize)
            XCTAssertEqual(pixel(png, 6, 12), [0, 0, 0, 255])
            XCTAssertTrue(report.hasPrefix("# " + name + "\n"))
            XCTAssertTrue(report.contains(editor.sizeText))
            XCTAssertTrue(report.contains("](evidence.png)"))
        }
    }
}
