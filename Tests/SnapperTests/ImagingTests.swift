import AppKit
import XCTest

@testable import Snapper

func sample(width: Int = 90, height: Int = 60) throws -> CGImage {
    try .bitmap(CGSize(width: width, height: height)) { c in
        c.setFillColor(NSColor.white.cgColor)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.setFillColor(Ink(0xFF0000).color.cgColor)
        c.fill(CGRect(x: 5, y: 10, width: 20, height: 15))
    }
}

func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [UInt8] {
    let index = (y * image.width + x) * 4
    return Array(image.rgba()[index..<(index + 4)])
}

final class ImagingTests: XCTestCase {
    func testOriginalPixelsMatchThroughLoadRenderAndReopen() throws {
        let image = try sample()
        let loaded = try CGImage.load(image.encoded())
        let output = try Composition(source: Source(loaded), style: .plain).render()
        let reopened = try CGImage.load(output.encoded())
        XCTAssertEqual(image.pixelSize, reopened.pixelSize)
        XCTAssertEqual(image.rgba(), reopened.rgba())
        XCTAssertEqual(pixel(reopened, 10, 11), [255, 0, 0, 255])
        XCTAssertEqual(pixel(reopened, 10, 49), [255, 255, 255, 255])
    }

    func testAutoBalanceExtendsMarginsWithoutTrimming() throws {
        let source = try Source(sample())
        XCTAssertTrue(source.edges.detected)
        XCTAssertEqual(source.edges.x, 60)
        XCTAssertEqual(source.edges.y, 25)
        var art = Composition(source: source, style: .plain)
        art.style.balance = true
        XCTAssertEqual(art.layout.output, CGSize(width: 150, height: 85))
        let output = try art.render()
        XCTAssertEqual(pixel(output, 75, 42), [255, 0, 0, 255])
    }

    func testEveryRatioPreservesTheCompleteSource() throws {
        var art = try Composition(source: Source(sample()), style: Style())
        for ratio in Aspect.allCases {
            art.style.aspect = ratio
            let layout = art.layout
            XCTAssertTrue(layout.canvas.contains(layout.card))
            XCTAssertTrue(layout.card.contains(layout.content))
            if let units = ratio.units {
                XCTAssertEqual(layout.output.width * units.height, layout.output.height * units.width)
            }
        }
        art.style.aspect = .custom
        art.style.width = 402
        art.style.height = 199
        XCTAssertEqual(try art.render().pixelSize, CGSize(width: 402, height: 199))
        XCTAssertEqual(art.layout.canvas.width / art.layout.canvas.height, 402.0 / 199, accuracy: 0.00001)
    }

    func testMasksAreOpaqueAndDrawnAfterMarkup() throws {
        var art = try Composition(source: Source(sample()), style: .plain)
        art.marks = [
            Mark(kind: .redact, start: CGPoint(x: 5, y: 10), end: CGPoint(x: 25, y: 25)),
            Mark(kind: .arrow, start: CGPoint(x: 1, y: 15), end: CGPoint(x: 85, y: 15), color: .blue),
        ]
        art.masks = [CGRect(x: 60, y: 10, width: 20, height: 15)]
        let png = try CGImage.load(art.render().encoded())
        for x in [5, 15, 24, 60, 79] { XCTAssertEqual(pixel(png, x, 15), [0, 0, 0, 255]) }
        XCTAssertEqual(pixel(png, 15, 42), [255, 255, 255, 255])
    }

    func testTransparentMarginAndWhiteJPEG() throws {
        var art = try Composition(source: Source(sample()), style: .plain)
        art.style.padding = 16
        XCTAssertEqual(try pixel(art.render(), 1, 1)[3], 0)
        let jpg = try CGImage.load(art.render(flatten: true).encoded(.jpeg))
        XCTAssertGreaterThan(try XCTUnwrap(pixel(jpg, 1, 1).min()), 245)
    }

    func testToleranceAndMaskCoordinates() throws {
        let left = try sample()
        let right = try CGImage.bitmap(left.pixelSize) { c in
            left.paint(in: left.pixelRect, on: c)
            c.setFillColor(Ink(0xFFF5FF).color.cgColor)
            c.fill(CGRect(x: 55, y: 36, width: 2, height: 3))
        }
        let diff = try Difference.compare(left, to: right, tolerance: 9)
        XCTAssertEqual(diff.changed, 6)
        XCTAssertEqual(pixel(diff.mask, 55, 36)[3], 190)
        XCTAssertEqual(pixel(diff.mask, 55, 24)[3], 0)
        XCTAssertEqual(try Difference.compare(left, to: right, tolerance: 10).changed, 0)
        XCTAssertThrowsError(try Difference.compare(left, to: sample(width: 91), tolerance: 0))
    }
    func testRefusesInvalidImageAndOversizedExport() {
        XCTAssertThrowsError(try CGImage.load(Data("not an image".utf8)))
        XCTAssertThrowsError(try CGImage.bitmap(CGSize(width: 16000, height: 16000)) { _ in })
    }
    func testPrivacyMatchers() {
        var options = ScanOptions()
        for text in ["name+test@domain.com", "token: 1234 5678 1234", "10.0.0.1", "API_KEY = example", "Password"] {
            XCTAssertTrue(options.matches(text))
        }
        XCTAssertFalse(options.matches("Checkout  $198.00"))
        options.terms = " name, headphones "
        XCTAssertTrue(options.matches("Studio HEADPHONES"))
        options.email = false
        XCTAssertFalse(options.matches("qa@example.test"))
    }
}
