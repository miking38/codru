import AppKit
import CodruCore
import UniformTypeIdentifiers

/// 복사한 내용과 클립보드로 들어온 캡처를 보관함에 넣는다.
final class CopyCoordinator {
    private let store: ItemStore
    private let settings: AppSettings
    private let queue: DispatchQueue
    private let notify: (Notice) -> Void
    private let pasteboard: NSPasteboard

    private var detector = DoubleTapDetector()
    private var watch = CaptureClipboardWatch()
    private var firstCount = 0
    private var settleTimer: Timer?
    private var watchTimer: Timer?
    private var follower: ClipboardFollower?
    private var followTimer: Timer?
    private var isStarted = false

    init(store: ItemStore, settings: AppSettings, queue: DispatchQueue,
         pasteboard: NSPasteboard = .general, notify: @escaping (Notice) -> Void) {
        self.store = store
        self.settings = settings
        self.queue = queue
        self.notify = notify
        self.pasteboard = pasteboard
    }

    func handle(_ action: KeyClassifier.Action, at time: TimeInterval, count: Int) {
        switch action {
        case .copy:
            watch.disarm()
            guard isStarted, !settings.savesEveryCopy else { return }
            detector.interval = settings.doubleTapInterval
            if detector.press(at: time) {
                settle(ClipboardSettler(firstCount: firstCount, secondCount: count, start: time))
            } else {
                firstCount = count
            }
        case .capture:
            guard isStarted else { return }
            watch.arm(count: count, at: time)
            if follower == nil { startWatching() }
        }
    }

    func start() {
        isStarted = true
        applySettings()
    }

    /// 챙기는 방식이 바뀌면 감지 방법도 바꾼다.
    func applySettings() {
        guard isStarted, settings.savesEveryCopy != (follower != nil) else { return }
        watch.disarm()
        followTimer?.invalidate()
        followTimer = nil
        follower = nil
        guard settings.savesEveryCopy else { return }
        follower = ClipboardFollower(count: pasteboard.changeCount)
        followTimer = Self.timer(0.2) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            follow()
        }
        followTimer?.tolerance = 0.05
    }

    // MARK: 복사할 때마다

    private func follow() {
        guard follower?.sample(count: pasteboard.changeCount) == true else { return }
        if (pasteboard.types ?? []).isEmpty { follower?.recheck(); return }
        let afterCapture = watch.sample(count: pasteboard.changeCount, at: ProcessInfo.processInfo.systemUptime) == .inspect
        if afterCapture, case .image(let data, let ext)? = PasteboardReader.readCapture(pasteboard) {
            watch.disarm()
            return saveCapture(data, ext)
        }
        guard !PasteboardReader.isOwn(pasteboard) else { return }
        saveClipboard()
    }

    private static func timer(_ interval: TimeInterval, _ body: @escaping (Timer) -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true, block: body)
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    // MARK: ⌘C+C

    private func settle(_ settler: ClipboardSettler) {
        settleTimer?.invalidate()
        var settler = settler
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        settleTimer = Self.timer(0.03) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            switch settler.sample(count: pasteboard.changeCount, at: ProcessInfo.processInfo.systemUptime) {
            case .wait: return
            case .giveUp: timer.invalidate()
            case .read:
                // 앱이 클립보드를 비운 뒤 내용을 늦게 넣기도 한다.
                if (pasteboard.types ?? []).isEmpty, ProcessInfo.processInfo.systemUptime < deadline { return }
                timer.invalidate()
                saveClipboard()
            }
        }
    }

    private func saveClipboard() {
        guard let content = PasteboardReader.read(pasteboard) else {
            if !settings.savesEveryCopy, PasteboardReader.isPrivate(pasteboard) { notify(.skippedPrivate) }
            return
        }
        // 평소 복사까지 챙길 때는 못 챙기는 폴더나 큰 파일을 매번 알리지 않는다.
        let quiet = settings.savesEveryCopy
        queue.async { [store, notify] in
            do {
                switch content {
                case .text(let text): try store.addText(text)
                case .link(let link): try store.addText(link, kind: .link)
                case .image(let data, let ext):
                    guard try store.addImage(data, ext: ext, source: .copy) != nil else { return }
                case .files(let urls):
                    var saved = 0
                    var firstError: Error?
                    for url in urls {
                        do {
                            let type = UTType(filenameExtension: url.pathExtension)
                            try store.addFile(url, kind: type?.conforms(to: .image) == true ? .imageFile : .file, from: .copy)
                            saved += 1
                        } catch { firstError = firstError ?? error }
                    }
                    if let firstError {
                        let notice = Notice(firstError)
                        if !quiet || notice == .failed { return notify(notice) }
                        if saved == 0 { return }
                    }
                }
                notify(.saved)
            } catch {
                notify(Notice(error))
            }
        }
    }

    // MARK: 클립보드 캡처

    private func saveCapture(_ data: Data, _ ext: String) {
        queue.async { [store, notify] in
            do {
                if try store.addImage(data, ext: ext, source: .captureClipboard) != nil { notify(.saved) }
            } catch { notify(Notice(error)) }
        }
    }

    private func startWatching() {
        guard watchTimer == nil else { return }
        watchTimer = Self.timer(0.3) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            switch watch.sample(count: pasteboard.changeCount, at: ProcessInfo.processInfo.systemUptime) {
            case .wait: break
            case .idle: stopWatching()
            case .inspect:
                if (pasteboard.types ?? []).isEmpty { return watch.recheck() }
                guard case .image(let data, let ext)? = PasteboardReader.readCapture(pasteboard) else { return }
                watch.disarm()
                stopWatching()
                saveCapture(data, ext)
            }
        }
    }

    private func stopWatching() {
        watchTimer?.invalidate()
        watchTimer = nil
    }
}

/// 화면 구석에 잠깐 보여줄 말
enum Notice: Equatable {
    case saved, copied, skippedPrivate, tooLarge, folder, failed, originalKept

    init(_ error: Error) {
        switch error as? StoreError {
        case .tooLarge: self = .tooLarge
        case .notRegularFile: self = .folder
        default: self = .failed
        }
    }

    var text: String {
        switch self {
        case .saved: L("챙겼어요", "Got it")
        case .copied: L("복사했어요", "Copied")
        case .skippedPrivate: L("비밀 내용은 챙기지 않아요", "Private, so not kept")
        case .tooLarge: L("1GB가 넘는 파일은 챙기지 못해요", "Files over 1 GB can’t be kept")
        case .folder: L("폴더는 챙기지 못해요", "Folders can’t be kept")
        case .failed: L("챙기지 못했어요. 원본은 그대로예요", "Couldn’t keep it. The original is untouched")
        case .originalKept: L("챙겼어요. 원본은 그대로 뒀어요", "Got it. The original is still there")
        }
    }

    var isSuccess: Bool { [.saved, .copied, .originalKept].contains(self) }
}
