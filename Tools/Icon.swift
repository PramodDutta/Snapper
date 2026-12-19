import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
func color(_ n: Int) -> CGColor {
    NSColor(
        srgbRed: CGFloat(n >> 16 & 255) / 255, green: CGFloat(n >> 8 & 255) / 255, blue: CGFloat(n & 255) / 255,
        alpha: 1
    ).cgColor
}
func icon(_ pixels: Int) -> Data {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let factor = CGFloat(pixels) / 1024
    ctx.scaleBy(x: factor, y: factor)
    let box = CGRect(x: 100, y: 100, width: 824, height: 824)
    let plate = CGPath(roundedRect: box, cornerWidth: 186, cornerHeight: 186, transform: nil)
    ctx.saveGState()
    ctx.setFillColor(color(0x057465))
    ctx.setShadow(
        offset: CGSize(width: 0, height: -10 * factor), blur: 22 * factor,
        color: NSColor.black.withAlphaComponent(0.32).cgColor)
    ctx.addPath(plate)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(plate)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: cs, colors: [color(0x104357), color(0x087E78), color(0x2FC49B), color(0xABF4C0)] as CFArray,
        locations: [0, 0.43, 0.82, 1])!
    ctx.drawLinearGradient(
        gradient, start: CGPoint(x: 290, y: 40), end: CGPoint(x: 814, y: 992),
        options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
    ctx.setLineWidth(10)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.24).cgColor)
    ctx.addPath(plate)
    ctx.strokePath()
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setShadow(
        offset: CGSize(width: 0, height: -8 * factor), blur: 14 * factor,
        color: NSColor.black.withAlphaComponent(0.19).cgColor)
    ctx.setLineWidth(62)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.translateBy(x: 512, y: 512)
    for _ in 0..<4 {
        ctx.move(to: CGPoint(x: 130, y: 255))
        ctx.addArc(tangent1End: CGPoint(x: 255, y: 255), tangent2End: CGPoint(x: 255, y: 130), radius: 88)
        ctx.addLine(to: CGPoint(x: 255, y: 130))
        ctx.strokePath()
        ctx.rotate(by: .pi / 2)
    }
    ctx.setLineWidth(78)
    ctx.move(to: CGPoint(x: -125, y: -2))
    ctx.addLine(to: CGPoint(x: -40, y: -88))
    ctx.addLine(to: CGPoint(x: 133, y: 95))
    ctx.strokePath()
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}
for size in [16, 32, 128, 256, 512] {
    for retina in [false, true] {
        let name = "icon_\(size)x\(size)" + (retina ? "@2x" : "") + ".png"
        try icon(size * (retina ? 2 : 1)).write(to: output.appendingPathComponent(name))
    }
}
