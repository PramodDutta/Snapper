import AppKit

enum Example {
    static let report = Report(
        title: "Checkout overcharges by $20", severity: "High",
        caseID: "CART-024", build: "Demo store",
        steps: "Add two pairs of headphones.\nSelect free shipping.\nReview the total at checkout.",
        expected: "The total should be $198.00.", actual: "The total is $218.00 with free shipping.")
    static var art: Composition { make() }
    static func make(corrected: Bool = false) -> Composition {
        let image = try! CGImage.bitmap(CGSize(width: 1060, height: 704)) { ctx in
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ hex: Int) {
                ctx.setFillColor(Ink(hex).color.cgColor)
                ctx.addPath(
                    CGPath(
                        roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
                        transform: nil))
                ctx.fillPath()
            }
            func type(
                _ str: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight = .regular,
                _ hex: Int = 0x191923, center: Bool = false, right: Bool = false
            ) {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: size, weight: weight),
                    .foregroundColor: Ink(hex).color,
                ]
                let width = (str as NSString).size(withAttributes: attrs).width
                (str as NSString).draw(
                    at: CGPoint(x: x - (center ? width / 2 : right ? width : 0), y: y), withAttributes: attrs)
            }
            func symbol(_ name: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: Int) {
                let config = NSImage.SymbolConfiguration(paletteColors: [Ink(hex).color])
                let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(
                    config)
                icon?.draw(
                    in: NSRect(x: x, y: y, width: w, height: h), from: .zero, operation: .sourceOver, fraction: 1,
                    respectFlipped: true, hints: nil)
            }
            box(0, 0, 1060, 704, 0, 0xFFFFFF)
            box(0, 0, 1060, 75, 0, 0xF2F2F6)
            box(0, 74, 1060, 1, 0, 0xDDDFE6)
            for (i, hex) in [0xFF6058, 0xFFBD2D, 0x28C840].enumerated() {
                box(28 + CGFloat(i) * 28, 29, 17, 17, 8.5, hex)
            }
            symbol("chevron.left", 140, 26, 16, 23, 0x676978)
            symbol("chevron.right", 190, 26, 16, 23, 0xB7BAC4)
            box(275, 15, 512, 45, 14, 0xFFFFFF)
            symbol("lock.fill", 409, 27, 17, 21, 0x838593)
            type("shop.test / checkout", 441, 23, 22, .medium, 0x5A5C69)
            symbol("arrow.clockwise", 744, 26, 24, 24, 0x777986)
            symbol("square.and.arrow.up", 934, 20, 30, 32, 0x656875)
            symbol("plus", 992, 24, 26, 26, 0x656875)

            type("Order summary", 74, 118, 43, .bold)
            type("2 items", 984, 134, 24, .medium, 0x787987, right: true)
            box(76, 198, 908, 2, 0, 0xEDEDF1)
            box(76, 229, 130, 130, 22, 0xEDEBF9)
            // The sample product illustration is drawn locally so the example also works offline.
            ctx.saveGState()
            ctx.translateBy(x: 141, y: 294)
            ctx.rotate(by: -0.22)
            for (width, hex) in [(12.0, 0x28243E), (7.0, 0x696483), (3.0, 0x9892B5)] {
                ctx.setLineWidth(width)
                ctx.setStrokeColor(Ink(hex).color.cgColor)
                ctx.addArc(
                    center: CGPoint(x: 0, y: -2), radius: 39, startAngle: -.pi - 0.22, endAngle: 0.22,
                    clockwise: false)
                ctx.strokePath()
            }
            for d in [-1.0, 1.0] {
                ctx.saveGState()
                ctx.scaleBy(x: d, y: 1)
                ctx.translateBy(x: 35, y: 18)
                ctx.rotate(by: 0.26)
                box(-3, -20, 12, 40, 6, 0x4B465F)
                box(-15, -27, 21, 56, 9, 0x252339)
                box(-11, -25, 13, 49, 6, 0x666082)
                box(-23, -25, 14, 52, 6, 0x312F46)
                box(-20, -23, 5, 46, 2, 0x494360)
                ctx.restoreGState()
            }
            ctx.restoreGState()
            type("Studio Headphones", 236, 254, 30, .semibold)
            type("Wireless  ·  Midnight", 236, 302, 24, .regular, 0x787987)
            box(622, 264, 157, 60, 15, 0xDDDEE7)
            box(624, 266, 153, 56, 13, 0xFFFFFF)
            type("−", 650, 275, 29, .regular, 0x707182, center: true)
            type("2", 700, 277, 26, .medium, center: true)
            type("+", 750, 275, 29, .regular, 0x707182, center: true)
            type("$198.00", 984, 276, 29, .semibold, right: true)
            box(76, 387, 908, 2, 0, 0xEDEDF1)
            type("Subtotal", 76, 414, 27, .regular, 0x626472)
            type("$198.00", 984, 414, 27, .medium, right: true)
            type("Shipping", 76, 468, 27, .regular, 0x626472)
            type("Free", 984, 468, 27, .medium, 0x14926D, right: true)
            type("Total", 76, 535, 34, .bold)
            type(corrected ? "$198.00" : "$218.00", 984, 535, 34, .bold, right: true)
            box(76, 608, 908, 72, 16, 0x252337)
            type("Continue to payment   →", 530, 626, 28, .semibold, 0xFFFFFF, center: true)
        }
        let marks = [
            Mark(kind: .pin, start: CGPoint(x: 581, y: 294), end: .zero, weight: 4.7, label: "1"),
            Mark(kind: .pin, start: CGPoint(x: 873, y: 485), end: .zero, weight: 4.7, label: "2"),
            Mark(kind: .pin, start: CGPoint(x: 205, y: 555), end: .zero, weight: 4.7, label: "3"),
            Mark(kind: .box, start: CGPoint(x: 828, y: 522), end: CGPoint(x: 1003, y: 586), weight: 5),
            Mark(kind: .arrow, start: CGPoint(x: 640, y: 554), end: CGPoint(x: 807, y: 554), weight: 6),
            Mark(kind: .text, start: CGPoint(x: 341, y: 535), end: .zero, weight: 5.8, label: "Expected $198.00"),
        ]
        return Composition(source: Source(image), style: Style(), marks: marks)
    }
}
