import AppKit

enum Permissions {
    static var canListenKeys: Bool { CGPreflightListenEventAccess() }

    static func requestKeys() {
        // 처음이면 시스템이 묻고 목록에 앱을 추가한다. 이미 거절했다면 설정 화면에서 켜야 한다.
        CGRequestListenEventAccess()
        open("Privacy_ListenEvent")
    }

    static func openFolderSettings() { open("Privacy_FilesAndFolders") }
    static func openPasteboardSettings() { open("Privacy_Pasteboard") }

    static func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
    }

    private static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// 최신 macOS는 다른 앱이 복사한 내용을 읽을 때 허용을 받게 할 수 있다.
    /// 오래된 SDK에서도 빌드되도록 이름으로 조회한다. (0 기본, 1 묻기, 2 항상 허용, 3 항상 거부)
    static var pasteboardDenied: Bool {
        let board = NSPasteboard.general
        guard board.responds(to: NSSelectorFromString("accessBehavior")) else { return false }
        return (board.value(forKey: "accessBehavior") as? Int) == 3
    }
}
