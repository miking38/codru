import AppKit
import CodruCore
import SwiftUI

final class LibraryModel: ObservableObject {
    static let columns = 3

    let store: ItemStore
    let settings: AppSettings

    @Published private(set) var items: [Item] = []
    @Published var shelf: Shelf = .text { didSet { if shelf != oldValue { filter = nil; site = nil; selectFirst() } } }
    @Published var filter: ItemKind? { didSet { if filter != oldValue { selectFirst() } } }
    /// 링크 탭에서 고른 사이트
    @Published var site: String? { didSet { if site != oldValue { selectFirst() } } }
    @Published var query = "" { didSet { if query != oldValue { searchChanged() } } }
    @Published var selection: UUID?
    @Published var now = Date()
    @Published var searchFocused = false

    // 상태 표시
    @Published var keysAllowed = true
    @Published var pasteboardDenied = false
    @Published var systemFolder = CaptureCoordinator.currentSystemFolder()
    @Published var unreadable: Set<URL> = []
    @Published var shortcutTaken = false
    @Published var shortcutUsedBySystem = false

    var notify: (Notice) -> Void = { _ in }
    var close: () -> Void = {}
    var preview: (Item?) -> Void = { _ in }
    var openSettings: () -> Void = {}
    /// 화면 이미지를 만들 때 쓰는 고정 상태
    var isPreviewing = false

    init(store: ItemStore, settings: AppSettings) {
        self.store = store
        self.settings = settings
        reload()
        selectFirst()
    }

    func reload() {
        now = Date()
        items = store.items
        if !shelves.contains(shelf) { shelf = shelf == .slack ? .links : .text }
        // 고른 종류나 사이트의 마지막 항목이 비워지면 전체를 보여준다.
        if let filter, !filters.contains(filter) { self.filter = nil }
        if let site, !sites.contains(site) { self.site = nil }
        if selection == nil || !visible.contains(where: { $0.id == selection }) { selectFirst() }
    }

    // MARK: 보이는 항목

    /// Slack과 파일 탭은 항목이 있을 때만 보여준다.
    var shelves: [Shelf] {
        let present = Set(items.map(\.shelf))
        return Shelf.allCases.filter { ![.slack, .files].contains($0) || present.contains($0) }
    }

    func count(_ shelf: Shelf) -> Int { items.lazy.filter { $0.shelf == shelf && $0.matches(self.query) }.count }

    /// 이미지 탭에 있는 종류만 필터로 보여준다.
    var filters: [ItemKind] {
        let present = Set(items.filter { $0.shelf == shelf }.map(\.kind))
        return ItemKind.allCases.filter(present.contains)
    }

