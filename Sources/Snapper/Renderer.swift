import AppKit

struct Composition {
    var source: Source
    var style: Style
    var marks: [Mark] = []
    var photo: CGImage?
    var masks: [CGRect] = []
    var difference: CGImage?

    var layout: Layout { Layout(self) }
    struct Layout {
        let canvas, card, content: CGRect
        let output: CGSize
        init(_ art: Composition) {
            let style = art.style
            let size = art.source.image.pixelSize
            let dx = style.balance ? art.source.edges.x : 0
            let dy = style.balance ? art.source.edges.y : 0
            let w = size.width + style.inset * 2 + abs(dx)
            let h = size.height + style.inset * 2 + abs(dy)
            var width = w + style.padding * 2
            var height = h + style.padding * 2
            let custom = style.aspect == .custom
            if let units = style.aspect.units {
                let scale = ceil(max(width / units.width, height / units.height))
                width = scale * units.width
                height = scale * units.height
            } else if custom {
                let fit = max(width / CGFloat(style.width), height / CGFloat(style.height))
                width = fit * CGFloat(style.width)
                height = fit * CGFloat(style.height)
            }
            canvas = CGRect(x: 0, y: 0, width: width, height: height)
            let left = (canvas.width - w) / 2
            let top = (canvas.height - h) / 2
            card = CGRect(x: custom ? left : floor(left), y: custom ? top : floor(top), width: w, height: h)
            content = CGRect(
                x: card.minX + style.inset + max(0, dx),
                y: card.minY + style.inset + max(0, dy), width: size.width, height: size.height)
            output = custom ? CGSize(width: style.width, height: style.height) : canvas.size
        }
    }

    func render(flatten: Bool = false) throws -> CGImage {
        let frame = layout
        // Mask at source resolution first so interpolation cannot blend covered
        // pixels into adjacent pixels during a custom resize.
        var protectedSource: CGImage?
        if style.aspect == .custom && (!masks.isEmpty || marks.contains(where: { $0.kind == .redact })) {
            protectedSource = try CGImage.bitmap(source.image.pixelSize) { ctx in
                source.image.paint(in: source.image.pixelRect, on: ctx)
                coverPrivateAreas(ctx)
            }
        }
        return try CGImage.bitmap(frame.output) { ctx in
            if flatten {
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fill(CGRect(origin: .zero, size: frame.output))
            }
            ctx.scaleBy(x: frame.output.width / frame.canvas.width, y: frame.output.height / frame.canvas.height)
            draw(on: ctx, protectedSource: protectedSource)
        }
    }

    private func coverPrivateAreas(_ ctx: CGContext) {
        ctx.setFillColor(NSColor.black.cgColor)
        for mark in marks where mark.kind == .redact { ctx.fill(mark.bounds.integral) }
        for box in masks { ctx.fill(box.integral) }
    }

