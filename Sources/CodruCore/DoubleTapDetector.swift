import Foundation

/// ⌘C 두 번 누름 판정. 성공하면 초기화되어 세 번째 누름은 새로 센다.
public struct DoubleTapDetector: Sendable {
    public var interval: TimeInterval
    private var last: TimeInterval?

    public init(interval: TimeInterval = 0.4) { self.interval = interval }

    public mutating func press(at time: TimeInterval) -> Bool {
        if let last, time >= last, time - last <= interval {
            self.last = nil
            return true
        }
        last = time
        return false
    }
}

/// 두 번째 복사가 클립보드에 반영될 때까지 기다릴지 판단한다.
public struct ClipboardSettler: Sendable {
    public enum Decision: Equatable, Sendable { case wait, read, giveUp }

    let firstCount: Int
    let secondCount: Int
    let start: TimeInterval
    let timeout: TimeInterval
    let quiet: TimeInterval
    private var lastCount: Int
    private var lastChange: TimeInterval

    /// - Parameters:
    ///   - firstCount: 첫 번째 ⌘C 순간의 changeCount
    ///   - secondCount: 두 번째 ⌘C 순간의 changeCount
    public init(firstCount: Int, secondCount: Int, start: TimeInterval,
                timeout: TimeInterval = 1.5, quiet: TimeInterval = 0.08) {
        self.firstCount = firstCount
        self.secondCount = secondCount
        self.start = start
        self.timeout = timeout
        self.quiet = quiet
        lastCount = secondCount
        lastChange = start
    }

    public mutating func sample(count: Int, at now: TimeInterval) -> Decision {
        if count != lastCount {
            lastCount = count
            lastChange = now
        }
        if count != secondCount, now - lastChange >= quiet { return .read }
        guard now - start >= timeout else { return .wait }
        // 두 번째 복사를 무시하는 앱이라도 첫 번째 복사는 새 내용이다.
        // 둘 다 없었다면 예전 내용이므로 읽지 않는다.
        return count != firstCount ? .read : .giveUp
    }
}
