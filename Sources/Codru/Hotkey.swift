import Carbon
import CodruCore
import Foundation

/// 보관함을 여는 전역 단축키. 권한이 필요 없는 Carbon 방식을 쓴다.
final class Hotkey {
    var action: (() -> Void)?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, info in
            guard let info else { return noErr }
            Unmanaged<Hotkey>.fromOpaque(info).takeUnretainedValue().action?()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// 다른 앱이 이미 쓰는 조합이면 false
    @discardableResult
    func register(_ combo: KeyCombo) -> Bool {
        unregister()
        var modifiers = 0
        if combo.modifiers.contains(.command) { modifiers |= cmdKey }
        if combo.modifiers.contains(.shift) { modifiers |= shiftKey }
        if combo.modifiers.contains(.option) { modifiers |= optionKey }
        if combo.modifiers.contains(.control) { modifiers |= controlKey }
        let id = EventHotKeyID(signature: 0x434F_4452, id: 1)   // CODR
        return RegisterEventHotKey(UInt32(combo.keyCode), UInt32(modifiers), id,
                                   GetApplicationEventTarget(), 0, &hotKey) == noErr
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }
}

extension KeyCombo {
    var label: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + Self.keyName(keyCode)
    }

    private static func keyName(_ code: UInt16) -> String {
        let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let name = special[Int(code)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "#\(code)" }
        let data = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        data.withUnsafeBytes {
            guard let layout = $0.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
            UCKeyTranslate(layout, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &characters)
        }
        return length > 0 ? String(utf16CodeUnits: characters, count: length).uppercased() : "#\(code)"
    }
}
