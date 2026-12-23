import AppKit
import CodruCore

/// 시스템의 스크린샷 저장 위치와 추가한 폴더를 지켜보고 새 캡처를 가져온다.
final class CaptureCoordinator {
    /// 읽지 못하는 폴더와 현재 시스템 저장 위치. 메인 스레드에서 호출된다.
    var onStatus: ((_ systemFolder: URL, _ unreadable: Set<URL>) -> Void)?

    private final class Watcher {
        let scanner: FolderScanner
        let isSystem: Bool
        var source: DispatchSourceFileSystemObject?
        var check: DispatchWorkItem?
        var retries: [URL: Int] = [:]
        init(_ scanner: FolderScanner, isSystem: Bool) {
            self.scanner = scanner
            self.isSystem = isSystem
        }
    }

    private let store: ItemStore
    private let queue: DispatchQueue
    private let notify: (Notice) -> Void
    /// 시스템 스크린샷 저장 위치를 알려준다. 자체 점검에서는 임시 폴더로 바꾼다.
    private let locate: () -> URL
    private var watchers: [URL: Watcher] = [:]
    private var timer: DispatchSourceTimer?
    private var unreadable: Set<URL> = []
    private var systemFolder: URL?
    private var lastRefresh = Date()
    // queue에서만 읽고 쓴다.
    private var movesOriginals = true
    private var extraFolders: [URL] = []

    init(store: ItemStore, queue: DispatchQueue,
         locate: @escaping () -> URL = CaptureCoordinator.currentSystemFolder, notify: @escaping (Notice) -> Void) {
        self.store = store
        self.queue = queue
        self.notify = notify
        self.locate = locate
    }

    func configure(movesOriginals: Bool, extraFolders: [String]) {
        queue.async { [self] in
            self.movesOriginals = movesOriginals
            self.extraFolders = extraFolders.map { URL(fileURLWithPath: $0).standardizedFileURL }
            if timer != nil { refresh() }
        }
    }

    func start() {
        queue.async { [self] in
            guard timer == nil else { return }
            lastRefresh = Date()
            refresh()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + 3, repeating: 3, leeway: .seconds(1))
            timer.setEventHandler { [weak self] in self?.refresh() }
            timer.resume()
            self.timer = timer
        }
    }

    // MARK: 저장 위치

    private static func preference(_ key: String) -> String? {
        CFPreferencesCopyAppValue(key as CFString, "com.apple.screencapture" as CFString) as? String
    }

    static func currentSystemFolder() -> URL {
        CFPreferencesAppSynchronize("com.apple.screencapture" as CFString)
        if let path = preference("location"), !path.isEmpty {
            let expanded = path.hasPrefix("file:") ? URL(string: path)?.path : (path as NSString).expandingTildeInPath
            var isFolder: ObjCBool = false
            if let expanded, FileManager.default.fileExists(atPath: expanded, isDirectory: &isFolder), isFolder.boolValue {
                return URL(fileURLWithPath: expanded).standardizedFileURL
            }
        }
        // 지정한 폴더가 없으면 시스템도 바탕화면에 저장한다.
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0].standardizedFileURL
    }

    private func refresh() {
        let now = Date()
        let system = locate()
        let systemMoved = systemFolder != nil && systemFolder != system
        let wanted = Set([system] + extraFolders)

        for (folder, watcher) in watchers where !wanted.contains(folder) || watcher.isSystem != (folder == system) {
            watcher.source?.cancel()
            watcher.check?.cancel()
            watchers[folder] = nil
            unreadable.remove(folder)
        }
        for folder in wanted where watchers[folder] == nil {
            let isSystem = folder == system
            let moved = isSystem && systemMoved
            let scanner = FolderScanner(folder: folder, acceptsAll: !isSystem, since: moved ? lastRefresh : now)
            if moved { scanner.startWithoutBaseline() }
            watchers[folder] = Watcher(scanner, isSystem: isSystem)
        }
        systemFolder = system
        lastRefresh = now

        for watcher in watchers.values {
            if watcher.isSystem { watcher.scanner.customPrefix = Self.preference("name") }
            // 폴더 알림이 오지 않는 디스크도 있어 주기적으로도 확인한다.
            scan(watcher)
        }
        let status = unreadable
        DispatchQueue.main.async { [weak self] in self?.onStatus?(system, status) }
    }

    // MARK: 감시

    private func observe(_ watcher: Watcher) {
        guard watcher.source == nil else { return }
        let descriptor = open(watcher.scanner.folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: queue)
        source.setEventHandler { [weak self, weak watcher, weak source] in
            guard let self, let watcher else { return }
            if source?.data.isDisjoint(with: [.delete, .rename]) == false {
                source?.cancel()
                watcher.source = nil
            }
            scan(watcher)
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        watcher.source = source
    }

    private func scan(_ watcher: Watcher) {
        let folder = watcher.scanner.folder
        guard watchers[folder] === watcher else { return }
        do {
            let ready = try watcher.scanner.scan(now: Date())
            unreadable.remove(folder)
            observe(watcher)
            ready.forEach { take($0, watcher) }
        } catch {
            unreadable.insert(folder)
        }
        watcher.check?.cancel()
        guard let delay = watcher.scanner.nextCheck(at: Date()) else { return }
        let check = DispatchWorkItem { [weak self, weak watcher] in
            if let self, let watcher { scan(watcher) }
        }
        watcher.check = check
        queue.asyncAfter(deadline: .now() + delay, execute: check)
    }

    private func take(_ url: URL, _ watcher: Watcher) {
        guard let kind = CaptureFiles.kind(of: url) else { return }
        var notice = Notice.saved
        do {
            try store.importCapture(url, kind: kind, removeOriginal: movesOriginals) { notice = .originalKept }
            watcher.retries[url] = nil
        } catch StoreError.sourceChanged where watcher.retries[url, default: 0] < 3 {
            watcher.retries[url, default: 0] += 1
            watcher.scanner.retry(url)
            return
        } catch {
            notice = .failed
        }
        notify(notice)
    }
}
