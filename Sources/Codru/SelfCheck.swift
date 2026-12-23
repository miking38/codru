import AppKit
import CodruCore

/// 감시와 타이머까지 연결한 흐름을 임시 폴더와 전용 클립보드로 확인한다.
/// 실제 바탕화면, 클립보드, 키 입력은 쓰지 않는다. 사용: `Codru --self-check`
enum SelfCheck {
    static func run() throws -> Bool {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("codru-check-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }
        let desktop = base.appendingPathComponent("desktop"), moved = base.appendingPathComponent("moved")
        let extra = base.appendingPathComponent("extra")
        for folder in [desktop, moved, extra] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        let store = try ItemStore(root: base.appendingPathComponent("store"), trash: { try fm.removeItem(at: $0) })
        let queue = DispatchQueue(label: "codru.check")
        let images = DemoData.sampleImages()
        var ok = true

        func wait(_ seconds: TimeInterval = 6, until done: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(seconds)
            while !done(), Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
            return done()
        }
        func pause(_ seconds: TimeInterval) { _ = wait(seconds) { false } }
        func check(_ name: String, _ passed: Bool) {
            print(passed ? "ok   " : "FAIL ", name)
            ok = ok && passed
        }
        func has(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }
        func kept(_ name: String) -> Bool { store.items.contains { $0.name == name } }

        // MARK: 폴더 감시
        let old = desktop.appendingPathComponent("Screenshot 2020.png")
        try images[0].write(to: old)
        let location = Locked(desktop)
        let captures = CaptureCoordinator(store: store, queue: queue, locate: { location.value }, notify: { _ in })
        captures.configure(movesOriginals: true, extraFolders: [extra.path])
        captures.start()
        queue.sync {}

        let shots = (1...3).map { desktop.appendingPathComponent("Screenshot \($0).png") }
        for (index, url) in shots.enumerated() { try images[index].write(to: url) }
        check("새 스크린샷 3장을 옮긴다", wait { shots.allSatisfy { kept($0.lastPathComponent) && !has($0) } })
        let other = extra.appendingPathComponent("capture-app.png")
        try images[3].write(to: other)
        check("추가한 폴더의 새 이미지를 옮긴다", wait { kept(other.lastPathComponent) && !has(other) })

        location.value = moved
        let relocated = moved.appendingPathComponent("Screenshot 4.png")
        try images[4].write(to: relocated)
        check("저장 위치가 바뀌면 따라간다", wait(10) { kept(relocated.lastPathComponent) && !has(relocated) })

        captures.configure(movesOriginals: false, extraFolders: [])
        let stay = moved.appendingPathComponent("Screenshot 5.png")
        try images[0].write(to: stay)
        check("원본 두기에서는 원본을 남긴다", wait { kept(stay.lastPathComponent) } && has(stay))
        check("기존 스크린샷은 그대로다", has(old) && !kept(old.lastPathComponent))

        // MARK: 클립보드
        let board = NSPasteboard(name: .init("codru-check-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let settings = DemoData.settings()
        board.clearContents()
        board.setString("켜기 전", forType: .string)
        let copies = CopyCoordinator(store: store, settings: settings, queue: queue, pasteboard: board, notify: { _ in })
        func uptime() -> TimeInterval { ProcessInfo.processInfo.systemUptime }
        func put(_ text: String, hidden: Bool = false) {
            board.clearContents()
            board.setString(text, forType: .string)
            if hidden { board.setString("", forType: .init("org.nspasteboard.ConcealedType")) }
        }
        func hasText(_ text: String) -> Bool { store.items.contains { $0.text == text } }
        /// ⌘C 두 번. 두 번째 복사는 조금 늦게 반영된다.
        func doubleCopy(_ text: String, hidden: Bool = false) {
            copies.handle(.copy, at: uptime(), count: board.changeCount)
            put("이전 내용", hidden: hidden)
            copies.handle(.copy, at: uptime(), count: board.changeCount)
            pause(0.2)
            put(text, hidden: hidden)
        }
        // 복사할 때마다 (키 감지 없이)
        copies.start()
        pause(0.5)
        put("그냥 복사")
        check("복사하면 바로 저장한다", wait { hasText("그냥 복사") })
        put("회의록은 https://example.com/notes 를 보세요")
        check("문장 속 주소를 링크로도 모은다", wait {
            store.items.contains { $0.shelf == .links && $0.text == "https://example.com/notes" }
        } && hasText("회의록은 https://example.com/notes 를 보세요"))
        put("자동 비밀번호", hidden: true)
        pause(0.8)
        board.clearContents()
        board.setString("다시 복사", forType: .string)
        board.setString("", forType: PasteboardReader.ownType)
        pause(0.8)
        check("켜기 전 내용, 숨김 내용, 보관함에서 다시 복사한 것은 저장하지 않는다",
              !hasText("켜기 전") && !hasText("자동 비밀번호") && !hasText("다시 복사"))
        copies.handle(.capture, at: uptime(), count: board.changeCount)
        board.clearContents()
        board.setData(images[5], forType: .png)
        check("캡처 단축키 뒤의 이미지는 스크린샷으로 저장한다", wait { store.items[0].source == .captureClipboard })

        // ⌘C 두 번
        settings.savesEveryCopy = false
        copies.applySettings()
        copies.handle(.copy, at: uptime(), count: board.changeCount)
        put("한 번")
        pause(1)
        check("한 번 누르면 저장하지 않는다", !hasText("한 번"))
        doubleCopy("두 번")
        check("두 번째 복사가 반영된 내용을 저장한다", wait { hasText("두 번") } && !hasText("이전 내용"))
        pause(0.5)
        doubleCopy("가짜 비밀번호", hidden: true)
        pause(2)
        check("숨김 내용은 저장하지 않는다", !hasText("가짜 비밀번호"))

        let before = store.items.count
        copies.handle(.capture, at: uptime(), count: board.changeCount)
        pause(0.4)
        board.clearContents()
        pause(0.7)   // 비운 뒤 내용이 늦게 들어오는 경우
        board.setData(images[5], forType: .png)
        check("캡처 단축키 뒤의 이미지를 스크린샷으로 저장한다",
              wait { store.items.count == before + 1 && store.items[0].source == .captureClipboard })
        board.clearContents()
        board.setData(images[1], forType: .png)
        pause(1)
        check("그 밖의 이미지는 저장하지 않는다", store.items.count == before + 1)
        return ok
    }

    private final class Locked<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Value
        init(_ value: Value) { stored = value }
        var value: Value {
            get { lock.withLock { stored } }
            set { lock.withLock { stored = newValue } }
        }
    }
}
