import Foundation
import Testing
import UniformTypeIdentifiers
@testable import CodruCore

@Suite struct ScannerTests {
    let box: Sandbox
    /// 방금 만든 파일의 생성일보다 앞선 시각
    let start = Date().addingTimeInterval(-1)

    init() throws { box = try Sandbox() }

    func scanner(all: Bool = false) throws -> FolderScanner {
        let scanner = FolderScanner(folder: box.desktop, acceptsAll: all, since: start)
        try scanner.takeBaseline()
        return scanner
    }

    /// 두 번 훑어 쓰기가 멈췄는지까지 확인한 결과
    func settled(_ scanner: FolderScanner, from now: Date = Date()) throws -> [String] {
        let first = try scanner.scan(now: now)
        #expect(first.isEmpty)
        return try scanner.scan(now: now.addingTimeInterval(1)).map(\.lastPathComponent)
    }

    @Test func 기존_캡처는_건드리지_않는다() throws {
        let old = try box.write(png(), "스크린샷 2026-01-01 오전 9.00.00.png", capture: true)
        let scanner = try scanner()
        #expect(try settled(scanner).isEmpty)
        // 이름을 바꿔도 기존 파일이다.
        try FileManager.default.moveItem(at: old, to: box.desktop.appendingPathComponent("Screenshot 2.png"))
        #expect(try settled(scanner).isEmpty)
    }

    @Test func 예전에_만든_캡처를_폴더로_옮겨와도_무시한다() throws {
        let scanner = try scanner()
        let url = try box.write(png(), "Screenshot 2020-01-01.png", capture: true)
        try FileManager.default.setAttributes([.creationDate: start.addingTimeInterval(-86400)], ofItemAtPath: url.path)
        #expect(try settled(scanner).isEmpty)
    }

    @Test func 메타데이터로_찾고_없으면_이름으로_찾는다() throws {
        let scanner = try scanner()
        _ = try box.write(png(1), "이름을 바꾼 캡처.png", capture: true)
        _ = try box.write(png(2), "스크린샷 2026-07-01 오후 3.00.00.png".decomposedStringWithCanonicalMapping)
        _ = try box.write(png(3), "Screenshot 2026-07-01 at 3.00.00 PM.png")
        _ = try box.write(png(4), "cat.png")
        _ = try box.write(png(5), "Screenshots of cats.png")
        _ = try box.write(Data("x".utf8), "Screenshot 2026.txt")
        #expect(try settled(scanner).count == 3)
    }

    @Test func 여러_모니터와_모든_형식을_가져온다() throws {
        let scanner = try scanner()
        for name in ["Screenshot 1.png", "Screenshot 1 (2).png", "Screenshot 1 (3).png"] {
            _ = try box.write(png(), name, capture: true)
        }
        _ = try box.write(encode(image(), .jpeg), "Screenshot 2.jpg", capture: true)
        _ = try box.write(encode(image(), .heic), "Screenshot 3.heic", capture: true)
        _ = try box.write(movie(), "Screen Recording 4.mov")
        #expect(try settled(scanner).count == 6)
        #expect(try settled(scanner, from: Date().addingTimeInterval(5)).isEmpty)
    }

    @Test func 쓰는_중인_파일은_끝날_때까지_기다린다() throws {
        let scanner = try scanner()
        let full = png()
        let url = try box.write(full.prefix(full.count / 2), "Screenshot 1.png", capture: true)
        let now = Date()
        #expect(try scanner.scan(now: now).isEmpty)
        // 크기가 멈췄어도 형식이 끝나지 않았으면 가져오지 않는다.
        #expect(try scanner.scan(now: now.addingTimeInterval(5)).isEmpty)
        #expect(scanner.hasPending)

        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: full.suffix(from: full.count / 2))
        try handle.close()
        #expect(try scanner.scan(now: now.addingTimeInterval(6)).isEmpty)
        #expect(try scanner.scan(now: now.addingTimeInterval(7)).count == 1)
        #expect(!scanner.hasPending)
    }

    @Test func 끝나지_않은_녹화와_HEIC를_구분한다() throws {
        #expect(CaptureFiles.isComplete(try box.write(movie(), "a.mov")))
        #expect(!CaptureFiles.isComplete(try box.write(movie(complete: false), "b.mov")))
        #expect(!CaptureFiles.isComplete(try box.write(movie().dropLast(10), "c.mov")))
        let heic = encode(image(), .heic)
        #expect(CaptureFiles.isComplete(try box.write(heic, "a.heic")))
        #expect(!CaptureFiles.isComplete(try box.write(heic.dropLast(20), "b.heic")))
        let jpg = encode(image(), .jpeg)
        #expect(CaptureFiles.isComplete(try box.write(jpg, "a.jpg")))
        #expect(!CaptureFiles.isComplete(try box.write(jpg.dropLast(20), "b.jpg")))
    }

    @Test func 추가한_폴더는_이름과_상관없이_새_이미지를_가져온다() throws {
        let scanner = try scanner(all: true)
        _ = try box.write(png(), "SCR-abc.png")
        _ = try box.write(Data("x".utf8), "memo.txt")
        #expect(try settled(scanner) == ["SCR-abc.png"])
    }

    @Test func 보관함에서_꺼낸_파일은_다시_가져가지_않는다() throws {
        let store = try box.store()
        let scanner = try scanner(all: true)
        let original = try box.write(png(), "Screenshot 1.png", capture: true)
        let item = try store.importCapture(original, kind: .screenshot, removeOriginal: true)
        try FileManager.default.copyItem(at: store.url(for: item), to: original)
        #expect(try settled(scanner).isEmpty)
    }

    @Test func 폴더를_읽지_못하면_오류를_알리고_나중에_기준선을_만든다() throws {
        let folder = box.base.appendingPathComponent("later")
        let scanner = FolderScanner(folder: folder, since: start)
        #expect(throws: (any Error).self) { try scanner.scan(now: Date()) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png().write(to: folder.appendingPathComponent("Screenshot 1.png"))
        #expect(try settled(scanner).isEmpty)
        try png().write(to: folder.appendingPathComponent("Screenshot 2.png"))
        #expect(try settled(scanner) == ["Screenshot 2.png"])
    }

    @Test func 저장_위치가_바뀐_직후의_캡처를_놓치지_않는다() throws {
        let old = try box.write(png(1), "Screenshot 1.png", capture: true)
        try FileManager.default.setAttributes([.creationDate: start.addingTimeInterval(-60)], ofItemAtPath: old.path)
        _ = try box.write(png(2), "Screenshot 2.png", capture: true)
        let scanner = FolderScanner(folder: box.desktop, since: start)
        scanner.startWithoutBaseline()
        #expect(try settled(scanner) == ["Screenshot 2.png"])
    }

    @Test func 가져오다_바뀐_파일은_다시_시도할_수_있다() throws {
        let scanner = try scanner()
        let url = try box.write(png(), "Screenshot 1.png", capture: true)
        #expect(try settled(scanner).count == 1)
        scanner.retry(url)
        #expect(try settled(scanner, from: Date().addingTimeInterval(5)).count == 1)
    }
}
