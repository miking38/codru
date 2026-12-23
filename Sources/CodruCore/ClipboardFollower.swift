import Foundation

/// 복사할 때마다 챙기는 방식. 클립보드 변경 횟수만 보므로 입력 모니터링 권한이 필요 없다.
public struct ClipboardFollower: Sendable {
    private var count: Int
    private var isPending = false

    /// - Parameter count: 시작할 때의 changeCount. 이미 들어 있던 내용은 챙기지 않는다.
    public init(count: Int) { self.count = count }

    /// 새 내용이 들어오고 한 번 더 확인할 때까지 그대로면 true
    public mutating func sample(count: Int) -> Bool {
        if count != self.count {
            self.count = count
            isPending = true
            return false
        }
        defer { isPending = false }
        return isPending
    }

    /// 비워지기만 하고 내용이 아직 없을 때 다음 확인에서 다시 본다.
    public mutating func recheck() { isPending = true }
}
