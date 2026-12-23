import AppKit
import Testing
@testable import CodruCore

@Suite struct DoubleTapTests {
    @Test func 간격_안의_두_번만_인정한다() {
        var detector = DoubleTapDetector(interval: 0.4)
        #expect({ detector.press(at: 10) }() == false)
        #expect({ detector.press(at: 10.35) }() == true)
        #expect({ detector.press(at: 20) }() == false)
        #expect({ detector.press(at: 20.5) }() == false)
        #expect({ detector.press(at: 20.8) }() == true)
    }

    @Test func 세_번째는_새로_센다() {
        var detector = DoubleTapDetector(interval: 0.4)
        #expect({ detector.press(at: 1) }() == false)
        #expect({ detector.press(at: 1.2) }() == true)
        #expect({ detector.press(at: 1.4) }() == false)
        #expect({ detector.press(at: 1.6) }() == true)
    }

    @Test func 간격을_바꿀_수_있다() {
        var detector = DoubleTapDetector(interval: 0.4)
        detector.interval = 0.2
        #expect({ detector.press(at: 1) }() == false)
        #expect({ detector.press(at: 1.3) }() == false)
    }
}

@Suite struct SettlerTests {
    @Test func 두_번째_복사가_반영되고_잠잠해지면_읽는다() {
        var settler = ClipboardSettler(firstCount: 5, secondCount: 6, start: 0)
        #expect({ settler.sample(count: 6, at: 0.03) }() == .wait)
        #expect({ settler.sample(count: 7, at: 0.10) }() == .wait)
        #expect({ settler.sample(count: 8, at: 0.15) }() == .wait)
        #expect({ settler.sample(count: 8, at: 0.20) }() == .wait)
        #expect({ settler.sample(count: 8, at: 0.24) }() == .read)
    }

    @Test func 복사된_것이_없으면_예전_내용을_읽지_않는다() {
        var settler = ClipboardSettler(firstCount: 5, secondCount: 5, start: 0)
        #expect({ settler.sample(count: 5, at: 1) }() == .wait)
        #expect({ settler.sample(count: 5, at: 1.5) }() == .giveUp)
    }

    @Test func 두_번째_복사를_무시하는_앱이면_첫_복사를_읽는다() {
        var settler = ClipboardSettler(firstCount: 5, secondCount: 6, start: 0)
        #expect({ settler.sample(count: 6, at: 1.5) }() == .read)
    }
}

@Suite struct FollowerTests {
    @Test func 새로_복사한_것만_한_번씩_알린다() {
        var follower = ClipboardFollower(count: 5)
        func sample(_ count: Int) -> Bool { follower.sample(count: count) }
        #expect(!sample(5))
        #expect(!sample(6))
        #expect(sample(6))
        #expect(!sample(6))
        #expect(!sample(7))
        #expect(!sample(8))
        #expect(sample(8))
        follower.recheck()
        #expect(sample(8))
    }
}

@Suite struct ShortcutTests {
    let combos = CaptureShortcuts.combos(from: nil)

    func classify(_ code: UInt16, _ mods: KeyModifiers, _ char: String?, repeating: Bool = false) -> KeyClassifier.Action? {
        KeyClassifier.classify(keyCode: code, modifiers: mods, character: char, isRepeat: repeating, captureCombos: combos)
    }

    @Test func 필요한_키만_통과한다() {
        #expect(classify(8, .command, "c") == .copy)
        #expect(classify(8, .command, "ㅊ") == .copy)
        #expect(classify(34, .command, "c") == .copy)   // 드보락
        #expect(classify(8, .command, "j") == nil)
        #expect(classify(8, .command, "c", repeating: true) == nil)
        #expect(classify(8, [.command, .shift], "c") == nil)
        #expect(classify(8, [], "c") == nil)
        #expect(classify(9, .command, "v") == nil)
        #expect(classify(20, [.command, .shift], "#") == .capture)
        #expect(classify(21, [.command, .shift, .control], "$") == .capture)
        #expect(classify(23, [.command, .shift], "%") == .capture)
    }

    @Test func 바꾼_단축키와_끈_단축키를_반영한다() {
        func entry(_ enabled: Bool, _ code: Int, _ mods: Int) -> [String: Any] {
            ["enabled": enabled, "value": ["parameters": [65535, code, mods], "type": "standard"]]
        }
        let combos = CaptureShortcuts.combos(from: [
            "28": entry(true, 18, 1_572_864),   // ⌥⌘1
            "30": entry(false, 21, 1_179_648),
            "184": ["enabled": true],
        ])
        #expect(combos.contains(KeyCombo(keyCode: 18, modifiers: [.command, .option])))
        #expect(!combos.contains(KeyCombo(keyCode: 20, modifiers: [.command, .shift])))
        #expect(!combos.contains(KeyCombo(keyCode: 21, modifiers: [.command, .shift])))
        #expect(combos.contains(KeyCombo(keyCode: 23, modifiers: [.command, .shift])))
        #expect(combos.contains(KeyCombo(keyCode: 21, modifiers: [.command, .shift, .control])))
    }

