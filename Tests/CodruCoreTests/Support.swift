import AppKit
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import CodruCore

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
let hour = Retention.hour

/// 테스트마다 따로 쓰는 임시 폴더. 휴지통도 이 안에 흉내 낸다.
final class Sandbox {
    let base: URL
    var root: URL { base.appendingPathComponent("store") }
    var desktop: URL { base.appendingPathComponent("desktop") }
    var trash: URL { base.appendingPathComponent("trash") }

    init() throws {
        base = FileManager.default.temporaryDirectory.appendingPathComponent("codru-test-\(UUID().uuidString)")
        for folder in [desktop, trash] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
    }

    deinit { try? FileManager.default.removeItem(at: base) }

    func store(retention: Retention = Retention(),
               copyFile: @escaping (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) }
    ) throws -> ItemStore {
        let trash = trash
        return try ItemStore(root: root, retention: retention, trash: {
            try FileManager.default.moveItem(at: $0, to: trash.appendingPathComponent(UUID().uuidString + "-" + $0.lastPathComponent))
        }, copyFile: copyFile)
    }

    var trashed: [String] { (try? FileManager.default.contentsOfDirectory(atPath: trash.path)) ?? [] }

    func write(_ data: Data, _ name: String, capture: Bool = false) throws -> URL {
        let url = desktop.appendingPathComponent(name)
        try data.write(to: url)
        if capture { markCapture(url) }
        return url
    }
}

func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

func markCapture(_ url: URL) {
    let value = try! PropertyListSerialization.data(fromPropertyList: true, format: .binary, options: 0)
    _ = value.withUnsafeBytes { setxattr(url.path, CaptureFiles.metadataKey, $0.baseAddress, value.count, 0, 0) }
}

func image(_ seed: Int = 1, text: String? = nil, width: Int = 240, height: Int = 160) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    if let text {
        let font = CTFontCreateWithName("AppleSDGothicNeo-Bold" as CFString, 44, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: text, attributes: [.font: font, .foregroundColor: NSColor.black]))
        context.textPosition = CGPoint(x: 30, y: height / 2 - 15)
        CTLineDraw(line, context)
    } else {
        context.setFillColor(CGColor(red: 0.1, green: 0.3, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: seed * 17 % 150, y: seed * 29 % 90, width: 70, height: 50))
    }
    return context.makeImage()!
}

func encode(_ image: CGImage, _ type: UTType = .png) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    precondition(CGImageDestinationFinalize(destination))
    return data as Data
}

func png(_ seed: Int = 1) -> Data { encode(image(seed)) }

/// 최소한의 QuickTime 상자 구조
func movie(complete: Bool = true) -> Data {
    func box(_ name: String, _ body: Int) -> Data {
        var size = UInt32(body + 8).bigEndian
        return Data(bytes: &size, count: 4) + Data(name.utf8) + Data(count: body)
    }
    return box("ftyp", 12) + box("mdat", 500) + (complete ? box("moov", 100) : Data())
}