    func draw(on ctx: CGContext, selected: UUID? = nil, protectedSource: CGImage? = nil) {
        let frame = layout
        ctx.saveGState()
        ctx.clip(to: frame.canvas)
        ctx.interpolationQuality = .high
        style.background.paint(frame.canvas, color: style.fill, photo: photo, ctx: ctx)
        let radius = min(style.radius, frame.card.width / 2, frame.card.height / 2)
        let clip = CGPath(roundedRect: frame.card, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if style.shadow > 0 {
            ctx.saveGState()
            ctx.addRect(frame.canvas)
            ctx.addPath(clip)
            ctx.clip(using: .evenOdd)
            let px = hypot(ctx.ctm.a, ctx.ctm.c)
            ctx.setShadow(
                offset: CGSize(width: 0, height: -0.55 * style.shadow * px),
                blur: style.shadow * px, color: NSColor.black.withAlphaComponent(0.34).cgColor)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.addPath(clip)
            ctx.fillPath()
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        if frame.content != frame.card {
            ctx.setFillColor((style.insetColor ?? source.edges.color).color.cgColor)
            ctx.fill(frame.card)
        }
        ctx.translateBy(x: frame.content.minX, y: frame.content.minY)
        ctx.clip(to: source.image.pixelRect)
        (protectedSource ?? source.image).paint(in: source.image.pixelRect, on: ctx)
        difference?.paint(in: source.image.pixelRect, on: ctx)
        for mark in marks where mark.kind != .redact { mark.draw(on: ctx) }
        coverPrivateAreas(ctx)
        if let selected, let mark = marks.first(where: { $0.id == selected }) {
            let unit = 1.5 / max(0.01, abs(ctx.ctm.a))
            let box = mark.frame.insetBy(dx: -3 * unit, dy: -3 * unit)
            ctx.setLineWidth(unit)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.stroke(box)
            ctx.setStrokeColor(Ink.blue.color.cgColor)
            ctx.setLineDash(phase: 0, lengths: [4 * unit, 3 * unit])
            ctx.stroke(box)
        }
        ctx.restoreGState()
        if style.watermark && !style.signature.isEmpty {
            let font = NSFont.systemFont(ofSize: min(64, max(10, frame.canvas.width * 0.022)), weight: .semibold)
            let text = style.signature as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
            let size = text.size(withAttributes: attributes)
            let margin = font.pointSize * 0.56
            let scale = min(1, (frame.canvas.width - margin * 2) / max(1, size.width))
            if scale > 0 {
                ctx.saveGState()
                ctx.translateBy(
                    x: frame.canvas.maxX - margin - size.width * scale,
                    y: frame.canvas.maxY - margin - size.height * scale)
                ctx.scaleBy(x: scale, y: scale)
                ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: NSColor.black.cgColor)
                text.draw(at: .zero, withAttributes: attributes)
                ctx.restoreGState()
            }
        }
        ctx.restoreGState()
    }
}

extension Mark {
    func draw(on ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setLineWidth(weight)
        ctx.setStrokeColor(color.color.cgColor)
        ctx.setFillColor(color.color.cgColor)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        switch kind {
        case .text:
            (label as NSString).draw(at: start, withAttributes: [.font: font, .foregroundColor: color.color])
        case .arrow:
            let dx = end.x - start.x
            let dy = end.y - start.y
            let length = hypot(dx, dy)
            guard length > 0 else { return }
            ctx.translateBy(x: end.x, y: end.y)
            ctx.rotate(by: atan2(dy, dx))
            let head = min(weight * 5.0, length * 0.6)
            ctx.move(to: CGPoint(x: -length, y: 0))
            ctx.addLine(to: CGPoint(x: -head * 0.45, y: 0))
            ctx.strokePath()
            ctx.move(to: .zero)
            ctx.addLine(to: CGPoint(x: -head, y: -head * 0.46))
            ctx.addLine(to: CGPoint(x: -head * 0.75, y: 0))
            ctx.addLine(to: CGPoint(x: -head, y: head * 0.46))
            ctx.closePath()
            ctx.fillPath()
        case .box:
            if oval {
                ctx.strokeEllipse(in: bounds)
            } else {
                ctx.addPath(
                    CGPath(roundedRect: bounds, cornerWidth: weight * 1.8, cornerHeight: weight * 1.8, transform: nil)
                )
                ctx.strokePath()
            }
        case .pin:
            ctx.fillEllipse(in: frame)
            ctx.setLineWidth(weight * 0.65)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.strokeEllipse(in: frame)
            let ink: NSColor = color.r * 0.3 + color.g * 0.59 + color.b * 0.11 > 0.7 ? .black : .white
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: weight * (label.count > 2 ? 4 : 5.3), weight: .bold),
                .foregroundColor: ink,
            ]
            let size = (label as NSString).size(withAttributes: attrs)
            (label as NSString).draw(
                at: CGPoint(x: start.x - size.width / 2, y: start.y - size.height / 2), withAttributes: attrs)
        case .pen:
            ctx.move(to: start)
            ctx.addLines(between: path)
            ctx.addLine(to: end)
            ctx.strokePath()
        case .crop:
            ctx.setStrokeColor(Ink.blue.color.cgColor)
            ctx.setFillColor(Ink.blue.color.withAlphaComponent(0.14).cgColor)
            ctx.fill(bounds)
            ctx.stroke(bounds)
        case .select, .redact: break
        }
    }
}

extension Backdrop {
    func paint(_ rect: CGRect, color: Ink, photo: CGImage?, ctx: CGContext) {
        if self == .none { return }
        if self == .photo || self == .desktop, let photo {
            let scale = max(rect.width / CGFloat(photo.width), rect.height / CGFloat(photo.height))
            let w = CGFloat(photo.width) * scale
            let h = CGFloat(photo.height) * scale
            photo.paint(in: CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h), on: ctx)
            return
        }
        let colors = palette.map { Ink($0).color.cgColor }
        guard colors.count >= 2 else {
            ctx.setFillColor(color.color.cgColor)
            ctx.fill(rect)
            return
        }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.clip(to: rect)
        ctx.translateBy(x: rect.minX, y: rect.minY)
        ctx.scaleBy(x: rect.width, y: rect.height)
        let gradient = CGGradient(
            colorsSpace: CGImage.sRGB, colors: Array(colors.prefix(2)) as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0.85, y: 1), options: [.drawsAfterEndLocation])
        if self == .desktop {
            ctx.setFillColor(Ink(0x4684A1).color.cgColor)
            ctx.fill(CGRect(x: 0, y: 0.55, width: 1, height: 0.45))
            for (i, shade) in [0x7D9FB5, 0x3B677A, 0x22465B].enumerated() {
                let f = Double(i) * 0.12
                ctx.setFillColor(Ink(shade).color.cgColor)
                ctx.move(to: CGPoint(x: 0, y: 0.52 + f))
                for j in 0...12 {
                    let x = Double(j) / 12
                    ctx.addLine(to: CGPoint(x: x, y: 0.47 + f + sin(x * 8 + f * 12) * 0.08 + sin(x * 33) * 0.037))
                }
                ctx.addLine(to: CGPoint(x: 1, y: 0.58 + f))
                ctx.addLine(to: CGPoint(x: 0, y: 0.58 + f))
                ctx.closePath()
                ctx.fillPath()
            }
            return
        }
        guard colors.count == 5 else { return }
        for (i, x, y, r) in [(2, 0.06, 0.88, 0.8), (3, 0.94, 0.03, 0.72), (4, 0.67, 0.64, 0.53)] {
            let c = colors[i]
            let g = CGGradient(
                colorsSpace: CGImage.sRGB, colors: [c, c.copy(alpha: 0.7)!, c.copy(alpha: 0)!] as CFArray,
                locations: [0, 0.44, 1])!
            let center = CGPoint(x: x, y: y)
            ctx.drawRadialGradient(
                g, startCenter: center, startRadius: 0, endCenter: center, endRadius: r, options: [])
        }
    }
}
