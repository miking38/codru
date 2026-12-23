import AppKit
import SwiftUI

enum Theme {
    static let front = dynamic(0x1F6F5C, 0x1A5748)
    static let accent = dynamic(0x1F6F5C, 0x5CC4A6)
    static let lamp = dynamic(0xB26B00, 0xFFCB47)
    static let inside = dynamic(0xEDF2EF, 0x131A18)
    static let card = dynamic(0xFFFFFF, 0x1F2926)
    static let line = dynamic(0xD6DFDA, 0x2F3C38)
    static let ink = dynamic(0x16302A, 0xE6F0EC)
    static let faint = dynamic(0x5B6F68, 0x9DB0A9)

    private static func dynamic(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) {
            let hex = $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }

    /// 메뉴바 아이콘. 종이가 살짝 나온 서랍, 손잡이는 codru의 u.
    static let menuBarIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()
            let front = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 2.25, width: 14.5, height: 8.5), xRadius: 2, yRadius: 2)
            front.lineWidth = 1.5
            front.stroke()
            let paper = NSBezierPath()
            paper.move(to: NSPoint(x: 4.5, y: 10.75))
            paper.line(to: NSPoint(x: 4.5, y: 15.5))
            paper.line(to: NSPoint(x: 13.5, y: 15.5))
            paper.line(to: NSPoint(x: 13.5, y: 10.75))
            paper.lineWidth = 1.5
            paper.lineJoinStyle = .round
            paper.stroke()
            let handle = NSBezierPath()
            handle.move(to: NSPoint(x: 6.75, y: 8))
            handle.appendArc(withCenter: NSPoint(x: 9, y: 7), radius: 2.25, startAngle: 180, endAngle: 360)
            handle.line(to: NSPoint(x: 11.25, y: 8))
            handle.lineWidth = 1.5
            handle.lineCapStyle = .round
            handle.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = appName
        return image
    }()
}

/// 서랍 손잡이. codru의 u
struct Handle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width / 2, rect.height)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - radius))
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.midX, y: rect.maxY), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.maxY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: radius)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}
