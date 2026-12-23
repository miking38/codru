import Foundation
import Testing
@testable import CodruCore

@Suite struct StoreTests {
    let box: Sandbox
    init() throws { box = try Sandbox() }

    // MARK: 보관 기간과 만료

    @Test func 종류별_기본_보관_기간() throws {
        let store = try box.store()
        let text = try store.addText("a", now: t0)
        let shot = try store.importCapture(try box.write(png(), "s 1.png"), kind: .screenshot, removeOriginal: false, now: t0)
        let movie = try store.importCapture(try box.write(movie(), "r 1.mov"), kind: .recording, removeOriginal: false, now: t0)
        #expect(text.expiresAt == t0 + 24 * hour)
        #expect(shot.expiresAt == t0 + 48 * hour)
        #expect(movie.expiresAt == t0 + 24 * hour)
        store.retention = Retention(copy: hour)
        #expect(try store.addText("b", now: t0).expiresAt == t0 + hour)
    }

    @Test func 만료되면_텍스트는_삭제하고_이미지는_휴지통으로() throws {
        let store = try box.store()
        let text = try store.addText("비밀 아님", now: t0)
        let picture = try #require(try store.addImage(png(), ext: "png", source: .copy, now: t0))
        #expect(store.sweep(now: t0 + 24 * hour - 1).isEmpty)
        #expect(store.sweep(now: t0 + 24 * hour).count == 2)
        #expect(store.items.isEmpty)
        #expect(!exists(store.url(for: text)))
        #expect(!exists(store.url(for: picture).deletingLastPathComponent()))
        #expect(box.trashed.count == 1)
        #expect(box.trashed[0].hasSuffix(".png"))
    }

    @Test func 고정하면_만료되지_않고_풀면_기간을_새로_준다() throws {
        let store = try box.store()
        let item = try store.addText("a", now: t0)
        try store.setPinned(item.id, true, now: t0)
        #expect(store.sweep(now: t0 + 1000 * hour).isEmpty)
        try store.setPinned(item.id, false, now: t0 + 1000 * hour)
        #expect(store.sweep(now: t0 + 1000 * hour).isEmpty)
        #expect(store.sweep(now: t0 + 1024 * hour).count == 1)
    }

    @Test func 연장() throws {
        let store = try box.store()
        let item = try store.addText("a", now: t0)
        try store.extend(item.id, by: 24 * hour, now: t0 + hour)
        #expect(store.items[0].expiresAt == t0 + 48 * hour)
    }

    @Test func 재실행하면_꺼진_사이_만료된_것을_비운다() throws {
        do {
            let store = try box.store()
            _ = try store.addText("old", now: t0)
            let keep = try store.addText("pin", now: t0)
            try store.setPinned(keep.id, true)
            _ = try store.addImage(png(), ext: "png", source: .captureClipboard, now: t0)
        }
        let reopened = try box.store()
        #expect(reopened.items.count == 3)
        #expect(reopened.sweep(now: t0 + 30 * hour).map(\.text) == ["old"])
        #expect(reopened.sweep(now: t0 + 60 * hour).map(\.kind) == [.screenshot])
        #expect(try box.store().items.map(\.text) == ["pin"])
    }

    @Test func 휴지통으로_못_보내면_남겨두고_다시_시도한다() throws {
        struct Failure: Error {}
        let store = try ItemStore(root: box.root, trash: { _ in throw Failure() })
        let item = try #require(try store.addImage(png(), ext: "png", source: .copy, now: t0))
        #expect(store.sweep(now: t0 + 30 * hour).isEmpty)
        #expect(store.items.count == 1)
        #expect(exists(store.url(for: item)))
        #expect(try box.store().sweep(now: t0 + 30 * hour).count == 1)
    }

    // MARK: 원본 보존

    @Test func 옮기기는_검증한_뒤_원본을_지운다() throws {
        let store = try box.store()
        let original = try box.write(png(), "Screenshot 1.png")
        let item = try store.importCapture(original, kind: .screenshot, removeOriginal: true)
        #expect(!exists(original))
        #expect(try Data(contentsOf: store.url(for: item)) == png())
        #expect(item.pixelWidth == 240)
    }

    @Test func 두기는_원본을_남긴다() throws {
        let original = try box.write(png(), "Screenshot 1.png")
        _ = try box.store().importCapture(original, kind: .screenshot, removeOriginal: false)
        #expect(exists(original))
    }

    @Test func 복사에_실패하면_원본을_남긴다() throws {
        struct Failure: Error {}
        let original = try box.write(png(), "Screenshot 1.png")
        let store = try box.store(copyFile: { _, _ in throw Failure() })
        #expect(throws: Failure.self) { try store.importCapture(original, kind: .screenshot, removeOriginal: true) }
        #expect(exists(original))
        #expect(store.items.isEmpty)
    }

