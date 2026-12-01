// Vẽ icon Recent Files vào một thư mục .iconset: swift tools/make-icon.swift <out.iconset>
// Nền squircle trắng, một trục thời gian dọc bên trái, bốn "file" màu theo định dạng
// (Markdown xanh lục, PDF đỏ, Word xanh dương, Excel xanh lá đậm) xếp từ mới tới cũ.
import AppKit

let out = CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func draw(_ s: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(s), pixelsHigh: Int(s),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let k = s / 1024

    let body = NSRect(x: 100 * k, y: 100 * k, width: 824 * k, height: 824 * k)
    let squircle = NSBezierPath(roundedRect: body, xRadius: 185 * k, yRadius: 185 * k)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x000000, 0.28)
    shadow.shadowBlurRadius = 28 * k
    shadow.shadowOffset = NSSize(width: 0, height: -10 * k)
    shadow.set()
    NSGradient(colors: [color(0xFFFFFF), color(0xEEF1F4)])!.draw(in: squircle, angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    color(0x000000, 0.10).setStroke(); squircle.lineWidth = 3 * k; squircle.stroke()

    // Trục thời gian
    let axisX = 265 * k
    let axis = NSBezierPath(roundedRect: NSRect(x: axisX - 9 * k, y: 215 * k, width: 18 * k, height: 600 * k),
                            xRadius: 9 * k, yRadius: 9 * k)
    color(0xC9D0D8).setFill(); axis.fill()

    let rows: [(UInt32, CGFloat)] = [(0x1F8A5B, 1.0), (0xD93B30, 0.86), (0x2B6CD8, 0.72), (0x1D6B3A, 0.58)]
    for (i, (hex, alpha)) in rows.enumerated() {
        let cy = (735 - CGFloat(i) * 160) * k
        // chấm trên trục
        let dot = NSBezierPath(ovalIn: NSRect(x: axisX - 30 * k, y: cy - 30 * k, width: 60 * k, height: 60 * k))
        color(0xFFFFFF).setFill(); dot.fill()
        color(hex, alpha).setStroke(); dot.lineWidth = 14 * k; dot.stroke()
        // thẻ file
        let card = NSRect(x: 345 * k, y: cy - 52 * k, width: (470 - CGFloat(i) * 40) * k, height: 104 * k)
        let path = NSBezierPath(roundedRect: card, xRadius: 26 * k, yRadius: 26 * k)
        color(hex, alpha).setFill(); path.fill()
        let line = NSBezierPath(roundedRect: NSRect(x: card.minX + 34 * k, y: cy - 10 * k,
                                                    width: card.width * 0.55, height: 20 * k),
                                xRadius: 10 * k, yRadius: 10 * k)
        color(0xFFFFFF, 0.85).setFill(); line.fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let png = draw(CGFloat(base * scale)).representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
    }
}
