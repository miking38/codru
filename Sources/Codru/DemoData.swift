import AVFoundation
import AppKit
import CodruCore

/// 화면 확인과 README 이미지에 쓰는 가짜 데이터. 임시 폴더만 쓰고 실제 클립보드나 파일은 읽지 않는다.
enum DemoData {
    static func settings() -> AppSettings {
        let suite = "com.miking38.codru.demo"
        UserDefaults().removePersistentDomain(forName: suite)
        return AppSettings(defaults: UserDefaults(suiteName: suite)!)
    }

    static func store(empty: Bool = false) throws -> ItemStore {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("codru-demo-\(UUID().uuidString)")
        let source = base.appendingPathComponent("source")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let store = try ItemStore(root: base.appendingPathComponent("store"), trash: { try FileManager.default.removeItem(at: $0) })
        if empty { return store }
        let now = Date()
        func ago(_ hours: Double) -> Date { now.addingTimeInterval(-hours * Retention.hour) }

        try store.addText(L("임시 주차 번호 B2-147", "Parking spot B2-147"), now: ago(23.4))
        try store.addText(L("서울시 가상구 예시로 12, 3층", "12 Example Street, Floor 3"), now: ago(9))
        for (link, hours) in [(L("https://www.example.org/wiki/%EC%84%9C%EB%9E%8D", "https://www.example.org/wiki/Drawer"), 23.5), ("https://maps.example.net/search?q=picnic+spots&sort=near", 11),
                              ("https://example.com/spring-picnic/checklist", 5), ("https://example.com/recipes/lemonade", 4), ("www.example.org/news", 0.7)] {
            try store.addText(link, kind: .link, now: ago(hours))
        }
        // 여러 번 복사한 링크
        for hours in [8.0, 6, 3.5] { try store.addText("https://example.com/spring-picnic/checklist", kind: .link, now: ago(hours)) }
        for (link, hours) in [("https://drawer-club.slack.com/archives/C0DEMO001/p1798000000123456", 7.0),
                              ("https://drawer-club.slack.com/archives/C0DEMO001/p1798003600123456?thread_ts=1798000000.123456", 6),
                              ("https://picnic-crew.slack.com/archives/C0DEMO002", 2)] {
            try store.addText(link, kind: .link, now: ago(hours))
        }
        try store.addText("https://drawer-club.slack.com/archives/C0DEMO001/p1798000000123456", kind: .link, now: ago(1.5))
        try store.addText("SELECT name, count(*)\nFROM drawers\nGROUP BY name;", now: ago(3))
        try store.addText(L("다음 주 회의는 화요일 오후 3시로 옮길게요. 자료는 월요일까지 공유 폴더에 올려주세요!",
                            "Let’s move next week’s meeting to Tuesday at 3. Please add your slides to the shared folder by Monday!"), now: ago(1))
        let pinned = try store.addText(L("늘 감사합니다. 확인하고 다시 연락드리겠습니다.", "Thanks so much. I’ll take a look and get back to you."), now: ago(20))
        try store.setPinned(pinned.id, true)

        let pictures: [(String, ItemKind, Double, (CGRect) -> Void)] = [
            ("Screenshot 1.png", .screenshot, 47.3, calendar), ("Screenshot 2.png", .screenshot, 20, receipt),
            ("photo.png", .imageFile, 7, landscape), ("Screenshot 3.png", .screenshot, 4, code),
            ("Screenshot 4.png", .screenshot, 0.5, chart),
        ]
        for (name, kind, hours, draw) in pictures {
            let url = source.appendingPathComponent(name)
            try png(draw).write(to: url)
            try store.addFile(url, kind: kind, from: kind == .screenshot ? .captureFile : .copy, now: ago(hours))
        }
        try store.addImage(png(shapes), ext: "png", source: .copy, now: ago(2))
        let movie = source.appendingPathComponent("Screen Recording 1.mov")
        try writeMovie(png(player), to: movie)
        try store.addFile(movie, kind: .recording, from: .captureFile, now: ago(6))

        for (name, hours) in [(L("소풍 준비물.csv", "Picnic list.csv"), 8.0), (L("발표 초안.txt", "Talk draft.txt"), 2.0)] {
            let url = source.appendingPathComponent(name)
            try Data(String(repeating: "demo,data\n", count: Int(hours) * 90).utf8).write(to: url)
            try store.addFile(url, kind: .file, from: .copy, now: ago(hours))
        }
        return store
    }

    static func sampleImages() -> [Data] { [calendar, receipt, landscape, code, chart, shapes].map(png) }

    // MARK: 가짜 그림

    private static let size = CGSize(width: 960, height: 640)

    private static func png(_ draw: (CGRect) -> Void) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(CGRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    private static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    private static func fill(_ hex: Int, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat = 0) {
        color(hex).setFill()
        NSBezierPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius).fill()
    }

