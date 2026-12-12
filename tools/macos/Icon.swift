// Draw the lens at each icon resolution so that Finder does not need to scale it.
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
func ink(_ rgb: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
func disk(_ d: CGFloat, _ top: Int, _ bottom: Int) {
    let path = NSBezierPath(ovalIn: CGRect(x: -d/2, y: -d/2, width: d, height: d))
    NSGradient(starting: ink(top), ending: ink(bottom))!.draw(in: path, angle: -75)
}
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let cg = context.cgContext
        cg.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
        cg.translateBy(x: 512, y: 512)
        let base = NSBezierPath(roundedRect: CGRect(x: -412, y: -412, width: 824, height: 824),
                                xRadius: 184, yRadius: 184)
        NSGradient(starting: ink(0x526275), ending: ink(0x101724))!.draw(in: base, angle: -75)
        disk(710, 0xe4e8ee, 0x74818a)
        disk(670, 0x171d25, 0x384456)
        disk(566, 0x738396, 0x0c0f18)
        disk(552, 0x10141d, 0x151e29)
        for i in 0..<8 {
            cg.saveGState()
            cg.rotate(by: CGFloat(i) * .pi / 4)
            let blade = NSBezierPath()
            blade.move(to: CGPoint(x: -66, y: 152))
            blade.line(to: CGPoint(x: 58, y: 152))
            blade.line(to: CGPoint(x: 174, y: 240))
            blade.line(to: CGPoint(x: -47, y: 252))
            blade.close()
            NSGradient(starting: ink(0x526079), ending: ink(0x253144))!.draw(in: blade, angle: 70)
            cg.restoreGState()
        }
        disk(267, 0x16324b, 0x3883ba)
        disk(235, 0x233b78, 0x0b1627)
        ink(0x9bd8fe).setFill()
        NSBezierPath(ovalIn: CGRect(x: -74, y: 16, width: 62, height: 48)).fill()
        ink(0xff7740).setFill()
        NSBezierPath(ovalIn: CGRect(x: -17, y: 289, width: 34, height: 34)).fill()
        NSGraphicsContext.restoreGraphicsState()
        let path = folder.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: path)
    }
}