    /// 지금 탭에 있는 사이트. 많이 챙긴 순서
    var sites: [String] {
        let counts = Dictionary(items.filter { $0.shelf == shelf }.compactMap { $0.link?.site }.map { ($0, 1) }, uniquingKeysWith: +)
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    var visible: [Item] {
        var matching = items.filter {
            $0.shelf == shelf && (filter == nil || $0.kind == filter)
                && (site == nil || $0.link?.site == site) && $0.matches(query)
        }
        if [.links, .slack].contains(shelf) { matching.sort(by: Item.byCopies) }
        return matching.filter(\.pinned) + matching.filter { !$0.pinned }
    }

    var selected: Item? { visible.first { $0.id == selection } }

    func selectFirst() { selection = visible.first?.id }

    private func searchChanged() {
        // 지금 탭에 결과가 없으면 결과가 있는 탭으로 옮긴다.
        if !query.isEmpty, visible.isEmpty, let other = shelves.first(where: { count($0) > 0 }) { shelf = other }
        selectFirst()
    }

    func willOpen() {
        query = ""
        filter = nil
        site = nil
        searchFocused = false
        reload()
        selectFirst()
    }

    // MARK: 동작

    func copy(_ item: Item) {
        let board = NSPasteboard.general
        board.clearContents()
        guard board.writeObjects([pasteboardItem(item)]) else { return notify(.failed) }
        try? store.recordCopy(item.id)
        close()
        notify(.copied)
    }

    /// 다시 복사와 드래그가 함께 쓰는 내용
    func pasteboardItem(_ item: Item, forDrag: Bool = false) -> NSPasteboardItem {
        let entry = NSPasteboardItem()
        if !forDrag { entry.setString("", forType: PasteboardReader.ownType) }
        if let text = item.text {
            entry.setString(text, forType: .string)
            if let link = item.link { entry.setString(link.url.absoluteString, forType: .URL) }
            return entry
        }
        let url = store.url(for: item)
        entry.setString(url.absoluteString, forType: .fileURL)
        if item.kind.isStillImage, !forDrag {
            let data = url.pathExtension.lowercased() == "png" ? try? Data(contentsOf: url) : ImageTools.pngData(from: url)
            if let data { entry.setData(data, forType: .png) }
        }
        return entry
    }

    func openLink(_ item: Item) {
        guard let link = item.link else { return }
        close()
        NSWorkspace.shared.open(link.url)
    }

    func togglePin(_ item: Item) { attempt { try store.setPinned(item.id, !item.pinned) } }
    func extend(_ item: Item) { attempt { try store.extend(item.id) } }

    func delete(_ item: Item) {
        let index = visible.firstIndex { $0.id == item.id } ?? 0
        guard store.remove(item.id) else { return notify(.failed) }
        reload()
        let left = visible
        selection = left.isEmpty ? nil : left[min(index, left.count - 1)].id
    }

    private func attempt(_ body: () throws -> Void) {
        do { try body() } catch { notify(.failed) }
        reload()
    }

    // MARK: 키보드

    func move(_ offset: Int) {
        let list = visible
        guard !list.isEmpty else { return }
        let current = list.firstIndex { $0.id == selection } ?? 0
        let next = current + offset
        guard list.indices.contains(next) else { return }
        selection = list[next].id
        if isPreviewing { preview(list[next]) }
    }

    func switchShelf(_ offset: Int) {
        let all = shelves
        guard let index = all.firstIndex(of: shelf) else { return }
        shelf = all[(index + offset + all.count) % all.count]
    }

    /// 처리했으면 true
    func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if let editor = event.window?.firstResponder as? NSTextView, editor.hasMarkedText() { return false }

        let digit = KeyCombo.digit(for: event.keyCode)
        if flags == .command, let digit {
            if shelves.indices.contains(digit - 1) { shelf = shelves[digit - 1] }
            return true
        }
        // 검색어를 쓰는 중이 아니면 숫자로 위에서부터 그 순서의 항목을 복사한다.
        if flags.isEmpty, let digit, !searchFocused {
            let list = visible
            if list.indices.contains(digit - 1) { copy(list[digit - 1]) }
            return true
        }

        if flags == .command {
            // 한글 자판에서도 동작하도록 키 위치로 본다.
            switch event.keyCode {
            case 31: if let selected { openLink(selected) }
            case 3: searchFocused = true
            case 35: if let selected { togglePin(selected) }
            case 14: if let selected { extend(selected) }
            case 51: if let selected { delete(selected) }
            case 43: openSettings()
            default: return false
            }
            return true
        }
        guard flags.isEmpty || flags == .shift else { return false }
        let grid = shelf == .images
        switch event.keyCode {
        case 53:
            if isPreviewing { preview(nil) }
            else if !query.isEmpty { query = "" }
            else if searchFocused { searchFocused = false }
            else { close() }
        case 36, 76: if let selected { copy(selected) }
        case 48: switchShelf(flags == .shift ? -1 : 1)
        case 125:
            if searchFocused { searchFocused = false } else { move(grid ? Self.columns : 1) }
        case 126: move(grid ? -Self.columns : -1)
        case 123, 124:
            guard grid, !searchFocused else { return false }
            move(event.keyCode == 124 ? 1 : -1)
        case 49:
            guard !searchFocused else { return false }
            preview(isPreviewing ? nil : selected)
        default: return false
        }
        return true
    }
}
