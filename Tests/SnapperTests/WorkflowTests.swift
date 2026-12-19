import AppKit
import XCTest

@testable import Snapper

final class WorkflowTests: XCTestCase {
    @MainActor func testStepDeletionAndUndoKeepPinsAligned() async throws {
        let store = Workspace()
        let original = store.art.marks
        let third = try XCTUnwrap(store.pin(3))
        store.deleteStep(1)
        XCTAssertEqual(store.stepList, ["Add two pairs of headphones.", "Review the total at checkout."])
        XCTAssertEqual(store.pin(2)?.id, third.id)
        XCTAssertNil(store.pin(3))
        store.undo()
        XCTAssertEqual(store.report, Example.report)
        XCTAssertEqual(store.art.marks, original)
        store.undo(true)
        XCTAssertEqual(store.pin(2)?.id, third.id)
        XCTAssertEqual(store.stepList.count, 2)
    }

    @MainActor func testPlacingAndMovingPinsDoesNotDuplicateThem() async throws {
        let store = Workspace()
        store.insertStep()
        store.placePin(at: CGPoint(x: 100, y: 100))
        let id = try XCTUnwrap(store.pin(4)).id
        store.targetPin(4)
        store.placePin(at: CGPoint(x: 205, y: 100))
        XCTAssertEqual(store.art.marks.filter { $0.kind == .pin }.count, 4)
        XCTAssertEqual(store.pin(4)?.id, id)
        XCTAssertEqual(store.pin(4)?.start.x, 205)
        store.tool = .pin
        store.placePin(at: CGPoint(x: 300, y: 100))
        XCTAssertEqual(store.stepList.count, 5)
        XCTAssertNotNil(store.pin(5))
    }

    @MainActor func testCropUndoRedoPreservesPrivacyMasksAndDrawnRegions() async throws {
        let store = Workspace()
        store.loadImage(try sample(), name: "Private")
        store.art.masks = [CGRect(x: 5, y: 10, width: 20, height: 15)]
        store.autoRedact = true
        store.addMark(Mark(kind: .redact, start: CGPoint(x: 40, y: 0), end: CGPoint(x: 50, y: 30)))
        store.crop(CGRect(x: 15, y: 14, width: 60, height: 40))
        XCTAssertEqual(store.art.masks, [CGRect(x: 0, y: 0, width: 10, height: 11)])
        let redacted = try store.exportImage()
        XCTAssertEqual(pixel(redacted, 3, 3), [0, 0, 0, 255])
        XCTAssertEqual(pixel(redacted, 26, 1), [0, 0, 0, 255])
        store.undo()
        XCTAssertEqual(store.art.masks, [CGRect(x: 5, y: 10, width: 20, height: 15)])
        XCTAssertEqual(store.art.source.image.width, 90)
        store.undo(true)
        XCTAssertEqual(try store.exportImage().rgba(), redacted.rgba())
    }

    @MainActor func testScanFailureAndPendingScanBlockExports() async {
        let store = Workspace()
        store.scanning = true
        XCTAssertThrowsError(try store.exportImage())
        store.scanning = false
        store.scanError = true
        XCTAssertThrowsError(try store.exportImage())
    }

    func testProjectRoundTripRestoresImageMarksAndOptions() throws {
        var art = try Composition(source: Source(sample()), style: .plain)
        art.masks = [CGRect(x: 5, y: 10, width: 20, height: 15)]
        art.marks = [Mark(kind: .box, start: CGPoint(x: 1, y: 1), end: CGPoint(x: 30, y: 30))]
        var options = ScanOptions()
        options.terms = "Headphones"
        let project = try Project(art, report: Example.report, autoRedact: true, options: options)
        let data = try PropertyListEncoder().encode(project)
        let opened = try PropertyListDecoder().decode(Project.self, from: data)
        let output = try opened.restore()
        XCTAssertEqual(opened.options, options)
        XCTAssertEqual(opened.report, Example.report)
        XCTAssertEqual(output.marks, art.marks)
        XCTAssertEqual(output.masks, art.masks)
        XCTAssertEqual(try output.render().rgba(), try art.render().rgba())
    }

    func testExportContainsOnlyMarkdownAndFlattenedImage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var art = try Composition(source: Source(sample()), style: .plain)
        art.masks = [CGRect(x: 5, y: 10, width: 20, height: 15)]
        let png = try art.render().encoded()
        let report = Example.report.markdown(
            size: art.source.image.pixelSize, comparison: "100 pixels", attachment: true)
        try Evidence.write(png: png, markdown: report, folder: directory)
        let filenames = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertEqual(Set(filenames), ["evidence.png", "report.md"])
        let saved = try CGImage.load(Data(contentsOf: directory.appendingPathComponent("evidence.png")))
        XCTAssertEqual(pixel(saved, 10, 15), [0, 0, 0, 255])
        let text = try String(contentsOf: directory.appendingPathComponent("report.md"))
        XCTAssertTrue(text.contains("3. Review the total at checkout."))
        XCTAssertTrue(text.contains("](evidence.png)"))
        XCTAssertTrue(text.contains("100 pixels"))
        XCTAssertThrowsError(try Evidence.write(png: png, markdown: "Overwrite", folder: directory))
        XCTAssertEqual(try String(contentsOf: directory.appendingPathComponent("report.md")), report)
    }
    func testBuiltInComparisonUsesOnlyTheOrderTotal() throws {
        let current = Example.art.source.image
        let fixed = Example.make(corrected: true).source.image
        let difference = try Difference.compare(current, to: fixed, tolerance: 10)
        XCTAssertGreaterThan(difference.changed, 0)
        let bytes = difference.mask.rgba()
        for index in stride(from: 0, to: bytes.count, by: 4) where bytes[index + 3] != 0 {
            XCTAssertTrue(
                CGRect(x: 820, y: 520, width: 190, height: 70)
                    .contains(CGPoint(x: index / 4 % current.width, y: index / 4 / current.width)))
        }
    }
}

extension WorkflowTests {
    func testFilePromiseAndInlinePNGMatch() throws {
        let data = try sample().encoded()
        let payload = PNGPayload(data, name: "capture.png")
        let provider = payload.promise()
        XCTAssertEqual(provider.pasteboardPropertyList(forType: .png) as? Data, data)
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: target) }
        payload.filePromiseProvider(provider, writePromiseTo: target) { XCTAssertNil($0) }
        XCTAssertEqual(try Data(contentsOf: target), data)
    }
    func testResizingCannotRevealConcealedPixels() throws {
        let source = try sample()
        let alternate = try CGImage.bitmap(source.pixelSize) { c in
            c.setFillColor(NSColor.white.cgColor)
            c.fill(source.pixelRect)
        }
        var style = Style.plain
        style.aspect = .custom
        style.width = 32
        style.height = 21
        let mask = CGRect(x: 5, y: 10, width: 20, height: 15)
        let a = Composition(source: Source(source), style: style, masks: [mask])
        let b = Composition(source: Source(alternate), style: style, masks: [mask])
        XCTAssertEqual(try a.render().rgba(), try b.render().rgba())
    }
}
