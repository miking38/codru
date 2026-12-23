import Foundation

public struct KeyModifiers: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt64
    public init(rawValue: UInt64) { self.rawValue = rawValue }
    // CGEventFlags, NSEvent.ModifierFlags와 같은 값
    public static let shift = KeyModifiers(rawValue: 1 << 17)
    public static let control = KeyModifiers(rawValue: 1 << 18)
    public static let option = KeyModifiers(rawValue: 1 << 19)
    public static let command = KeyModifiers(rawValue: 1 << 20)
    public static let all: KeyModifiers = [.shift, .control, .option, .command]
}

public struct KeyCombo: Hashable, Codable, Sendable {
    public var keyCode: UInt16
    public var modifiers: KeyModifiers

    public init(keyCode: UInt16, modifiers: KeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(.all)
    }

    /// ⌃⌥V
    public static let openLibrary = KeyCombo(keyCode: 9, modifiers: [.control, .option])
}

/// 시스템 설정의 캡처 단축키(com.apple.symbolichotkeys)를 읽는다.
public enum CaptureShortcuts {
    /// 28·29: 전체 화면, 30·31: 영역, 181·182: Touch Bar, 184: 캡처 도구. 뒤쪽 짝은 클립보드용.
    static let defaults: [String: KeyCombo] = [
        "28": KeyCombo(keyCode: 20, modifiers: [.command, .shift]),
        "29": KeyCombo(keyCode: 20, modifiers: [.command, .shift, .control]),
        "30": KeyCombo(keyCode: 21, modifiers: [.command, .shift]),
        "31": KeyCombo(keyCode: 21, modifiers: [.command, .shift, .control]),
        "181": KeyCombo(keyCode: 22, modifiers: [.command, .shift]),
        "182": KeyCombo(keyCode: 22, modifiers: [.command, .shift, .control]),
        "184": KeyCombo(keyCode: 23, modifiers: [.command, .shift]),
    ]

    public static func combos(from hotKeys: [String: Any]?) -> Set<KeyCombo> {
        var result = Set<KeyCombo>()
        for (id, fallback) in defaults {
            guard let entry = hotKeys?[id] as? [String: Any] else {
                result.insert(fallback)
                continue
            }
            if let enabled = entry["enabled"] as? NSNumber, !enabled.boolValue { continue }
            let value = entry["value"] as? [String: Any]
            let numbers = (value?["parameters"] as? [Any])?.compactMap { ($0 as? NSNumber)?.int64Value }
            if let numbers, numbers.count >= 3, (0..<0xFFFF).contains(numbers[1]) {
                result.insert(KeyCombo(keyCode: UInt16(numbers[1]),
                                       modifiers: KeyModifiers(rawValue: UInt64(bitPattern: numbers[2]))))
            } else {
                result.insert(fallback)
            }
        }
        return result
    }
}

/// 이벤트 탭이 받은 키 가운데 필요한 두 가지만 통과시킨다. 나머지는 버린다.
public enum KeyClassifier {
    public enum Action: Equatable, Sendable { case copy, capture }

    public static func classify(keyCode: UInt16, modifiers: KeyModifiers, character: String?,
                                isRepeat: Bool, captureCombos: Set<KeyCombo>) -> Action? {
        guard !isRepeat, modifiers.contains(.command) else { return nil }
        let mods = modifiers.intersection(.all)
        if captureCombos.contains(KeyCombo(keyCode: keyCode, modifiers: mods)) { return .capture }
        guard mods == .command else { return nil }
        // 드보락처럼 C 위치가 다른 자판은 글자로, 한글처럼 글자가 다른 자판은 키 위치로 판단한다.
        if let scalar = character?.lowercased().unicodeScalars.first,
           scalar.isASCII, scalar.properties.isAlphabetic || scalar.properties.generalCategory == .otherPunctuation {
            return scalar == "c" ? .copy : nil
        }
        return keyCode == 8 ? .copy : nil
    }
}
