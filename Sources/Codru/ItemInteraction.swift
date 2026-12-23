import AppKit
import CodruCore
import SwiftUI

/// 클릭, 드래그, 오른쪽 클릭을 받는 투명한 층.
/// SwiftUI 드래그는 Finder가 "이동"으로 받을 수 있어, 복사만 허용하도록 직접 처리한다.
struct ItemInteraction: NSViewRepresentable {
    let item: Item
    let model: LibraryModel

    func makeNSView(context: Context) -> InteractionView { InteractionView() }
    func updateNSView(_ view: InteractionView, context: Context) {
        view.item = item
        view.model = model
    }

    final class InteractionView: NSView, NSDraggingSource {
        var item: Item?
        weak var model: LibraryModel?
        private var downEvent: NSEvent?

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            downEvent = event
            model?.selection = item?.id
        }

        override func mouseUp(with event: NSEvent) {
            guard downEvent != nil, let item, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
            downEvent = nil
            if event.modifierFlags.contains(.command), item.kind == .link { model?.openLink(item) } else { model?.copy(item) }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start = downEvent, let item, let model else { return }
            let from = start.locationInWindow, to = event.locationInWindow
            guard hypot(from.x - to.x, from.y - to.y) > 4 else { return }
            downEvent = nil
            let dragging = NSDraggingItem(pasteboardWriter: model.pasteboardItem(item, forDrag: true))
            let (image, size) = dragImage(item)
            let point = convert(event.locationInWindow, from: nil)
            dragging.setDraggingFrame(NSRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                             width: size.width, height: size.height), contents: image)
            beginDraggingSession(with: [dragging], event: start, source: self)
        }

        private func dragImage(_ item: Item) -> (NSImage, NSSize) {
            if let image = Thumbnails.shared.cached(item), image.size.width > 0, image.size.height > 0 {
                let scale = min(120 / image.size.width, 90 / image.size.height)
                return (image, NSSize(width: image.size.width * scale, height: image.size.height * scale))
            }
            let label = NSAttributedString(string: String((item.text ?? item.name).prefix(40)), attributes: [
                .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor,
            ])
            let size = label.size()
            return (NSImage(size: size, flipped: false) { label.draw(in: $0); return true }, size)
        }

        func draggingSession(_ session: NSDraggingSession,
                             sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

        override func menu(for event: NSEvent) -> NSMenu? {
            guard let item, let model else { return nil }
            model.selection = item.id
            let menu = NSMenu()
            menu.addItem(ActionItem(L("복사", "Copy"), "\r", []) { model.copy(item) })
            menu.addItem(ActionItem(L("크게 보기", "Preview"), " ", []) { model.preview(item) })
            if item.kind == .link {
                menu.addItem(ActionItem(L("링크 열기", "Open Link"), "o") { model.openLink(item) })
            }
            if item.kind.folder != .text {
                menu.addItem(ActionItem(L("Finder에서 보기", "Show in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([model.store.url(for: item)])
                })
            }
            menu.addItem(.separator())
            menu.addItem(ActionItem(item.pinned ? L("고정 풀기", "Unpin") : L("고정", "Pin"), "p") { model.togglePin(item) })
            if !item.pinned {
                menu.addItem(ActionItem(L("24시간 더 두기", "Keep 24 More Hours"), "e") { model.extend(item) })
            }
            menu.addItem(ActionItem(L("비우기", "Remove"), "\u{8}") { model.delete(item) })
            return menu
        }
    }
}

final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
        target = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:)") }

    @objc private func fire() { run() }
}
