// 앱 아이콘을 그려 iconset으로 저장한다. 사용: swift scripts/make-icon.swift <출력.iconset>
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func shadowed(_ alpha: CGFloat, _ blur: CGFloat, _ dy: CGFloat, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x06231B, alpha)
    shadow.shadowBlurRadius = blur
    shadow.shadowOffset = NSSize(width: 0, height: dy)
    shadow.set()
    body()
    NSGraphicsContext.restoreGraphicsState()
}

/// 서랍 두 칸짜리 장. 위 칸이 열려 카드 두 장(글과 사진)이 나와 있고, 손잡이는 u.
func draw() {
    let body = rounded(NSRect(x: 100, y: 100, width: 824, height: 824), 186)
    shadowed(0.35, 24, -10) { color(0x1F6F5C).setFill(); body.fill() }
    NSGraphicsContext.saveGraphicsState()
    body.addClip()
    NSGradient(starting: color(0x2C8C74), ending: color(0x175446))!.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: -90)

    // 열린 서랍 안쪽
    color(0x0E372D).setFill()
    rounded(NSRect(x: 190, y: 400, width: 644, height: 230), 40).fill()

    // 사진 카드
    NSGraphicsContext.saveGraphicsState()
    let tilt = NSAffineTransform()
    tilt.translateX(by: 610, yBy: 560)
    tilt.rotate(byDegrees: -9)
    tilt.concat()
    shadowed(0.35, 18, -6) { color(0x8CC7F0).setFill(); rounded(NSRect(x: -135, y: -170, width: 270, height: 400), 34).fill() }
    color(0xFFF3C4).setFill()
    NSBezierPath(ovalIn: NSRect(x: 20, y: 115, width: 70, height: 70)).fill()
    let hill = NSBezierPath()
    hill.move(to: NSPoint(x: -135, y: -120)); hill.line(to: NSPoint(x: -135, y: 40)); hill.line(to: NSPoint(x: -50, y: 110))
    hill.line(to: NSPoint(x: 40, y: 20)); hill.line(to: NSPoint(x: 90, y: 65)); hill.line(to: NSPoint(x: 135, y: 25))
    hill.line(to: NSPoint(x: 135, y: -120)); hill.close()
    color(0x3E7CB1).setFill()
    hill.fill()
    NSGraphicsContext.restoreGraphicsState()

    // 글 카드
    NSGraphicsContext.saveGraphicsState()
    let lean = NSAffineTransform()
    lean.translateX(by: 405, yBy: 560)
    lean.rotate(byDegrees: 6)
    lean.concat()
    shadowed(0.35, 18, -6) { color(0xFFFFFF).setFill(); rounded(NSRect(x: -140, y: -170, width: 280, height: 420), 34).fill() }
    color(0xB9C9C3).setFill()
    for (index, width) in [190, 150, 180].enumerated() {
        rounded(NSRect(x: -95, y: 160 - CGFloat(index) * 62, width: CGFloat(width), height: 28), 14).fill()
    }
    NSGraphicsContext.restoreGraphicsState()

    // 서랍 앞판과 u 손잡이
    shadowed(0.45, 30, -12) { color(0xFFCB47).setFill(); rounded(NSRect(x: 160, y: 190, width: 704, height: 330), 56).fill() }
    NSGradient(starting: color(0xFFD96B), ending: color(0xFBBB2C))!.draw(in: rounded(NSRect(x: 160, y: 190, width: 704, height: 330), 56), angle: -90)
    let handle = NSBezierPath()
    handle.move(to: NSPoint(x: 412, y: 412))
    handle.appendArc(withCenter: NSPoint(x: 512, y: 372), radius: 100, startAngle: 180, endAngle: 360)
    handle.line(to: NSPoint(x: 612, y: 412))
    handle.lineWidth = 50
    handle.lineCapStyle = .round
    color(0x175446).setStroke()
    handle.stroke()
    NSGraphicsContext.restoreGraphicsState()
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(pixels) / 1024)
        transform.concat()
        draw()
        NSGraphicsContext.current?.flushGraphics()
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
    }
}