    private static func text(_ string: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ hex: Int, bold: Bool = true) {
        (string as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular), .foregroundColor: color(hex),
        ])
    }

    private static func chart(_ rect: CGRect) {
        fill(0xF7F9FC, 0, 0, 960, 640)
        text(L("이번 주 방문", "Visits this week"), 70, 530, 52, 0x22314A)
        for (index, height) in [150, 220, 180, 300, 260, 390, 340].enumerated() {
            fill(index == 5 ? 0xF2784B : 0x7FA6E8, 80 + CGFloat(index) * 118, 80, 78, CGFloat(height), radius: 10)
        }
    }

    private static func receipt(_ rect: CGRect) {
        fill(0xD9C7E8, 0, 0, 960, 640)
        fill(0xFFFFFF, 270, 0, 420, 600, radius: 12)
        text(L("영수증", "Receipt"), 390, 500, 52, 0x333333)
        for row in 0..<4 {
            fill(0xCCCCCC, 310, 430 - CGFloat(row) * 65, 190, 20, radius: 6)
            fill(0x999999, 570, 430 - CGFloat(row) * 65, 80, 20, radius: 6)
        }
        text(L("합계 12,000원", "Total $12.00"), 315, 110, 46, 0x333333)
    }

    private static func landscape(_ rect: CGRect) {
        NSGradient(starting: color(0xFFD9A0), ending: color(0x6FA8DC))!.draw(in: rect, angle: 90)
        color(0xFFF3C4).setFill()
        NSBezierPath(ovalIn: CGRect(x: 640, y: 360, width: 130, height: 130)).fill()
        for (hex, points) in [(0x5B7FA6, [0, 230, 220, 430, 420, 260, 640, 400, 960, 200]),
                              (0x2F5D50, [0, 130, 300, 260, 560, 150, 780, 250, 960, 120])] {
            let path = NSBezierPath()
            path.move(to: .zero)
            for index in stride(from: 0, to: points.count, by: 2) {
                path.line(to: CGPoint(x: points[index], y: points[index + 1]))
            }
            path.line(to: CGPoint(x: 960, y: 0))
            color(hex).setFill()
            path.fill()
        }
    }

    private static func code(_ rect: CGRect) {
        fill(0x20242F, 0, 0, 960, 640)
        for (index, hex) in [0xFF6159, 0xFFBD2E, 0x29C941].enumerated() { fill(hex, 40 + CGFloat(index) * 44, 575, 26, 26, radius: 13) }
        let rows: [(CGFloat, CGFloat, Int)] = [(0, 380, 0xC792EA), (60, 520, 0x82AAFF), (60, 300, 0xC3E88D), (120, 600, 0xF78C6C),
                                               (120, 420, 0x82AAFF), (60, 180, 0xC3E88D), (0, 90, 0xC792EA)]
        for (index, row) in rows.enumerated() { fill(row.2, 60 + row.0, 480 - CGFloat(index) * 68, row.1, 26, radius: 8) }
    }

    private static func calendar(_ rect: CGRect) {
        fill(0xFFFFFF, 0, 0, 960, 640)
        fill(0xE05A5A, 0, 520, 960, 120)
        text(L("4월", "April"), 60, 545, 60, 0xFFFFFF)
        for row in 0..<4 { for column in 0..<7 {
            fill(row == 1 && column == 3 ? 0xF9C74F : 0xEEF0F3, 50 + CGFloat(column) * 125, 400 - CGFloat(row) * 120, 105, 95, radius: 12)
        } }
    }

    private static func shapes(_ rect: CGRect) {
        fill(0xFDE2E4, 0, 0, 960, 640)
        fill(0x3D5A80, 130, 130, 330, 330, radius: 165)
        fill(0xEE6C4D, 420, 220, 300, 300, radius: 40)
        fill(0x98C1D9, 600, 90, 220, 220, radius: 110)
    }

    private static func player(_ rect: CGRect) {
        fill(0x34495E, 0, 0, 960, 640)
        fill(0xECF0F1, 120, 120, 720, 400, radius: 20)
        fill(0x1ABC9C, 160, 380, 300, 90, radius: 12)
        for row in 0..<3 { fill(0xBDC3C7, 160, 310 - CGFloat(row) * 60, 620 - CGFloat(row) * 120, 28, radius: 8) }
    }

    private static func writeMovie(_ png: Data, to url: URL) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, nil, &buffer)
        if let buffer, let image = NSBitmapImageRep(data: png)?.cgImage {
            CVPixelBufferLockBaseAddress(buffer, [])
            CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?
                .draw(image, in: CGRect(origin: .zero, size: size))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            for second in 0..<2 {
                while !input.isReadyForMoreMediaData { usleep(1000) }
                adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(second), timescale: 1))
            }
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        if let error = writer.error { throw error }
    }
}
