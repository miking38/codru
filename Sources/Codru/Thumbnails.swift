import AVFoundation
import AppKit
import CodruCore

final class Thumbnails: @unchecked Sendable {   // NSCache는 스레드에 안전하다
    static let shared = Thumbnails()
    private let cache = NSCache<NSUUID, NSImage>()
    private let queue = DispatchQueue(label: "codru.thumbnails", qos: .userInitiated, attributes: .concurrent)

    init() { cache.countLimit = 300 }

    func cached(_ item: Item) -> NSImage? { cache.object(forKey: item.id as NSUUID) }

    func load(_ item: Item, _ url: URL) async -> NSImage? {
        if let image = cached(item) { return image }
        return await withCheckedContinuation { done in
            queue.async { done.resume(returning: self.make(item, url)) }
        }
    }

    @discardableResult
    func make(_ item: Item, _ url: URL) -> NSImage? {
        let image: NSImage?
        switch item.kind {
        case .recording:
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 480, height: 480)
            image = (try? generator.copyCGImage(at: .zero, actualTime: nil)).map { NSImage(cgImage: $0, size: .zero) }
        case .file: image = NSWorkspace.shared.icon(forFile: url.path)
        case .text, .link: image = nil
        default: image = ImageTools.thumbnail(of: url, maxPixels: 480).map { NSImage(cgImage: $0, size: .zero) }
        }
        if let image { cache.setObject(image, forKey: item.id as NSUUID) }
        return image
    }
}