    @Test func 숫자_키를_순서대로_읽는다() {
        #expect([18, 19, 20, 21, 23, 22, 26, 28, 25].map { KeyCombo.digit(for: $0) } == Array(1...9))
        #expect(KeyCombo.digit(for: 83) == 1)
        #expect(KeyCombo.digit(for: 92) == 9)
        #expect(KeyCombo.digit(for: 29) == nil)   // 0
        #expect(KeyCombo.digit(for: 8) == nil)
    }

    @Test func macOS가_쓰는_단축키인지_알아낸다() {
        func entry(_ enabled: Bool, _ code: Int, _ mods: Int) -> [String: Any] {
            ["enabled": enabled, "value": ["parameters": [65535, code, mods], "type": "standard"]]
        }
        #expect(!SystemShortcuts.uses(.openLibrary, in: nil))   // 기본 단축키는 macOS와 겹치지 않는다
        let open = KeyCombo(keyCode: 49, modifiers: [.option, .command])
        #expect(SystemShortcuts.uses(open, in: nil))   // 바꾼 적이 없으면 기본으로 켜져 있다
        #expect(SystemShortcuts.uses(open, in: ["65": entry(true, 49, 1_572_864)]))
        #expect(!SystemShortcuts.uses(open, in: ["65": entry(false, 49, 1_572_864)]))
        #expect(!SystemShortcuts.uses(open, in: ["65": entry(true, 3, 1_572_864)]))
        #expect(SystemShortcuts.uses(open, in: ["65": entry(false, 49, 1_572_864), "99": entry(true, 49, 1_572_864)]))
        #expect(!SystemShortcuts.uses(.openLibraryFallback, in: nil))
    }

    @Test func 캡처_단축키_뒤에만_클립보드를_본다() {
        var watch = CaptureClipboardWatch()
        #expect({ watch.sample(count: 9, at: 0) }() == .idle)
        watch.arm(count: 9, at: 0)
        #expect({ watch.sample(count: 9, at: 1) }() == .wait)
        #expect({ watch.sample(count: 10, at: 2) }() == .inspect)
        watch.disarm()
        #expect({ watch.sample(count: 11, at: 3) }() == .idle)
        watch.arm(count: 11, at: 3)
        #expect({ watch.sample(count: 11, at: 184) }() == .idle)
    }
}

