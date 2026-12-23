import Foundation

public enum CaptureFiles {
    static let metadataKey = "com.apple.metadata:kMDItemIsScreenCapture"
    /// 앱 사본 표시. 보관함에서 꺼낸 파일을 다시 가져가지 않게 한다.
    static let ownCopyKey = "com.miking38.codru.copy"

    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "gif"]
    static let movieExtensions: Set<String> = ["mov", "mp4"]

    static let namePrefixes = [
        "Screenshot", "Screen Shot", "Screen Recording", "Simulator Screenshot",
        "스크린샷", "화면 기록", "화면 녹화",
        "スクリーンショット", "画面収録", "截屏", "截圖", "屏幕快照", "螢幕截圖", "屏幕录制", "录屏", "螢幕錄製",
        "Bildschirmfoto", "Bildschirmaufnahme", "Capture d", "Enregistrement de l",
        "Captura de pantalla", "Grabación de pantalla", "Captura de Tela", "Schermafbeelding", "Istantanea",
    ].map(\.precomposedStringWithCanonicalMapping)

    public static func kind(of url: URL) -> ItemKind? {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) { return .screenshot }
        if movieExtensions.contains(ext) { return .recording }
        return nil
    }

    /// 메타데이터를 먼저 보고, 없으면 파일 이름으로 판단한다.
    public static func isSystemCapture(_ url: URL, customPrefix: String? = nil) -> Bool {
        if let data = extendedAttribute(metadataKey, of: url),
           let value = try? PropertyListSerialization.propertyList(from: data, format: nil) as? Bool {
            return value
        }
        let name = url.lastPathComponent.precomposedStringWithCanonicalMapping
        var prefixes = namePrefixes
        if let customPrefix, !customPrefix.isEmpty {
            prefixes.append(customPrefix.precomposedStringWithCanonicalMapping)
        }
        // "Screenshots of cats.png" 같은 일반 이름을 피하려고 뒤에 날짜 숫자가 있는지도 본다.
        return prefixes.contains { name.hasPrefix($0) } && name.contains { $0.isNumber }
    }

    public static func isOwnCopy(_ url: URL) -> Bool { extendedAttribute(ownCopyKey, of: url) != nil }

    static func markOwnCopy(_ url: URL) {
        _ = setxattr(url.path, ownCopyKey, "1", 1, 0, 0)
    }

    static func extendedAttribute(_ name: String, of url: URL) -> Data? {
        let size = getxattr(url.path, name, nil, 0, 0, 0)
        guard size >= 0 else { return nil }
        guard size > 0 else { return Data() }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { getxattr(url.path, name, $0.baseAddress, size, 0, 0) }
        return read == size ? data : nil
    }

    // MARK: 쓰기 완료 확인

    /// 형식의 끝까지 기록됐는지 본다. 모르는 형식은 이미지로 열리는지만 확인한다.
    public static func isComplete(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd(), size > 0 else { return false }
        switch url.pathExtension.lowercased() {
        case "png":
            return tail(handle, size).range(of: Data("IEND".utf8)) != nil && ImageTools.pixelSize(of: url) != nil
        case "jpg", "jpeg":
            return tail(handle, size).range(of: Data([0xFF, 0xD9])) != nil && ImageTools.pixelSize(of: url) != nil
        case "heic":
            return boxes(handle, size)?.contains("meta") == true && ImageTools.pixelSize(of: url) != nil
        case "mov", "mp4":
            return boxes(handle, size)?.contains("moov") == true
        default:
            return ImageTools.pixelSize(of: url) != nil
        }
    }

    private static func tail(_ handle: FileHandle, _ size: UInt64) -> Data {
        try? handle.seek(toOffset: size > 4096 ? size - 4096 : 0)
        return (try? handle.readToEnd()) ?? Data()
    }

    /// QuickTime/ISO 최상위 상자 이름. 파일 끝과 정확히 맞지 않으면 아직 쓰는 중으로 본다.
    private static func boxes(_ handle: FileHandle, _ size: UInt64) -> Set<String>? {
        var names = Set<String>()
        var offset: UInt64 = 0
        while offset < size {
            try? handle.seek(toOffset: offset)
            guard let header = try? handle.read(upToCount: 16), header.count >= 8 else { return nil }
            var length = header.prefix(4).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            names.insert(String(decoding: header.dropFirst(4).prefix(4), as: UTF8.self))
            if length == 0 { return names }
            if length == 1 {
                guard header.count == 16 else { return nil }
                length = header.suffix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            }
            guard length >= 8, length <= size - offset else { return nil }
            offset += length
        }
        return names
    }
}

/// 한 시점의 파일 상태
struct FileState: Equatable {
    let inode: UInt64
    let device: Int32
    let size: Int64
    let modified: timespec
    let created: Date

    init?(_ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        inode = info.st_ino
        device = info.st_dev
        size = info.st_size
        modified = info.st_mtimespec
        created = Date(timeIntervalSince1970: TimeInterval(info.st_birthtimespec.tv_sec)
                       + TimeInterval(info.st_birthtimespec.tv_nsec) / 1e9)
    }

    static func == (a: FileState, b: FileState) -> Bool {
        a.inode == b.inode && a.device == b.device && a.size == b.size
            && a.modified.tv_sec == b.modified.tv_sec && a.modified.tv_nsec == b.modified.tv_nsec
    }
}
