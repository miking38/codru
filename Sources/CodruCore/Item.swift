import Foundation

public enum ItemKind: String, Codable, CaseIterable, Sendable {
    case text, link, screenshot, image, imageFile, recording, file

    public var shelf: Shelf {
        switch self {
        case .text: .text
        case .link: .links
        case .screenshot, .image, .imageFile, .recording: .images
        case .file: .files
        }
    }

    public var folder: StorageFolder {
        switch shelf {
        case .text, .links: .text
        case .images: .images
        case .files: .files
        }
    }

    /// 글자 인식을 할 수 있는 정지 이미지
    public var isStillImage: Bool { shelf == .images && self != .recording }
}

/// 화면 탭
public enum Shelf: CaseIterable, Sendable {
    case text, links, images, files
}

/// 저장 폴더 이름. 링크도 글자이므로 텍스트 폴더에 둔다.
public enum StorageFolder: String, CaseIterable, Sendable {
    case text = "Text", images = "Images", files = "Files"
}

public enum ItemSource: String, Codable, Sendable {
    case copy, captureFile, captureClipboard, recovered
}

public struct Item: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let kind: ItemKind
    public let source: ItemSource
    public var createdAt: Date
    public var expiresAt: Date
    public var pinned = false
    /// 저장 폴더 안의 파일 이름
    public let name: String
    public let byteCount: Int64
    public let digest: String
    public var pixelWidth: Int?
    public var pixelHeight: Int?
    public var recognizedText: String?
    /// 본문은 목록 파일에 넣지 않고 따로 저장한다
    public var text: String?

    enum CodingKeys: String, CodingKey {
        case id, kind, source, createdAt, expiresAt, pinned, name, byteCount, digest
        case pixelWidth, pixelHeight, recognizedText
    }

    public func remaining(at now: Date) -> TimeInterval { expiresAt.timeIntervalSince(now) }

    public func isExpired(at now: Date) -> Bool { !pinned && remaining(at: now) <= 0 }

    public func isExpiringSoon(at now: Date) -> Bool {
        !pinned && remaining(at: now) <= Retention.soonThreshold
    }

    public func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = [text, recognizedText, kind.folder == .text ? nil : name]
            .compactMap { $0?.precomposedStringWithCanonicalMapping }
            .joined(separator: "\n")
        return words.allSatisfy {
            haystack.range(of: String($0).precomposedStringWithCanonicalMapping,
                           options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

public struct Retention: Equatable, Sendable {
    public static let hour: TimeInterval = 3600
    public static let soonThreshold: TimeInterval = hour

    public var copy: TimeInterval
    public var screenshot: TimeInterval
    public var recording: TimeInterval

    public init(copy: TimeInterval = 24 * hour, screenshot: TimeInterval = 48 * hour,
                recording: TimeInterval = 24 * hour) {
        self.copy = copy
        self.screenshot = screenshot
        self.recording = recording
    }

    public func lifetime(for kind: ItemKind) -> TimeInterval {
        switch kind {
        case .screenshot: screenshot
        case .recording: recording
        default: copy
        }
    }
}
