import Foundation

public enum ItemKind: String, Codable, CaseIterable, Sendable {
    case text, link, screenshot, image, imageFile, recording, file

    public var shelf: Shelf {
        switch self {
        case .text: .text
        case .link: .links   // Slack 주소는 Item.shelf에서 나눈다
        case .screenshot, .image, .imageFile, .recording: .images
        case .file: .files
        }
    }

    public var folder: StorageFolder {
        switch shelf {
        case .text, .links, .slack: .text
        case .images: .images
        case .files: .files
        }
    }

    /// 글자 인식을 할 수 있는 정지 이미지
    public var isStillImage: Bool { shelf == .images && self != .recording }
}

/// 화면 탭
public enum Shelf: CaseIterable, Sendable {
    case text, links, slack, images, files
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
    /// 복사한 횟수. 예전 목록에는 없다.
    var copyCount: Int?
    /// 본문 속 주소를 링크로 모았는지. 지운 링크가 다시 생기지 않게 한 번만 모은다.
    var linksCollected: Bool?
    /// 본문은 목록 파일에 넣지 않고 따로 저장한다
    public var text: String?

    enum CodingKeys: String, CodingKey {
        case id, kind, source, createdAt, expiresAt, pinned, name, byteCount, digest
        case pixelWidth, pixelHeight, recognizedText, copyCount, linksCollected
    }

    public var timesCopied: Int { copyCount ?? 1 }

    public var link: LinkInfo? { kind == .link ? text.flatMap(LinkInfo.init) : nil }

    /// 이 항목이 보이는 탭
    public var shelf: Shelf { link?.slack != nil ? .slack : kind.shelf }

    /// 링크 탭 순서: 많이 복사한 것부터, 같으면 최근 것부터
    public static func byCopies(_ a: Item, _ b: Item) -> Bool {
        (a.timesCopied, a.createdAt) > (b.timesCopied, b.createdAt)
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
