import CryptoKit
import Foundation

public enum StoreError: Error, Equatable {
    case tooLarge, notRegularFile, copyMismatch, sourceChanged
}

/// 보관함. 목록과 파일을 함께 관리한다.
public final class ItemStore: @unchecked Sendable {
    /// ⌘C+C로 복사한 파일의 상한. 캡처에는 적용하지 않는다.
    public static let maxCopiedFileSize: Int64 = 1 << 30
    static let twinWindow: TimeInterval = 15

    public let root: URL
    public var onChange: (@Sendable () -> Void)?
    public var retention: Retention {
        get { lock.withLock { _retention } }
        set { lock.withLock { _retention = newValue } }
    }

    private let lock = NSRecursiveLock()
    private var _items: [Item] = []
    private var _retention: Retention
    private var fingerprints: [UUID: CaptureFingerprint] = [:]
    private let trash: (URL) throws -> Void
    private let copyFile: (URL, URL) throws -> Void
    private let fm = FileManager.default

    private var indexURL: URL { root.appendingPathComponent("index.json") }
    private var incoming: URL { root.appendingPathComponent(".incoming") }

    public init(root: URL, retention: Retention = Retention(),
                trash: @escaping (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) },
                copyFile: @escaping (URL, URL) throws -> Void = { try FileManager.default.copyItem(at: $0, to: $1) }) throws {
        self.root = root
        self._retention = retention
        self.trash = trash
        self.copyFile = copyFile
        let ownerOnly: [FileAttributeKey: Any] = [.posixPermissions: 0o700]
        try fm.createDirectory(at: root, withIntermediateDirectories: true, attributes: ownerOnly)
        try fm.setAttributes(ownerOnly, ofItemAtPath: root.path)
        // 복사하다 멈춘 앱 사본. 이 단계에서는 원본이 그대로 남아 있다.
        try? fm.removeItem(at: incoming)
        for folder in [incoming] + StorageFolder.allCases.map({ root.appendingPathComponent($0.rawValue) }) {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: ownerOnly)
        }
        load()
    }

    // MARK: 조회

    /// 최근 것부터
    public var items: [Item] { lock.withLock { _items } }

    public func url(for item: Item) -> URL { folder(for: item).appendingPathComponent(item.name) }

    private func folder(for item: Item) -> URL { folder(item.id, item.kind.folder) }

    private func folder(_ id: UUID, _ shelf: StorageFolder) -> URL {
        root.appendingPathComponent(shelf.rawValue).appendingPathComponent(id.uuidString)
    }

    // MARK: 추가

    @discardableResult
    public func addText(_ text: String, kind: ItemKind = .text, now: Date = Date()) throws -> Item {
        try addData(Data(text.utf8), name: "text.txt", kind: kind, source: .copy, now: now)
    }

    /// 복사한 글을 챙긴다. 주소 하나면 링크로, 문장이면 텍스트로 두고 그 속의 주소도 링크로 모은다.
    public func addCopied(_ text: String, now: Date = Date()) throws {
        if case .link(let link) = PasteboardReader.classify(text) {
            try addText(link, kind: .link, now: now)
            return
        }
        let item = try addText(text, now: now)
        for link in LinkFinder.links(in: text) { try addText(link, kind: .link, now: now) }
        try change(item.id) { $0.linksCollected = true }
    }

    /// 이 기능이 생기기 전에 챙긴 글에서 주소를 모은다. 남은 기간은 원래 글을 따른다.
    public func collectLinksFromOlderTexts() throws {
        try lock.withLock {
            for item in _items where item.kind == .text && item.linksCollected != true {
                for link in LinkFinder.links(in: item.text ?? "")
                where !_items.contains(where: { $0.kind == .link && $0.text == link }) {
                    let added = try addText(link, kind: .link, now: item.createdAt)
                    try update(added.id) { $0.expiresAt = item.expiresAt }
                }
                try update(item.id) { $0.linksCollected = true }
            }
            _items.sort { $0.createdAt > $1.createdAt }
            try save()
        }
    }

    /// 보관함에서 다시 복사한 것도 복사한 횟수에 넣는다.
    public func recordCopy(_ id: UUID) throws { try change(id) { $0.copyCount = $0.timesCopied + 1 } }

    /// 같은 내용을 다시 복사하면 새로 만들지 않고 맨 위로 올린다.
    /// 이미 파일로 들어온 캡처가 클립보드로 또 오면 nil을 돌려준다.
    @discardableResult
    public func addImage(_ data: Data, ext: String, source: ItemSource, now: Date = Date()) throws -> Item? {
        let isCapture = source == .captureClipboard
        let print = CaptureFingerprint(data: data)
        return try lock.withLock {
            if let print, twin(of: print, from: [.captureFile], now: now) != nil { return nil }
            let name = Self.stampedName(isCapture ? "Screenshot" : "Image", ext: ext, now: now)
            let item = try addData(data, name: name, kind: isCapture ? .screenshot : .image, source: source, now: now)
            if let print { fingerprints[item.id] = print }
            return item
        }
    }

    private func addData(_ data: Data, name: String, kind: ItemKind, source: ItemSource, now: Date) throws -> Item {
        let digest = Self.hex(SHA256.hash(data: data))
        return try lock.withLock {
            if source == .copy, let refreshed = try refresh(digest: digest, kind: kind, now: now) { return refreshed }
            let id = UUID()
            let staging = incoming.appendingPathComponent(id.uuidString)
            defer { try? fm.removeItem(at: staging) }
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            let file = staging.appendingPathComponent(name)
            try data.write(to: file)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            if kind.folder != .text { CaptureFiles.markOwnCopy(file) }
            var item = makeItem(id: id, kind: kind, source: source, name: name, size: Int64(data.count),
                                digest: digest, now: now)
            if kind.folder == .text { item.text = String(decoding: data, as: UTF8.self) }
            if kind.isStillImage, let size = ImageTools.pixelSize(of: data) {
                (item.pixelWidth, item.pixelHeight) = (size.width, size.height)
            }
            return try commit(item, staging: staging)
        }
    }

    /// 파일을 복사하고 내용이 같은지 확인한 뒤 등록한다. 원본은 건드리지 않는다.
    @discardableResult
    public func addFile(_ source: URL, kind: ItemKind, from origin: ItemSource, now: Date = Date()) throws -> Item {
        guard let before = FileState(source) else { throw StoreError.notRegularFile }
        if origin == .copy, before.size > Self.maxCopiedFileSize { throw StoreError.tooLarge }

        let id = UUID()
        let staging = incoming.appendingPathComponent(id.uuidString)
        defer { try? fm.removeItem(at: staging) }
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        let copy = staging.appendingPathComponent(source.lastPathComponent)
        try copyFile(source, copy)
        // 잠긴 파일을 복사해도 나중에 비울 수 있게 한다.
        _ = chflags(copy.path, 0)
        _ = chmod(copy.path, 0o600)

        let digest = try Self.digest(of: source)
        guard try Self.digest(of: copy) == digest else { throw StoreError.copyMismatch }
        guard FileState(source) == before else { throw StoreError.sourceChanged }
        CaptureFiles.markOwnCopy(copy)
        if let handle = try? FileHandle(forWritingTo: copy) {
            try? handle.synchronize()
            try? handle.close()
        }

        var item = makeItem(id: id, kind: kind, source: origin, name: source.lastPathComponent,
                            size: before.size, digest: digest, now: now)
        if kind.isStillImage, let size = ImageTools.pixelSize(of: copy) {
            (item.pixelWidth, item.pixelHeight) = (size.width, size.height)
        }
        let print = origin == .captureFile && kind == .screenshot ? CaptureFingerprint(url: copy) : nil

        return try lock.withLock {
            if origin == .copy, let refreshed = try refresh(digest: digest, kind: kind, now: now) { return refreshed }
            let duplicate = print.flatMap { twin(of: $0, from: [.captureClipboard, .copy], now: now) }
            let saved = try commit(item, staging: staging)
            if let print { fingerprints[saved.id] = print }
            // 클립보드로 먼저 온 같은 캡처는 파일 쪽으로 합친다. 고정이나 연장은 이어받는다.
            if let duplicate {
                try update(saved.id) {
                    $0.pinned = duplicate.pinned
                    $0.expiresAt = max($0.expiresAt, duplicate.expiresAt)
                }
                try discard(duplicate)
                try save()
                onChange?()
            }
            return saved
        }
    }

    /// 새 캡처 파일을 가져온다. 옮기기라면 사본 등록이 끝나고 원본이 그대로일 때만 원본을 지운다.
    @discardableResult
    public func importCapture(_ source: URL, kind: ItemKind, removeOriginal: Bool, now: Date = Date(),
                              onOriginalKept: () -> Void = {}) throws -> Item {
        let before = FileState(source)
        let item = try addFile(source, kind: kind, from: .captureFile, now: now)
        if removeOriginal {
            if let before, FileState(source) == before, FileState(url(for: item))?.size == before.size,
               (try? fm.removeItem(at: source)) != nil { return item }
            // 이미 챙겼으니 실패는 아니다. 원본이 남았다는 것만 알린다.
            onOriginalKept()
        }
        return item
    }

    private func makeItem(id: UUID, kind: ItemKind, source: ItemSource, name: String, size: Int64,
                          digest: String, now: Date) -> Item {
        Item(id: id, kind: kind, source: source, createdAt: now,
             expiresAt: now.addingTimeInterval(retention.lifetime(for: kind)),
             name: name, byteCount: size, digest: digest)
    }

    private func commit(_ item: Item, staging: URL) throws -> Item {
        let destination = folder(for: item)
        try fm.moveItem(at: staging, to: destination)
        _items.insert(item, at: 0)
        do {
            try save()
        } catch {
            _items.removeAll { $0.id == item.id }
            try? fm.removeItem(at: destination)
            throw error
        }
        onChange?()
        return item
    }

    private func refresh(digest: String, kind: ItemKind, now: Date) throws -> Item? {
        guard let index = _items.firstIndex(where: { $0.digest == digest && $0.kind == kind && $0.source == .copy })
        else { return nil }
        var item = _items.remove(at: index)
        item.createdAt = now
        item.copyCount = item.timesCopied + 1
        item.expiresAt = max(item.expiresAt, now.addingTimeInterval(_retention.lifetime(for: kind)))
        _items.insert(item, at: 0)
        try save()
        onChange?()
        return item
    }

    private func twin(of print: CaptureFingerprint, from sources: Set<ItemSource>, now: Date) -> Item? {
        _items.first {
            sources.contains($0.source) && abs(now.timeIntervalSince($0.createdAt)) <= Self.twinWindow
                && fingerprints[$0.id]?.isSameCapture(as: print) == true
        }
    }

    // MARK: 변경

    public func setPinned(_ id: UUID, _ pinned: Bool, now: Date = Date()) throws {
        try change(id) {
            $0.pinned = pinned
            // 오래 고정했던 항목이 고정을 풀자마자 사라지지 않게 기간을 새로 준다.
            if !pinned { $0.expiresAt = max($0.expiresAt, now.addingTimeInterval(retention.lifetime(for: $0.kind))) }
        }
    }

    public func extend(_ id: UUID, by interval: TimeInterval = 24 * Retention.hour, now: Date = Date()) throws {
        try change(id) { $0.expiresAt = max($0.expiresAt, now).addingTimeInterval(interval) }
    }

    public func setRecognizedText(_ id: UUID, _ text: String) throws {
        try change(id) { $0.recognizedText = text }
    }

    private func change(_ id: UUID, _ body: (inout Item) -> Void) throws {
        try lock.withLock {
            guard try update(id, body) else { return }
            try save()
            onChange?()
        }
    }

    @discardableResult
    private func update(_ id: UUID, _ body: (inout Item) -> Void) throws -> Bool {
        guard let index = _items.firstIndex(where: { $0.id == id }) else { return false }
        body(&_items[index])
        return true
    }

    // MARK: 비우기

    /// 만료된 항목을 비운다. 실패한 항목은 남겨두고 다음에 다시 시도한다.
    @discardableResult
    public func sweep(now: Date = Date()) -> [Item] { remove { $0.isExpired(at: now) } }

    @discardableResult
    public func remove(_ id: UUID) -> Bool { !remove { $0.id == id }.isEmpty }

    @discardableResult
    public func removeAll() -> [Item] { remove { _ in true } }

    private func remove(where condition: (Item) -> Bool) -> [Item] {
        lock.withLock {
            let removed = _items.filter(condition).filter { (try? discard($0)) != nil }
            guard !removed.isEmpty else { return [] }
            try? save()
            onChange?()
            return removed
        }
    }

    /// 텍스트는 바로 지우고, 이미지·영상·파일은 휴지통으로 보낸다.
    private func discard(_ item: Item) throws {
        let folder = folder(for: item)
        if item.kind.folder != .text, fm.fileExists(atPath: url(for: item).path) { try trash(url(for: item)) }
        if fm.fileExists(atPath: folder.path) { try fm.removeItem(at: folder) }
        _items.removeAll { $0.id == item.id }
        fingerprints[item.id] = nil
    }

    // MARK: 목록 파일

    private func save() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        try encoder.encode(_items).write(to: indexURL, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: indexURL.path)
    }

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = (try? Data(contentsOf: indexURL)).flatMap { try? decoder.decode([Item].self, from: $0) }
        _items = (decoded ?? []).compactMap { item in
            guard fm.fileExists(atPath: url(for: item).path) else { return nil }
            var item = item
            if item.kind.folder == .text {
                guard let data = try? Data(contentsOf: url(for: item)) else { return nil }
                item.text = String(decoding: data, as: UTF8.self)
            }
            return item
        }
        recoverUnlisted()
        _items.sort { $0.createdAt > $1.createdAt }
        try? save()
    }

    /// 목록이 깨졌거나 저장 직전에 꺼졌을 때, 폴더에 남은 항목을 다시 등록한다.
    private func recoverUnlisted() {
        let listed = Set(_items.map(\.id))
        for shelf in StorageFolder.allCases {
            let names = (try? fm.contentsOfDirectory(atPath: root.appendingPathComponent(shelf.rawValue).path)) ?? []
            for id in names.compactMap(UUID.init(uuidString:)) where !listed.contains(id) {
                guard let name = try? fm.contentsOfDirectory(atPath: folder(id, shelf).path)
                    .first(where: { !$0.hasPrefix(".") }) else { continue }
                let file = folder(id, shelf).appendingPathComponent(name)
                guard let state = FileState(file), let digest = try? Self.digest(of: file) else { continue }
                var text: String?
                let kind: ItemKind
                switch shelf {
                case .text:
                    text = (try? Data(contentsOf: file)).map { String(decoding: $0, as: UTF8.self) }
                    if case .link = PasteboardReader.classify(text ?? "") { kind = .link } else { kind = .text }
                case .images:
                    kind = CaptureFiles.kind(of: file) == .recording ? .recording
                        : CaptureFiles.isSystemCapture(file) ? .screenshot : .image
                case .files: kind = .file
                }
                // 파일 자체의 생성일은 원본 것이므로 앱 폴더가 만들어진 때를 저장 시각으로 본다.
                let created = (try? fm.attributesOfItem(atPath: folder(id, shelf).path)[.creationDate] as? Date)
                var item = makeItem(id: id, kind: kind, source: .recovered, name: name, size: state.size,
                                    digest: digest, now: created ?? state.created)
                item.text = text
                _items.append(item)
            }
        }
    }

    // MARK: 도구

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    static func digest(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while try autoreleasepool(invoking: {
            guard let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty else { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hex(hasher.finalize())
    }

    private static func stampedName(_ prefix: String, ext: String, now: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return "\(prefix) \(formatter.string(from: now)).\(ext)"
    }
}
