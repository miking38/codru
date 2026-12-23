import AppKit
import CodruCore
import SwiftUI

/// 화면 밖 창에 가짜 데이터를 그려 PNG로 저장한다. 실제 화면은 캡처하지 않는다.
enum DemoRenderer {
    static func render(to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for korean in [true, false] {
            Lang.isKorean = korean
            let settings = DemoData.settings()
            settings.didOnboard = true
            let store = try DemoData.store()
            for item in store.items { Thumbnails.shared.make(item, store.url(for: item)) }

            for dark in [false, true] {
                let suffix = "\(korean ? "ko" : "en")-\(dark ? "dark" : "light")"
                func save(_ name: String, _ view: some View, radius: CGFloat = 14) throws {
                    try snapshot(view, dark: dark, radius: radius).write(to: folder.appendingPathComponent("\(name)-\(suffix).png"))
                }
                func model(_ store: ItemStore) -> LibraryModel {
                    let model = LibraryModel(store: store, settings: settings)
                    model.systemFolder = URL(fileURLWithPath: "/Users/demo/Desktop")
                    return model
                }
                let text = model(store)
                try save("text", LibraryView(model: text))
                let images = model(store)
                images.shelf = .images
                try save("images", LibraryView(model: images))
                let links = model(store)
                links.shelf = .links
                try save("links", LibraryView(model: links))
                let slack = model(store)
                slack.shelf = .slack
                try save("slack", LibraryView(model: slack))
                let files = model(store)
                files.shelf = .files
                files.unreadable = [files.systemFolder]
                try save("files", LibraryView(model: files))
                try save("empty", LibraryView(model: model(try DemoData.store(empty: true))))
                try save("settings", SettingsView(model: text, settings: settings, height: 1300), radius: 10)
                let welcome = model(store)
                welcome.keysAllowed = false
                try save("welcome", OnboardingView(model: welcome, settings: settings, opensAtLogin: true, done: { _ in }), radius: 10)
                try save("toast", ToastView(notice: .saved), radius: 12)
                if !dark {
                    try save("hero", Hero(text: text, links: links, images: images), radius: 0)
                }
            }
        }
    }

    private static func snapshot(_ view: some View, dark: Bool, radius: CGFloat) throws -> Data {
        let host = NSHostingView(rootView: view.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 10, height: 10),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = host
        window.setContentSize(host.fittingSize)
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        let bounds = host.bounds
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * 2), pixelsHigh: Int(bounds.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            throw CocoaError(.fileWriteUnknown)
        }
        rep.size = bounds.size
        host.cacheDisplay(in: bounds, to: rep)
        window.close()
        guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    /// README 맨 위 이미지
    private struct Hero: View {
        let text: LibraryModel
        let links: LibraryModel
        let images: LibraryModel

        var body: some View {
            HStack(spacing: 36) {
                panel(text)
                panel(links)
                panel(images)
            }
            .padding(.horizontal, 60).padding(.vertical, 48)
            .background(Color(red: 0.80, green: 0.88, blue: 0.84))
        }

        private func panel(_ model: LibraryModel) -> some View {
            LibraryView(model: model)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.inside).shadow(color: .black.opacity(0.28), radius: 18, y: 10))
        }
    }
}
