import AppKit
import CodruCore
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let isDemo: Bool
    private let settings: AppSettings
    private let work = DispatchQueue(label: "codru.work", qos: .userInitiated)
    private let recognition = DispatchQueue(label: "codru.recognition", qos: .utility)
    private let keys = KeyMonitor()
    private let toast = Toast()
    private var store: ItemStore!
    private var model: LibraryModel!
    private var copies: CopyCoordinator!
    private var captures: CaptureCoordinator!
    private var library: LibraryPanel!
    private var hotkey: Hotkey!
    private var fallbackHotkey: Hotkey!
    private var statusItem: NSStatusItem!
    private var windows: [String: NSWindow] = [:]
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var bag = Set<AnyCancellable>()
    /// 글자 인식을 맡긴 항목. recognition 큐가 아니라 메인에서만 쓴다.
    private var recognizing = Set<UUID>()

    init(demo: Bool) {
        isDemo = demo
        settings = demo ? DemoData.settings() : AppSettings()
    }

    static var storageRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Codru")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = isDemo ? try DemoData.store() : try ItemStore(root: Self.storageRoot, retention: settings.retention)
        } catch {
            let alert = NSAlert()
            alert.messageText = L("보관함을 열 수 없어요", "Can’t open the drawer")
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return NSApp.terminate(nil)
        }
        model = LibraryModel(store: store, settings: settings)
        let notify: (Notice) -> Void = { [weak self] notice in
            DispatchQueue.main.async { self?.toast.show(notice) }
        }
        model.notify = notify
        model.openSettings = { [weak self] in self?.showSettings() }
        library = LibraryPanel(model: model)
        installMenu()
        installStatusItem()

        hotkey = Hotkey()
        hotkey.action = { [weak self] in self?.toggleLibrary() }
        fallbackHotkey = Hotkey()
        fallbackHotkey.action = hotkey.action
        settings.$openShortcut.sink { [weak self] combo in self?.registerShortcut(combo, KeyMonitor.systemHotKeys()) }
            .store(in: &bag)

        if !isDemo { try? store.collectLinksFromOlderTexts() }
        store.onChange = { [weak self] in
            DispatchQueue.main.async { self?.storeChanged() }
        }
        if isDemo { return toggleLibrary() }

        copies = CopyCoordinator(store: store, settings: settings, queue: work, notify: notify)
        captures = CaptureCoordinator(store: store, queue: work, notify: notify)
        keys.onKey = { [weak self] in self?.copies.handle($0, at: $1, count: $2) }
        captures.onStatus = { [weak self] folder, unreadable in
            guard let model = self?.model else { return }
            if model.systemFolder != folder { model.systemFolder = folder }
            if model.unreadable != unreadable { model.unreadable = unreadable }
        }
        settings.objectWillChange.sink { [weak self] in
            // 값이 바뀐 다음에 읽는다.
            DispatchQueue.main.async { self?.applySettings() }
        }.store(in: &bag)

        // 창이 없어도 늦춰지거나(App Nap) 자동으로 종료되지 않게 한다. 맥이 잠드는 것은 막지 않는다.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .automaticTerminationDisabled],
            reason: "Watching for copies and new screenshots")

        applySettings()
        maintain()
        storeChanged()
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.maintain() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) {
            [weak self] _ in self?.sweep()
        }
        NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) {
            [weak self] _ in self?.sweep()
        }

        if settings.didOnboard { startKeeping() } else { showOnboarding() }
    }

    /// 응용 프로그램 폴더에서 다시 열면 보관함을 보여준다. 메뉴바 아이콘이 가려졌을 때도 쓸 수 있다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !settings.didOnboard, !isDemo { showOnboarding() } else { toggleLibrary() }
        return false
    }

    private func startKeeping() {
        copies.start()
        captures.start()
    }

    // MARK: 주기 작업

    private var lastSweep = Date.distantPast

    private func maintain() {
        let hotKeys = KeyMonitor.systemHotKeys()
        keys.reloadShortcuts(hotKeys)
        // 시스템 설정에서 겹치는 단축키를 끄거나 켜면 따라간다.
        if SystemShortcuts.uses(settings.openShortcut, in: hotKeys) != model.shortcutUsedBySystem {
            registerShortcut(settings.openShortcut, hotKeys)
        }
        let allowed = keys.start()
        if model.keysAllowed != allowed { model.keysAllowed = allowed }
        let denied = Permissions.pasteboardDenied
        if model.pasteboardDenied != denied { model.pasteboardDenied = denied }
        if Date().timeIntervalSince(lastSweep) >= 60 { sweep() }
    }

    /// macOS가 이미 쓰는 조합이면 앱까지 오지 않을 수 있어 ⌃⌥V도 함께 받는다.
    private func registerShortcut(_ combo: KeyCombo, _ hotKeys: [String: Any]?) {
        model.shortcutTaken = !hotkey.register(combo)
        model.shortcutUsedBySystem = SystemShortcuts.uses(combo, in: hotKeys)
        if model.shortcutUsedBySystem { fallbackHotkey.register(.openLibraryFallback) } else { fallbackHotkey.unregister() }
    }

    private func sweep() {
        lastSweep = Date()
        work.async { [store] in store?.sweep() }
    }

    private func applySettings() {
        store.retention = settings.retention
        copies.applySettings()
        captures.configure(movesOriginals: settings.movesOriginals, extraFolders: settings.extraFolders)
    }

    private func storeChanged() {
        model.reload()
        guard !isDemo else { return }
        for item in store.items where item.kind.isStillImage && item.recognizedText == nil
            && recognizing.insert(item.id).inserted {
            recognition.async { [store] in
                guard let store else { return }
                let text = autoreleasepool { TextRecognizer.recognize(store.url(for: item)) }
                try? store.setRecognizedText(item.id, text ?? "")
            }
        }
    }

    // MARK: 메뉴바

    private func installStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "codru"
        guard let button = statusItem.button else { return }
        button.image = Theme.menuBarIcon
        button.toolTip = appName
        button.target = self
        button.action = #selector(statusClicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    @objc private func statusClicked() {
        let event = NSApp.currentEvent
        guard event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true else { return toggleLibrary() }
        let menu = NSMenu()
        menu.addItem(ActionItem(L("보관함 열기", "Open Drawer")) { [weak self] in self?.toggleLibrary() })
        menu.addItem(ActionItem(L("설정…", "Settings…"), ",") { [weak self] in self?.showSettings() })
        if !isDemo { menu.addItem(ActionItem(L("처음 안내 보기", "Show Welcome")) { [weak self] in self?.showOnboarding() }) }
        menu.addItem(.separator())
        menu.addItem(ActionItem(L("챙겨 종료", "Quit Codru"), "q") { NSApp.terminate(nil) })
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func toggleLibrary() {
        let anchor = statusItem.button.flatMap { button in button.window?.convertToScreen(button.convert(button.bounds, to: nil)) }
        library.toggle(below: anchor)
    }

    /// 화면에 보이지는 않지만 검색창의 ⌘V, ⌘A 같은 편집 단축키에 필요하다.
    private func installMenu() {
        let main = NSMenu()
        let app = NSMenuItem()
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: L("챙겨 종료", "Quit Codru"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let edit = NSMenuItem()
        edit.submenu = NSMenu(title: L("편집", "Edit"))
        for (title, action, key) in [
            (L("오려두기", "Cut"), #selector(NSText.cut), "x"), (L("복사", "Copy"), #selector(NSText.copy(_:)), "c"),
            (L("붙여넣기", "Paste"), #selector(NSText.paste), "v"), (L("전체 선택", "Select All"), #selector(NSText.selectAll), "a"),
            (L("닫기", "Close"), #selector(NSWindow.performClose), "w"),
        ] { edit.submenu?.addItem(withTitle: title, action: action, keyEquivalent: key) }
        main.items = [app, edit]
        NSApp.mainMenu = main
    }

    // MARK: 창

    private func showSettings() {
        library.close()
        show("settings", title: L("챙겨 설정", "Codru Settings")) { SettingsView(model: model, settings: settings) }
    }

    private func showOnboarding() {
        show("welcome", title: appName) {
            // 처음에는 켜진 상태로 제안하고, 다시 볼 때는 지금 상태를 보여준다.
            OnboardingView(model: model, settings: settings,
                           opensAtLogin: settings.didOnboard ? LoginItem.isOn : true) { [weak self] opensAtLogin in
                guard let self else { return }
                LoginItem.set(opensAtLogin)
                windows.removeValue(forKey: "welcome")?.close()
                settings.didOnboard = true
                startKeeping()
                toggleLibrary()
            }
        }
    }

    private func show(_ key: String, title: String, @ViewBuilder content: () -> some View) {
        let window = windows[key] ?? {
            let window = NSWindow(contentViewController: NSHostingController(rootView: content()))
            window.styleMask = [.titled, .closable]
            window.title = title
            window.isReleasedWhenClosed = false
            window.center()
            windows[key] = window
            return window
        }()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
