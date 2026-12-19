import AppKit
import UniformTypeIdentifiers
import Vision

extension CGImage {
    var pixelSize: CGSize { CGSize(width: width, height: height) }
    var pixelRect: CGRect { CGRect(origin: .zero, size: pixelSize) }

    static func load(_ data: Data, maxSide: Int = 32768) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let w = properties[kCGImagePropertyPixelWidth] as? Int,
            let h = properties[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0
        else {
            throw SnapError("Choose a readable image file.")
        }
        let edge = min(max(w, h), maxSide)
        guard maxSide < 8192 || (edge == max(w, h) && Double(w) * Double(h) <= 48_000_000) else {
            throw SnapError("Please use an image of up to 48 megapixels and 32,768 px per side.")
        }
        let options =
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: edge,
                kCGImageSourceShouldCacheImmediately: true,
            ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else {
            throw SnapError("Couldn’t decode the image.")
        }
        return image
    }

    func encoded(_ type: UTType = .png) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw SnapError("This export format is unavailable.")
        }
        CGImageDestinationAddImage(dest, self, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw SnapError("Couldn’t encode this image.") }
        return data as Data
    }

    // The editor, analysis and exports all use top-left, source-pixel coordinates.
    static func bitmap(_ size: CGSize, draw: (CGContext) -> Void) throws -> CGImage {
        guard size.width.isFinite, size.height.isFinite, size.width >= 1, size.height >= 1,
            size.width <= 32768, size.height <= 32768, size.width * size.height <= 64_000_000,
            let context = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height),
                bitsPerComponent: 8, bytesPerRow: 0, space: sRGB,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            throw SnapError(
                "Output is too large. Use Custom size to export up to 64 megapixels and 32,768 px per side.")
        }
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw(context)
        NSGraphicsContext.restoreGraphicsState()
        guard let image = context.makeImage() else { throw SnapError("Couldn’t render the screenshot.") }
        return image
    }

    func paint(in rect: CGRect, on ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(self, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    static var sRGB: CGColorSpace { CGColorSpace(name: CGColorSpace.sRGB)! }
    func rgba() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { data in
            let ctx = CGContext(
                data: data.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: 4 * width, space: CGImage.sRGB,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(self, in: pixelRect)
        }
        return bytes
    }
}

struct Edges {
    var color: Ink = .white
    var detected = false
    var x = 0.0
    var y = 0.0
    static func detect(_ image: CGImage) -> Edges {
        let scale = min(1, 640 / max(image.pixelSize.width, image.pixelSize.height))
        let size = CGSize(
            width: max(1, (image.pixelSize.width * scale).rounded()),
            height: max(1, (image.pixelSize.height * scale).rounded()))
        guard
            let sample = try? CGImage.bitmap(
                size,
                draw: {
                    image.paint(in: CGRect(origin: .zero, size: size), on: $0)
                })
        else { return Edges() }
        let pixels = sample.rgba()
        let w = sample.width
        let h = sample.height
        let corners = [0, w - 1, w * (h - 1), w * h - 1].map { $0 * 4 }
        func similar(_ i: Int, _ j: Int) -> Bool {
            for channel in 0..<4 where abs(Int(pixels[i + channel]) - Int(pixels[j + channel])) > 12 { return false }
            return true
        }
        guard
            let ref = corners.first(where: { i in
                pixels[i + 3] > 240 && corners.filter { similar($0, i) }.count >= 3
            })
        else { return Edges() }
        var edges = Edges(
            color: Ink(Int(pixels[ref]) << 16 | Int(pixels[ref + 1]) << 8 | Int(pixels[ref + 2])), detected: true)
        var left = w
        var right = -1
        var top = h
        var bottom = -1
        for j in 0..<h {
            for i in 0..<w where !similar((j * w + i) * 4, ref) {
                left = min(left, i)
                right = max(right, i)
                top = min(top, j)
                bottom = max(bottom, j)
            }
        }
        if right >= left {
            edges.x = (CGFloat(w - 1 - right - left) / scale).rounded()
            edges.y = (CGFloat(h - 1 - bottom - top) / scale).rounded()
        }
        return edges
    }
}

struct Source {
    let id = UUID()
    let image: CGImage
    let edges: Edges
    init(_ image: CGImage) {
        self.image = image
        edges = .detect(image)
    }
}

struct Difference {
    let mask: CGImage
    let changed: Int
    let tolerance: Int
    var summary: String {
        let pct = 100 * Double(changed) / Double(mask.width * mask.height)
        return "\(changed.formatted()) px (\(String(format: "%.2f", pct))%) changed at tolerance \(tolerance)/255"
    }
    static func compare(_ image: CGImage, to baseline: CGImage, tolerance: Int) throws -> Difference {
        guard image.pixelSize == baseline.pixelSize else {
            throw SnapError(
                "Choose a baseline of \(image.width) × \(image.height) px. The selected file is \(baseline.width) × \(baseline.height) px."
            )
        }
        guard image.width * image.height <= 32_000_000 else {
            throw SnapError("Pixel comparison supports screenshots up to 32 megapixels.")
        }
        let a = image.rgba()
        let b = baseline.rgba()
        var bytes = [UInt8](repeating: 0, count: a.count)
        var changed = 0
        for i in stride(from: 0, to: a.count, by: 4) {
            if abs(Int(a[i]) - Int(b[i])) > tolerance || abs(Int(a[i + 1]) - Int(b[i + 1])) > tolerance
                || abs(Int(a[i + 2]) - Int(b[i + 2])) > tolerance || abs(Int(a[i + 3]) - Int(b[i + 3])) > tolerance
            {
                changed += 1
                bytes[i] = 190
                bytes[i + 1] = 0
                bytes[i + 2] = 76
                bytes[i + 3] = 190
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
            let mask = CGImage(
                width: image.width, height: image.height, bitsPerComponent: 8,
                bitsPerPixel: 32, bytesPerRow: 4 * image.width, space: CGImage.sRGB,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw SnapError("Insufficient memory for comparison.") }
        return Difference(mask: mask, changed: changed, tolerance: tolerance)
    }
}

struct TextLine {
    let text: String
    let rect: CGRect
    static func read(_ image: CGImage) throws -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap {
            guard let value = $0.topCandidates(1).first else { return nil }
            var box = VNImageRectForNormalizedRect($0.boundingBox, image.width, image.height)
            box.origin.y = CGFloat(image.height) - box.maxY
            let gap = max(4, box.height * 0.23)
            return TextLine(
                text: value.string, rect: box.insetBy(dx: -gap, dy: -gap).integral.intersection(image.pixelRect))
        }
    }
}
