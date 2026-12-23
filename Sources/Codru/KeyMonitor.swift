import AppKit
import CodruCore

/// 읽기 전용 이벤트 탭. 전용 스레드에서 돌아 입력을 늦추지 않으며,
/// ⌘C와 캡처 단축키가 아닌 키는 그 자리에서 버린다.
final class KeyMonitor {
    /// (종류, 누른 시각, 그 순간의 클립보드 changeCount). 메인 스레드에서 호출된다.
    var onKey: ((KeyClassifier.Action, TimeInterval, Int) -> Void)?

    private let lock = NSLock()
    private var combos = CaptureShortcuts.combos(from: nil)
    private var tap: CFMachPort?
    private var runLoop: CFRunLoop?

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    /// 시스템 설정의 단축키 목록
    static func systemHotKeys() -> [String: Any]? {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain) as? [String: Any]
    }

    func reloadShortcuts(_ hotKeys: [String: Any]?) {
        let updated = CaptureShortcuts.combos(from: hotKeys)
        lock.withLock { combos = updated }
    }

    /// 권한이 없으면 false
    @discardableResult
    func start() -> Bool {
        if isRunning { return true }
        stop()
        guard CGPreflightListenEventAccess() else { return false }
        let callback: CGEventTapCallBack = { _, type, event, info in
            if let info {
                Unmanaged<KeyMonitor>.fromOpaque(info).takeUnretainedValue().handle(type, event)
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                          eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            self?.runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "codru.keys"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoop { CFRunLoopStop(runLoop) }
        tap = nil
        runLoop = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard type == .keyDown else { return }
        let modifiers = KeyModifiers(rawValue: event.flags.rawValue)
        guard modifiers.contains(.command) else { return }

        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &characters)
        let action = KeyClassifier.classify(
            keyCode: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
            modifiers: modifiers,
            character: length > 0 ? String(utf16CodeUnits: characters, count: length) : nil,
            isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
            captureCombos: lock.withLock { combos })
        guard let action else { return }
        let time = ProcessInfo.processInfo.systemUptime
        let count = NSPasteboard.general.changeCount
        DispatchQueue.main.async { [weak self] in self?.onKey?(action, time, count) }
    }
}