@Suite struct PasteboardTests {
    /// 실제 클립보드 대신 쓰는 전용 클립보드
    func with(_ fill: (NSPasteboard) -> Void, _ check: (NSPasteboard) -> Void) {
        let board = NSPasteboard(name: .init("codru-test-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        fill(board)
        check(board)
    }

    @Test(arguments: ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                      "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"])
    func 숨김이나_임시_내용은_읽지_않는다(type: String) {
        with({
            $0.setString("fake-secret", forType: .string)
            $0.setString("", forType: .init(type))
        }) {
            #expect(PasteboardReader.read($0) == nil)
            #expect(PasteboardReader.readCapture($0) == nil)
        }
    }

    @Test func 텍스트와_링크를_나눈다() {
        #expect(PasteboardReader.classify("안녕하세요") == .text("안녕하세요"))
        #expect(PasteboardReader.classify(" https://example.com/a?b=1 \n") == .link("https://example.com/a?b=1"))
        #expect(PasteboardReader.classify("보기 https://example.com") == .text("보기 https://example.com"))
        #expect(PasteboardReader.classify("mailto:a@example.com") == .link("mailto:a@example.com"))
        #expect(PasteboardReader.classify("note: 1") == .text("note: 1"))
        with({ $0.setString("  \n", forType: .string) }) { #expect(PasteboardReader.read($0) == nil) }
    }

    @Test func 이미지와_파일을_읽는다() {
        with({ $0.setData(png(), forType: .png) }) {
            #expect(PasteboardReader.read($0) == .image(png(), ext: "png"))
            #expect(PasteboardReader.readCapture($0) == .image(png(), ext: "png"))
        }
        with({ $0.setData(encode(image(), .tiff), forType: .tiff) }) {
            guard case .image(let data, "png") = PasteboardReader.read($0) else { Issue.record("이미지가 아님"); return }
            #expect(ImageTools.pixelSize(of: data)?.width == 240)
        }
        let urls = [URL(fileURLWithPath: "/tmp/a.txt"), URL(fileURLWithPath: "/tmp/b.pdf")]
        with({ $0.writeObjects(urls as [NSURL]) }) { #expect(PasteboardReader.read($0) == .files(urls)) }
    }

    @Test func 글자와_그림이_함께_오면_앞선_쪽을_따른다() {
        with({
            $0.setString("A1\tB1", forType: .string)
            $0.setData(png(), forType: .png)
        }) {
            #expect(PasteboardReader.read($0) == .text("A1\tB1"))
            #expect(PasteboardReader.readCapture($0) == nil)
        }
        with({
            $0.setData(png(), forType: .png)
            $0.setString("https://example.com/cat.png", forType: .string)
        }) { #expect(PasteboardReader.read($0) == .image(png(), ext: "png")) }
    }
}

@Suite struct LinkTests {
    @Test func 사이트와_주소를_나눈다() throws {
        let wiki = try #require(LinkInfo("https://www.Example.org/wiki/%EC%84%9C%EB%9E%8D?a=1#top"))
        #expect(wiki.site == "example.org")
        #expect(wiki.detail == "/wiki/서랍?a=1#top")
        #expect(LinkInfo("https://example.com/")?.detail == "")
        #expect(LinkInfo("http://localhost:3000/a")?.site == "localhost:3000")
        #expect(LinkInfo("mailto:a@example.com?subject=hi")?.site == "example.com")
        #expect(LinkInfo("mailto:a@example.com?subject=hi")?.detail == "a@example.com")
    }

    @Test(arguments: ["www.example.com", "example.com/a/b", "news.example.co.kr/1"])
    func https를_생략한_주소도_링크다(address: String) {
        #expect(LinkInfo(address)?.url.absoluteString == "https://" + address)
        #expect(PasteboardReader.classify(address) == .link(address))
    }

    @Test func 문장_속_주소를_찾는다() {
        let cases: [(String, [String])] = [
            ("보기 https://example.com/a를 확인. 그리고 (https://example.org/b).", ["https://example.com/a", "https://example.org/b"]),
            ("[글](https://example.com/x_(1)) <https://a.slack.com/archives/C1|채널>", ["https://example.com/x_(1)", "https://a.slack.com/archives/C1"]),
            ("https://ko.example.org/wiki/서랍 https://ko.example.org/wiki/서랍", ["https://ko.example.org/wiki/서랍"]),
            ("한글 뒤https://example.com, www.example.net!", ["https://example.com", "www.example.net"]),
            ("README.md, a@example.com, main.swift/x", []),
        ]
        for (text, links) in cases { #expect(LinkFinder.links(in: text) == links) }
        let many = (1...50).map { "https://example.com/\($0)" }.joined(separator: " ")
        #expect(LinkFinder.links(in: many).count == LinkFinder.limit)
    }

    @Test func Slack_주소를_구분하고_읽는다() throws {
        func slack(_ string: String) -> SlackLink? { LinkInfo(string)?.slack }
        let time = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(slack("https://team.slack.com/archives/C1/p1700000000123456")?.target == .message(time))
        #expect(slack("https://team.slack.com/archives/C1/p1700000000123456?thread_ts=1.2&cid=C1")?.target == .reply(time))
        #expect(slack("https://team.slack.com/archives/C1")?.workspace == "team")
        #expect(slack("https://team.slack.com/archives/C1")?.target == .channel)
        #expect(slack("https://team.slack.com/files/U1/F1/plan.pdf")?.target == .file("plan.pdf"))
        #expect(slack("https://app.slack.com/client/T1/C1")?.workspace == nil)
        #expect(slack("slack://channel?team=T1&id=C1") != nil)
        #expect(slack("https://notslack.com/archives/C1") == nil)
        #expect(slack("https://example.com/slack.com") == nil)
    }

    @Test(arguments: ["README.md", "main.swift", "docs/a.txt", "1.5/2", "a@example.com", "a@example.com/b", "www.",
                      "v1.2.3", "https://", "file:///tmp/a", "안녕.하세요/네", "보기 https://example.com", ""])
    func 주소가_아닌_글자는_텍스트다(text: String) {
        #expect(LinkInfo(text) == nil)
        #expect(PasteboardReader.classify(text) == .text(text))
    }
}

@Suite struct RecognitionTests {
    @Test func 이미지_속_한국어와_영어를_인식한다() throws {
        let box = try Sandbox()
        let url = try box.write(encode(image(text: "회의 자료 Budget", width: 700, height: 200)), "ocr.png")
        // 가상 머신에서는 Vision 모델을 쓰지 못할 수 있다.
        guard let text = TextRecognizer.recognize(url), !text.isEmpty else {
            withKnownIssue("이 환경에서는 글자 인식을 쓸 수 없음") { Issue.record("Vision 결과 없음") }
            return
        }
        #expect(text.contains("회의"))
        #expect(text.contains("Budget"))
    }
}
