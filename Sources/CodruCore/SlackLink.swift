import Foundation

/// Slack 주소를 워크스페이스와 종류로 나눈다. Slack에 접속하지 않고 주소에 적힌 것만 읽는다.
public struct SlackLink: Equatable, Sendable {
    public enum Target: Equatable, Sendable {
        case message(Date), reply(Date), channel, file(String), other
    }

    /// `team.slack.com`의 team. 주소에 없으면 nil
    public let workspace: String?
    public let target: Target

    public static func isSlack(_ url: URL) -> Bool {
        if url.scheme?.lowercased() == "slack" { return true }
        guard let host = url.host()?.lowercased() else { return false }
        return host == "slack.com" || host.hasSuffix(".slack.com")
    }

    public init?(_ url: URL) {
        guard Self.isSlack(url) else { return nil }
        let labels = (url.host() ?? "").lowercased().split(separator: ".").map(String.init)
        // team.slack.com, team.enterprise.slack.com. app과 www는 워크스페이스가 아니다.
        workspace = url.scheme?.lowercased() != "slack" && labels.count >= 3 && !["app", "www"].contains(labels[0])
            ? labels[0] : nil

        let parts = url.path(percentEncoded: false).split(separator: "/").map(String.init)
        if parts.first == "archives", parts.count >= 3, let date = Self.date(parts[2]) {
            let isReply = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.contains { $0.name == "thread_ts" } == true
            target = isReply ? .reply(date) : .message(date)
        } else if parts.first == "archives", parts.count == 2 {
            target = .channel
        } else if parts.first == "client", parts.count >= 3 {
            target = .channel
        } else if parts.first == "files", parts.count >= 4, let name = parts.last {
            target = .file(name)
        } else {
            target = .other
        }
    }

    /// `p1700000000123456`은 1700000000.123456초에 쓴 메시지다.
    private static func date(_ part: String) -> Date? {
        guard part.hasPrefix("p"), part.count == 17, let micros = Int64(part.dropFirst()) else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(micros / 1_000_000))
    }
}

/// 문장 속에서 주소를 찾는다.
public enum LinkFinder {
    /// 로그나 HTML을 복사했을 때 링크 탭이 넘치지 않게 한다.
    public static let limit = 20

    private static let pattern = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9@./_-])(?:https?://|slack://|www\.)[^\s<>"'`|\[\]{}“”‘’「」『』]+"#, options: .caseInsensitive)

    public static func links(in text: String) -> [String] {
        var found: [String] = []
        pattern.enumerateMatches(in: text, range: NSRange(text.startIndex..., in: text)) { match, _, stop in
            guard let match, let range = Range(match.range, in: text) else { return }
            let link = trim(String(text[range]))
            guard LinkInfo(link) != nil, !found.contains(link) else { return }
            found.append(link)
            if found.count == limit { stop.pointee = true }
        }
        return found
    }

    /// 문장 부호와 바로 붙은 조사를 뗀다. "https://example.com/a를" → "https://example.com/a"
    private static func trim(_ link: String) -> String {
        var link = Substring(link)
        while let last = link.last {
            if ".,;:!?…。，、*_~".contains(last) { link.removeLast(); continue }
            if last == ")", link.filter({ $0 == ")" }).count > link.filter({ $0 == "(" }).count { link.removeLast(); continue }
            let body = link.reversed().drop { isHangul($0) }
            let tail = link.count - body.count
            // "/wiki/서랍"처럼 한글로 된 경로는 그대로 둔다.
            if tail > 0, let before = body.first, !"/=-_%".contains(before) { link.removeLast(tail); continue }
            break
        }
        return String(link)
    }

    private static func isHangul(_ character: Character) -> Bool {
        character.unicodeScalars.allSatisfy { (0xAC00...0xD7A3).contains($0.value) || (0x3130...0x318F).contains($0.value) }
    }
}
