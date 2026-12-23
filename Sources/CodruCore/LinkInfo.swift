import Foundation

/// 링크를 사이트와 읽기 쉬운 주소로 나눈다. 주소만 분석하며 사이트에 접속하지 않는다.
public struct LinkInfo: Equatable, Sendable {
    /// 열 때 쓰는 주소. `www.example.com`처럼 생략된 경우 https를 붙인다.
    public let url: URL
    /// `www.`를 뺀 사이트 이름. 메일 주소면 도메인
    public let site: String
    /// 사이트 뒤의 경로와 검색 조건. 한글 주소는 풀어서 보여준다.
    public let detail: String

    public var slack: SlackLink? { SlackLink(url) }

    public init?(_ string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }

        if trimmed.lowercased().hasPrefix("mailto:") {
            let address = trimmed.dropFirst(7).prefix { $0 != "?" }
            guard let at = address.lastIndex(of: "@"), at != address.startIndex, let url = URL(string: trimmed) else { return nil }
            let domain = address[address.index(after: at)...]
            guard !domain.isEmpty else { return nil }
            self.url = url
            site = domain.lowercased()
            detail = String(address)
            return
        }

        if trimmed.lowercased().hasPrefix("slack://"), trimmed.count > 8, let url = URL(string: trimmed) {
            self.url = url
            site = "slack.com"
            detail = String(trimmed.dropFirst(8))
            return
        }

        let hasScheme = ["http://", "https://"].contains { trimmed.lowercased().hasPrefix($0) }
        guard hasScheme || Self.looksLikeAddress(trimmed),
              let url = URL(string: hasScheme ? trimmed : "https://" + trimmed),
              let host = url.host(percentEncoded: false)?.lowercased(), !host.isEmpty else { return nil }
        self.url = url
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        site = url.port.map { "\(bare):\($0)" } ?? bare
        let path = url.path(percentEncoded: false)
        var detail = path == "/" ? "" : path
        if let query = url.query(percentEncoded: false), !query.isEmpty { detail += "?" + query }
        if let fragment = url.fragment(percentEncoded: false), !fragment.isEmpty { detail += "#" + fragment }
        self.detail = detail
    }

    /// `www.`로 시작하거나 `example.com/경로` 꼴일 때만 주소로 본다.
    /// `README.md`, `docs/a.txt`, `user@example.com/a` 같은 글자는 링크가 아니다.
    private static func looksLikeAddress(_ string: String) -> Bool {
        let host = string.prefix { !"/?#".contains($0) }.lowercased()
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, let last = labels.last, last.count >= 2, last.allSatisfy({ $0.isASCII && $0.isLetter }),
              labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } })
        else { return false }
        if labels[0] == "www" { return labels.count >= 3 }
        return string.dropFirst(host.count).first == "/"
    }
}