    @Test func 사본이_다르면_원본을_남긴다() throws {
        let original = try box.write(png(), "Screenshot 1.png")
        let store = try box.store(copyFile: { try Data(contentsOf: $0).dropLast(5).write(to: $1) })
        #expect(throws: StoreError.copyMismatch) {
            try store.importCapture(original, kind: .screenshot, removeOriginal: true)
        }
        #expect(try Data(contentsOf: original) == png())
        #expect(store.items.isEmpty)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: box.root.appendingPathComponent(".incoming").path)
        #expect(leftovers.isEmpty)
    }

    @Test func 복사하는_사이_원본이_바뀌면_남긴다() throws {
        let original = try box.write(png(), "Screenshot 1.png")
        let store = try box.store(copyFile: {
            try FileManager.default.copyItem(at: $0, to: $1)
            let handle = try FileHandle(forWritingTo: $0)
            try handle.seekToEnd()
            try handle.write(contentsOf: Data("more".utf8))
            try handle.close()
        })
        #expect(throws: (any Error).self) { try store.importCapture(original, kind: .screenshot, removeOriginal: true) }
        #expect(exists(original))
    }

    @Test func 원본을_지울_수_없으면_챙기고_알린다() throws {
        let original = try box.write(png(), "Screenshot 1.png")
        let store = try box.store()
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: box.desktop.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: box.desktop.path) }
        var kept = false
        try store.importCapture(original, kind: .screenshot, removeOriginal: true) { kept = true }
        #expect(kept)
        #expect(exists(original))
        #expect(store.items.count == 1)
    }

    @Test func 저장_폴더에_쓸_수_없으면_원본을_남긴다() throws {
        let original = try box.write(png(), "Screenshot 1.png")
        let store = try box.store()
        let images = box.root.appendingPathComponent("Images").path
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: images)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: images) }
        #expect(throws: (any Error).self) { try store.importCapture(original, kind: .screenshot, removeOriginal: true) }
        #expect(exists(original))
        #expect(store.items.isEmpty)
    }

    // MARK: 중복

    @Test func 같은_내용을_다시_복사하면_하나만_남기고_위로_올린다() throws {
        let store = try box.store()
        let first = try store.addText("a", now: t0)
        try store.addText("b", now: t0 + 1)
        let again = try store.addText("a", now: t0 + hour)
        #expect(again.id == first.id)
        #expect(store.items.map(\.text) == ["a", "b"])
        #expect(again.expiresAt == t0 + 25 * hour)
    }

    @Test func 같은_캡처가_두_경로로_오면_하나만() throws {
        let picture = image(3)
        let store = try box.store()
        // 클립보드가 먼저 오면 파일 쪽으로 합친다.
        let clip = try #require(try store.addImage(encode(picture, .jpeg), ext: "jpg", source: .captureClipboard, now: t0))
        try store.setPinned(clip.id, true)
        let file = try store.importCapture(try box.write(encode(picture), "Screenshot 1.png"), kind: .screenshot, removeOriginal: true, now: t0 + 5)
        #expect(store.items.map(\.id) == [file.id])
        #expect(store.items[0].pinned)
        // 파일이 먼저 오면 클립보드 쪽을 건너뛴다.
        #expect(try store.addImage(encode(picture, .tiff), ext: "tiff", source: .captureClipboard, now: t0 + 6) == nil)
        #expect(store.items.count == 1)
        // 한참 뒤의 같은 화면은 새 캡처다.
        #expect(try store.addImage(encode(picture), ext: "png", source: .captureClipboard, now: t0 + 60) != nil)
    }

    @Test func 복사로_먼저_챙긴_캡처도_파일과_합친다() throws {
        let picture = image(4)
        let store = try box.store()
        try store.addImage(encode(picture, .jpeg), ext: "jpg", source: .copy, now: t0)
        let file = try store.importCapture(try box.write(encode(picture), "Screenshot 1.png"), kind: .screenshot, removeOriginal: true, now: t0 + 2)
        #expect(store.items.map(\.id) == [file.id])
        #expect(try store.addImage(encode(picture), ext: "png", source: .copy, now: t0 + 3) == nil)
    }

    @Test func 다른_캡처와_여러_모니터는_합치지_않는다() throws {
        let store = try box.store()
        _ = try store.addImage(png(1), ext: "png", source: .captureClipboard, now: t0)
        for name in ["Screenshot 1.png", "Screenshot 1 (2).png"] {
            _ = try store.importCapture(try box.write(png(2), name), kind: .screenshot, removeOriginal: true, now: t0)
        }
        #expect(store.items.count == 3)
    }

    // MARK: 저장 구조

    @Test func 종류별로_폴더를_나누고_본인만_읽게_한다() throws {
        let store = try box.store()
        let text = try store.addText("https://example.com", kind: .link)
        let picture = try #require(try store.addImage(png(), ext: "png", source: .copy))
        let file = try store.addFile(try box.write(Data("pdf".utf8), "a.pdf"), kind: .file, from: .copy)
        #expect(store.url(for: text).path.contains("/Text/"))
        #expect(store.url(for: picture).path.contains("/Images/"))
        #expect(store.url(for: file).path.contains("/Files/"))
        func mode(_ url: URL) throws -> Int {
            try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
        }
        #expect(try mode(box.root) == 0o700)
        #expect(try mode(box.root.appendingPathComponent("index.json")) == 0o600)
        #expect(try mode(store.url(for: text)) == 0o600)
        #expect(try mode(store.url(for: file)) == 0o600)
        let index = try String(contentsOf: box.root.appendingPathComponent("index.json"), encoding: .utf8)
        #expect(!index.contains("example.com"))
    }

    @Test func 목록이_깨져도_항목을_되살린다() throws {
        let ids: Set<UUID>
        do {
            let store = try box.store()
            _ = try store.addText("https://example.com", kind: .link)
            _ = try store.addImage(png(), ext: "png", source: .copy)
            _ = try store.importCapture(try box.write(movie(), "Screen Recording 1.mov"), kind: .recording, removeOriginal: true)
            ids = Set(store.items.map(\.id))
        }
        try Data("{broken".utf8).write(to: box.root.appendingPathComponent("index.json"))
        let reopened = try box.store()
        #expect(Set(reopened.items.map(\.id)) == ids)
        #expect(Set(reopened.items.map(\.kind)) == [.link, .image, .recording])
        #expect(reopened.items.allSatisfy { !$0.isExpired(at: Date()) })
        #expect(reopened.items.first { $0.kind == .link }?.text == "https://example.com")
    }

    @Test func 링크는_탭은_따로지만_예전_저장_위치에서_그대로_열린다() throws {
        let item = try box.store().addText("https://example.com", kind: .link)
        #expect(item.kind.shelf == .links)
        #expect(exists(box.root.appendingPathComponent("Text/\(item.id.uuidString)/text.txt")))
        let reopened = try box.store()
        #expect(reopened.items.map(\.id) == [item.id])
        #expect(reopened.items[0].text == "https://example.com")
    }

    @Test func 문장은_텍스트에_두고_주소는_링크와_Slack에_모은다() throws {
        let store = try box.store()
        try store.addCopied("일정 https://example.com/a 공지 https://team.slack.com/archives/C1", now: t0)
        #expect(Set(store.items.map(\.shelf)) == [.text, .links, .slack])
        #expect(store.items.count == 3)
    }

    @Test func 많이_복사한_링크가_위로_온다() throws {
        let store = try box.store()
        try store.addCopied("https://example.com/often", now: t0)
        try store.addCopied("참고: https://example.com/often", now: t0 + 1)
        try store.addCopied("https://example.com/new", now: t0 + 2)
        try store.addCopied("https://example.com/again", now: t0 + 3)
        let again = try #require(store.items.first { $0.text == "https://example.com/again" })
        try store.recordCopy(again.id)
        try store.recordCopy(again.id)
        func order(_ store: ItemStore) -> [String?] { store.items.filter { $0.shelf == .links }.sorted(by: Item.byCopies).map(\.text) }
        let expected = ["https://example.com/again", "https://example.com/often", "https://example.com/new"]
        #expect(order(store) == expected)
        #expect(order(try box.store()) == expected)   // 다시 켜도 횟수가 남는다
    }

    @Test func 예전에_챙긴_글의_주소는_한_번만_모은다() throws {
        let store = try box.store()
        let old = try store.addText("예전 글 https://example.com/old", now: t0)
        try store.collectLinksFromOlderTexts()
        let link = try #require(store.items.first { $0.kind == .link })
        #expect(link.expiresAt == old.expiresAt)
        #expect(link.timesCopied == 1)
        store.remove(link.id)
        let reopened = try box.store()
        try reopened.collectLinksFromOlderTexts()
        #expect(reopened.items.map(\.id) == [old.id])
    }

    @Test func 파일이_사라진_항목은_목록에서_뺀다() throws {
        let store = try box.store()
        let item = try store.addText("a")
        try FileManager.default.removeItem(at: store.url(for: item))
        #expect(try box.store().items.isEmpty)
    }

    @Test func 전체_비우기() throws {
        let store = try box.store()
        let pinned = try store.addText("a")
        try store.setPinned(pinned.id, true)
        _ = try store.addImage(png(), ext: "png", source: .copy)
        #expect(store.removeAll().count == 2)
        #expect(store.items.isEmpty)
        #expect(box.trashed.count == 1)
    }

    @Test func 검색은_본문과_이미지_속_글자를_본다() throws {
        let store = try box.store()
        let text = try store.addText("Weekly 회의 메모")
        let picture = try #require(try store.addImage(png(), ext: "png", source: .copy))
        try store.setRecognizedText(picture.id, "영수증 합계 12,000원")
        #expect(store.items.filter { $0.matches("weekly 메모") }.map(\.id) == [text.id])
        #expect(store.items.filter { $0.matches("영수증".decomposedStringWithCanonicalMapping) }.map(\.id) == [picture.id])
        #expect(store.items.filter { $0.matches("  ") }.count == 2)
        #expect(!store.items[0].matches("없는말"))
    }
}
