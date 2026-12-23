import Foundation

/// 폴더 하나에서 "실행 뒤 새로 생겼고, 캡처이며, 쓰기가 끝난" 파일만 골라낸다.
/// 처음 읽을 때 있던 파일은 기준선으로 기억해 다시는 후보로 올리지 않는다.
public final class FolderScanner {
    public let folder: URL
    /// 다른 캡처 앱 폴더. 이름이나 메타데이터를 따지지 않고 새 이미지·영상을 모두 캡처로 본다.
    public let acceptsAll: Bool
    public var customPrefix: String?

    private struct Pending {
        var state: FileState
        var stableSince: Date
        let firstSeen: Date
    }

    private let settle: TimeInterval
    private let since: Date
    private var known: Set<UInt64>?
    /// 파일 이름 → 생성일
    private var handled: [String: Date] = [:]
    private var pending: [UInt64: Pending] = [:]

    public init(folder: URL, acceptsAll: Bool = false, since: Date, settle: TimeInterval = 0.6) {
        self.folder = folder
        self.acceptsAll = acceptsAll
        self.since = since
        self.settle = settle
    }

    public var hasPending: Bool { !pending.isEmpty }

    /// 방금 생긴 후보가 있으면 자주, 오래 쓰는 중이면 드물게 다시 본다.
    public func nextCheck(at now: Date) -> TimeInterval? {
        guard let newest = pending.values.map(\.firstSeen).max() else { return nil }
        return now.timeIntervalSince(newest) < 60 ? 0.4 : 5
    }

    private func list() throws -> [(URL, FileState)] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                    options: [.skipsHiddenFiles])
            .compactMap { url in FileState(url).map { (url, $0) } }
    }

    /// 기준선을 만든다. 권한이 늦게 켜져도 그 순간까지 있던 파일은 기존 파일로 본다.
    public func takeBaseline() throws {
        guard known == nil else { return }
        known = Set(try list().map(\.1.inode))
    }

    /// 앱이 켜진 채 저장 위치가 바뀐 경우. 생성일이 `since` 뒤인 파일은 이미 있어도 새 캡처로 본다.
    public func startWithoutBaseline() { known = known ?? [] }

    /// 가져오는 사이 원본이 바뀌었을 때 다시 후보로 올린다.
    public func retry(_ url: URL) {
        handled[url.lastPathComponent] = nil
        if let state = FileState(url) { known?.remove(state.inode) }
    }

    public func scan(now: Date) throws -> [URL] {
        guard var known else {
            try takeBaseline()
            return []
        }
        let entries = try list()
        let present = Set(entries.map(\.1.inode))
        known.formIntersection(present)
        pending = pending.filter { present.contains($0.key) }

        var ready: [(URL, Date)] = []
        for (url, state) in entries where !known.contains(state.inode) {
            guard isCandidate(url, state) else {
                // 이름이나 메타데이터가 늦게 붙을 수 있어 잠시 뒤에 다시 볼 여지를 둔다.
                if state.created < since || now.timeIntervalSince(state.created) > 60 { known.insert(state.inode) }
                continue
            }
            var entry = pending[state.inode] ?? Pending(state: state, stableSince: now, firstSeen: now)
            if entry.state != state {
                entry.state = state
                entry.stableSince = now
            }
            pending[state.inode] = entry
            if now.timeIntervalSince(entry.stableSince) >= settle, CaptureFiles.isComplete(url) {
                pending[state.inode] = nil
                known.insert(state.inode)
                handled[url.lastPathComponent] = state.created
                ready.append((url, state.created))
            }
        }
        self.known = known
        return ready.sorted { $0.1 < $1.1 }.map(\.0)
    }

    private func isCandidate(_ url: URL, _ state: FileState) -> Bool {
        guard state.created >= since, CaptureFiles.kind(of: url) != nil,
              handled[url.lastPathComponent] != state.created, !CaptureFiles.isOwnCopy(url) else { return false }
        return acceptsAll || CaptureFiles.isSystemCapture(url, customPrefix: customPrefix)
    }
}
