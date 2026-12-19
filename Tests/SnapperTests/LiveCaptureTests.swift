import AppKit
import XCTest

@testable import Snapper

/// Opt-in test of the native screenshot utility against a window owned by this test.
/// Use fixed geometry to avoid depending on a person or injecting mouse events.
final class LiveCaptureTests: XCTestCase {
    @MainActor func testFixedRegionAndWindow() async throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["SNAPPER_LIVE_TEST"] == "1",
            "Run with SNAPPER_LIVE_TEST=1 in a local macOS desktop session.")
        let app = NSApplication.shared
        if !app.isRunning {
            app.setActivationPolicy(.accessory)
            app.finishLaunching()
        }
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let frame = NSRect(
            x: floor(screen.frame.midX) - 180, y: floor(screen.frame.midY) - 110,
            width: 360, height: 220)
        try XCTSkipUnless(screen.visibleFrame.contains(frame), "The display is too small for the test window.")
        let panel = NSPanel(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.hasShadow = false
        panel.isOpaque = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .black
        let target = NSView(frame: NSRect(x: 60, y: 50, width: 240, height: 120))
        target.wantsLayer = true
        target.layer?.backgroundColor = NSColor.white.cgColor
        let marker = NSView(frame: NSRect(x: 14, y: 76, width: 48, height: 28))
        marker.wantsLayer = true
        marker.layer?.backgroundColor = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1).cgColor
        target.addSubview(marker)
        let label = NSTextField(labelWithString: "Snapper capture test")
        label.font = .systemFont(ofSize: 15, weight: .medium)
        label.textColor = .black
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: 40, y: 30))
        target.addSubview(label)
        panel.contentView?.addSubview(target)
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        panel.display()
        try await Task.sleep(nanoseconds: 350_000_000)
        // XCTest does not run a full AppKit event loop. Ask the window server about our panel.
        let info =
            CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(panel.windowNumber))
            as? [[String: Any]]
        try XCTSkipUnless(
            info?.first?[kCGWindowIsOnscreen as String] as? Bool == true,
            "The test window isn't visible.")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let region = panel.convertToScreen(target.frame)
        let rectangle = [region.minX, screen.frame.maxY - region.maxY, region.width, region.height]
            .map { String(Int($0)) }.joined(separator: ",")
        let scale = Int(screen.backingScaleFactor)
        let editor = Workspace()
        var expectedArea: CGImage?
        for (name, arguments, size, dx, dy) in [
            ("Window", ["-o", "-l", String(panel.windowNumber)], frame.size, 60, 50),
            ("Area", ["-R", rectangle], region.size, 0, 0),
        ] {
            let url = folder.appendingPathComponent(name + ".png")
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            task.arguments = ["-x", "-t", "png"] + arguments + [url.path]
            try task.run()
            task.waitUntilExit()
            guard task.terminationStatus == 0 && FileManager.default.fileExists(atPath: url.path) else {
                return XCTFail("The test host could not capture its fixture. Check local screen recording access.")
            }
            let image = try CGImage.load(Data(contentsOf: url))
            XCTAssertEqual(image.width, Int(size.width) * scale)
            XCTAssertEqual(image.height, Int(size.height) * scale)
            guard image.width == Int(size.width) * scale, image.height == Int(size.height) * scale else { return }
            editor.loadImage(image, name: name)
            let png = try CGImage.load(editor.exportImage().encoded())
            XCTAssertEqual(png.pixelSize, image.pixelSize)
            XCTAssertEqual(png.rgba(), image.rgba())
            if let expectedArea {
                XCTAssertEqual(png.rgba(), expectedArea.rgba(), "Area must match the same pixels in the window")
            } else {
                let crop = CGRect(x: dx * scale, y: dy * scale, width: 240 * scale, height: 120 * scale)
                expectedArea = try XCTUnwrap(png.cropping(to: crop))
            }
            let red = pixel(png, (dx + 30) * scale, (dy + 28) * scale)
            XCTAssertGreaterThan(red[0], 220)
            XCTAssertLessThan(red[1], 40)
            XCTAssertLessThan(red[2], 40)
            XCTAssertGreaterThan(pixel(png, (dx + 192) * scale, (dy + 28) * scale)[0], 240)
            print("\(name) • \(editor.sizeText) • PNG round trip")
        }
    }
}
