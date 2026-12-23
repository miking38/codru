import AppKit
import CodruCore
import Quartz
import SwiftUI

/// 다른 앱을 비활성화하지 않고 키 입력을 받는 창
class KeyPanel: NSPanel {
    var allowsKey = true
    override var canBecomeKey: Bool { allowsKey }

    init(size: CGSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    func setContent(_ view: some View, cornerRadius: CGFloat) {
        let host = NSHostingView(rootView: view.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
        host.sizingOptions = []
        contentView = host
    }
}

final class LibraryPanel: NSObject, NSWindowDelegate {
    private let model: LibraryModel
    private let panel = KeyPanel(size: LibraryView.size)
    private let previewer: PreviewPanel
    private var monitor: Any?
    private var ticker: Timer?
    private var closedAt = Date.distantPast

    init(model: LibraryModel) {
        self.model = model
        previewer = PreviewPanel(store: model.store)
        super.init()
        panel.setContent(LibraryView(model: model), cornerRadius: 14)
        panel.delegate = self
        panel.title = appName
        model.close = { [weak self] in self?.close() }
        model.preview = { [weak self] in self?.preview($0) }
    }

    /// 메뉴바 아이콘을 다시 눌러 닫는 경우, 창이 먼저 닫힌 뒤 바로 다시 열리지 않게 한다.
    func toggle(below anchor: NSRect?) {
        if panel.isVisible { close() }
        else if Date().timeIntervalSince(closedAt) > 0.25 { open(below: anchor) }
    }

    func open(below anchor: NSRect?) {
        model.willOpen()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.intersects(anchor ?? NSRect(origin: mouse, size: CGSize(width: 1, height: 1))) }
            ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let size = LibraryView.size
        let x = min(max((anchor?.midX ?? area.maxX) - size.width / 2, area.minX + 8), area.maxX - size.width - 8)
        panel.setFrame(NSRect(x: x, y: area.maxY - size.height - 6, width: size.width, height: size.height), display: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(nil)
        monitor = monitor ?? NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === panel else { return event }
            return model.handle(event) ? nil : event
        }
        ticker = ticker ?? Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.model.now = Date() }
    }

    func close() {
        guard panel.isVisible else { return }
        preview(nil)
        panel.orderOut(nil)
        closedAt = Date()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        ticker?.invalidate()
        ticker = nil
    }

    func windowDidResignKey(_ notification: Notification) { close() }

    private func preview(_ item: Item?) {
        model.isPreviewing = item != nil
        if let item { previewer.show(item, on: panel.screen) } else { previewer.hide() }
    }
}

/// 스페이스바로 크게 보기. 키 입력은 보관함 창이 계속 받는다.
final class PreviewPanel {
    private let store: ItemStore
    private let panel = KeyPanel(size: CGSize(width: 720, height: 520))
    private var quickLook: QLPreviewView?

    init(store: ItemStore) {
        self.store = store
        panel.allowsKey = false
        panel.isOpaque = true
        panel.backgroundColor = .windowBackgroundColor
    }

    func show(_ item: Item, on screen: NSScreen?) {
        guard let area = (screen ?? NSScreen.main)?.visibleFrame else { return }
        clear()
        var size = CGSize(width: min(720, area.width * 0.6), height: min(520, area.height * 0.7))
        if let width = item.pixelWidth, let height = item.pixelHeight, width > 0, height > 0 {
            let fit = min(area.width * 0.7 / CGFloat(width), area.height * 0.8 / CGFloat(height), 1)
            size = CGSize(width: max(240, CGFloat(width) * fit), height: max(180, CGFloat(height) * fit))
        }
        let frame = NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height)
        panel.setFrame(frame.integral, display: false)

        if let text = item.text {
            let scroll = NSTextView.scrollableTextView()
            if let view = scroll.documentView as? NSTextView {
                view.string = text
                view.isEditable = false
                view.font = .systemFont(ofSize: 15)
                view.textContainerInset = NSSize(width: 18, height: 18)
            }
            panel.contentView = scroll
        } else if let view = QLPreviewView(frame: NSRect(origin: .zero, size: size), style: .normal) {
            view.shouldCloseWithWindow = false
            view.autostarts = true
            view.previewItem = store.url(for: item) as NSURL
            quickLook = view
            panel.contentView = view
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
        clear()
    }

    private func clear() {
        quickLook?.close()
        quickLook = nil
        panel.contentView = NSView()
    }
}

/// 화면 구석에 1초 동안 나타나는 알림
final class Toast {
    private var panel: KeyPanel?
    private var hide: DispatchWorkItem?

    func show(_ notice: Notice) {
        hide?.cancel()
        panel?.orderOut(nil)
        let mouse = NSEvent.mouseLocation
        guard let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame else { return }
        let size = NSHostingView(rootView: ToastView(notice: notice)).fittingSize
        let panel = KeyPanel(size: size)
        panel.allowsKey = false
        panel.ignoresMouseEvents = true
        panel.sharingType = .none
        panel.setContent(ToastView(notice: notice), cornerRadius: 12)
        panel.setFrame(NSRect(x: area.maxX - size.width - 16, y: area.minY + 16, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        self.panel = panel

        let hide = DispatchWorkItem { [weak self, weak panel] in
            guard let panel else { return }
            NSAnimationContext.runAnimationGroup({
                $0.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.2
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
                if self?.panel === panel { self?.panel = nil }
            })
        }
        self.hide = hide
        // 읽을 거리가 긴 실패 안내만 조금 더 보여준다.
        DispatchQueue.main.asyncAfter(deadline: .now() + (notice.isSuccess ? 1 : 2.5), execute: hide)
    }
}

struct ToastView: View {
    let notice: Notice

    var body: some View {
        HStack(spacing: 9) {
            if notice.isSuccess {
                Handle()
                    .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 18, height: 9)
            } else {
                Image(systemName: "exclamationmark.circle.fill")
            }
            Text(notice.text).fontWeight(.semibold)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 40)
        .background(Theme.front)
        .fixedSize()
    }
}
