import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageTools {
    public static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap(pixelSize)
    }

    public static func pixelSize(of url: URL) -> (width: Int, height: Int)? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap(pixelSize)
    }

    private static func pixelSize(_ source: CGImageSource) -> (width: Int, height: Int)? {
        guard let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (width, height)
    }

    public static func pngData(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return encodePNG(source)
    }

    public static func pngData(from url: URL) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return encodePNG(source)
    }

    private static func encodePNG(_ source: CGImageSource) -> Data? {
        let output = NSMutableData()
        guard CGImageSourceGetCount(source) > 0,
              let destination = CGImageDestinationCreateWithData(
                output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImageFromSource(destination, source, 0, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    public static func thumbnail(of url: URL, maxPixels: Int) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { thumbnail($0, maxPixels) }
    }

    fileprivate static func thumbnail(_ source: CGImageSource, _ maxPixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary)
    }
}

/// 파일과 클립보드로 함께 들어온 같은 캡처를 알아보기 위한 축소 지문.
/// 형식이 달라 바이트는 다르므로 크기와 32×32 흑백 화소를 비교한다.
public struct CaptureFingerprint: Equatable, Sendable {
    let width: Int
    let height: Int
    let pixels: [UInt8]

    public init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        self.init(source)
    }

    public init?(url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        self.init(source)
    }

    private init?(_ source: CGImageSource) {
        let side = 32
        guard let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              let image = ImageTools.thumbnail(source, 256),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let bytes = context.data else { return nil }
        self.width = width
        self.height = height
        pixels = [UInt8](UnsafeRawBufferPointer(start: bytes, count: side * side))
    }

    public func isSameCapture(as other: CaptureFingerprint) -> Bool {
        guard width == other.width, height == other.height else { return false }
        return zip(pixels, other.pixels).allSatisfy { abs(Int($0) - Int($1)) <= 4 }
    }
}
