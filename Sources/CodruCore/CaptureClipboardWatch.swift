import Foundation

/// 캡처 단축키 뒤에 클립보드가 바뀌는지 지켜본다. ⌘C를 누르면 일반 복사이므로 바로 끝낸다.
public struct CaptureClipboardWatch: Sendable {
    public enum Decision: Equatable, Sendable { case idle, wait, inspect }

    /// 영역 선택이나 캡처 도구를 오래 열어두는 경우를 고려한 시간
    public static let window: TimeInterval = 180

    private var count = 0
    private var deadline: TimeInterval?

    public init() {}

    public var isArmed: Bool { deadline != nil }

    public mutating func arm(count: Int, at now: TimeInterval) {
        self.count = count
        deadline = now + Self.window
    }

    /// 비워지기만 하고 내용이 아직 없을 때 다음 확인에서 다시 본다.
    public mutating func recheck() { count = -1 }

    public mutating func disarm() { deadline = nil }

    public mutating func sample(count: Int, at now: TimeInterval) -> Decision {
        guard let deadline else { return .idle }
        if count != self.count {
            self.count = count
            return .inspect
        }
        if now > deadline { disarm() }
        return isArmed ? .wait : .idle
    }
}
