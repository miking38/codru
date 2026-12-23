import CodruCore
import SwiftUI

struct LibraryView: View {
    static let size = CGSize(width: 420, height: 580)

    @ObservedObject var model: LibraryModel
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            StatusBanner(model: model)
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            drawerFront
        }
        .background(Theme.inside)
        .foregroundStyle(Theme.ink)
        .frame(width: Self.size.width, height: Self.size.height)
        .onChange(of: model.searchFocused) { _, value in searching = value }
        .onChange(of: searching) { _, value in if model.searchFocused != value { model.searchFocused = value } }
    }

    // MARK: 위쪽

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.faint)
                TextField("", text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .accessibilityLabel(L("찾기", "Search"))
                    .background(alignment: .leading) {
                        if model.query.isEmpty { Text(L("찾기", "Search")).foregroundStyle(Theme.faint).accessibilityHidden(true) }
                    }
                if model.query.isEmpty {
                    Text("⌘F").font(.caption).foregroundStyle(Theme.faint)
                } else {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.faint)
                        .accessibilityLabel(L("검색어 지우기", "Clear search"))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(searching ? Theme.accent : Theme.line, lineWidth: searching ? 1.5 : 1))

            HStack(spacing: 4) {
                ForEach(model.shelves, id: \.self) { shelf in
                    TabButton(title: shelf.title, count: model.count(shelf), isOn: model.shelf == shelf) {
                        model.shelf = shelf
                    }
                }
            }
            if model.shelf == .images, model.filters.count > 1 { filterBar }
            if [.links, .slack].contains(model.shelf), model.sites.count > 1 { siteBar }
        }
        .padding([.horizontal, .top], 12)
        .padding(.bottom, 8)
    }

    private var filterBar: some View {
        HStack(spacing: 5) {
            FilterChip(title: L("전체", "All"), isOn: model.filter == nil) { model.filter = nil }
            ForEach(model.filters, id: \.self) { kind in
                FilterChip(title: kind.title, isOn: model.filter == kind) { model.filter = kind }
            }
        }
    }

    private var siteBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                FilterChip(title: L("전체", "All"), isOn: model.site == nil) { model.site = nil }
                ForEach(model.sites, id: \.self) { site in
                    FilterChip(title: model.shelf == .slack ? SlackText.workspace(site) : site, isOn: model.site == site) { model.site = site }
                }
            }
        }
    }

    // MARK: 가운데

    @ViewBuilder private var content: some View {
        let items = model.visible
        let numbers = model.searchFocused ? [:] : Dictionary(uniqueKeysWithValues: zip(items.prefix(9).map(\.id), 1...))
        if items.isEmpty {
            EmptyShelf(searching: !model.query.isEmpty, shelf: model.shelf, everyCopy: model.settings.savesEveryCopy)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    if model.shelf == .images {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: LibraryModel.columns),
                                  spacing: 10) {
                            ForEach(items) { ImageTile(item: $0, number: numbers[$0.id], model: model).id($0.id) }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 4)
                    } else {
                        LazyVStack(spacing: 6) {
                            ForEach(items) { item in
                                if let link = item.link {
                                    LinkRow(item: item, link: link, number: numbers[item.id], model: model).id(item.id)
                                } else {
                                    TextRow(item: item, number: numbers[item.id], model: model).id(item.id)
                                }
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 4)
                    }
                }
                .onChange(of: model.selection) { _, id in if let id { proxy.scrollTo(id) } }
            }
        }
    }

    // MARK: 서랍 앞판

    private var drawerFront: some View {
        ZStack {
            Handle()
                .stroke(.white.opacity(0.92), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: 30, height: 15)
                .accessibilityHidden(true)
            HStack {
                (Text("1–9").bold() + Text(L(" 복사   ", " Copy   ")) + Text(L("스페이스", "Space")).bold() + Text(L(" 크게 보기", " Preview")))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Button(action: model.openSettings) { Image(systemName: "gearshape.fill").frame(width: 28, height: 28) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .help(L("설정 (⌘,)", "Settings (⌘,)"))
                    .accessibilityLabel(L("설정", "Settings"))
            }
            .padding(.leading, 14).padding(.trailing, 8)
        }
        .frame(height: 46)
        .background(Theme.front)
    }
}

// MARK: 부품

private struct TabButton: View {
    let title: String
    let count: Int
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).lineLimit(1).fixedSize().fontWeight(isOn ? .semibold : .regular)
                Text("\(count)").font(.caption).monospacedDigit().opacity(0.75)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .foregroundStyle(isOn ? .white : Theme.ink)
            .background(isOn ? Theme.front : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct FilterChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .fontWeight(isOn ? .semibold : .regular)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .frame(height: 22)
                .foregroundStyle(isOn ? Theme.accent : Theme.faint)
                .background(isOn ? Theme.card : .clear, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isOn ? Theme.accent : Theme.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct EmptyShelf: View {
    let searching: Bool
    let shelf: Shelf
    let everyCopy: Bool

    var body: some View {
        VStack(spacing: 14) {
            Handle()
                .stroke(Theme.line, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .frame(width: 56, height: 28)
            if searching {
                Text(L("찾는 게 없어요", "Nothing found"))
            } else if shelf == .images {
                Text(everyCopy ? L("아직 챙긴 게 없어요.\n스크린샷을 찍거나 이미지를 복사해보세요",
                                   "Nothing here yet.\nTake a screenshot or copy an image")
                               : L("아직 챙긴 게 없어요.\n스크린샷을 찍거나 ⌘C를 두 번 눌러보세요",
                                   "Nothing here yet.\nTake a screenshot or press ⌘C twice"))
            } else if shelf == .links {
                Text(L("아직 챙긴 링크가 없어요.\n주소를 복사하면 여기에 모여요", "No links yet.\nCopied addresses collect here"))
            } else {
                Text(everyCopy ? L("아직 챙긴 게 없어요.\n⌘C를 눌러보세요", "Nothing here yet.\nPress ⌘C")
                               : L("아직 챙긴 게 없어요.\n⌘C를 두 번 눌러보세요", "Nothing here yet.\nPress ⌘C twice"))
            }
        }
        .multilineTextAlignment(.center)
        .lineSpacing(3)
        .foregroundStyle(Theme.faint)
    }
}

private struct StatusBanner: View {
    @ObservedObject var model: LibraryModel

    var body: some View {
        if !model.keysAllowed, !model.settings.savesEveryCopy {
            row(L("⌘C 두 번을 알아채려면 권한이 필요해요", "Codru needs permission to notice ⌘C ⌘C"),
                action: Permissions.requestKeys)
        } else if model.unreadable.contains(model.systemFolder) {
            row(L("스크린샷 폴더를 볼 수 없어요", "Codru can’t see your screenshot folder"),
                action: Permissions.openFolderSettings)
        } else if model.pasteboardDenied {
            row(L("클립보드를 읽을 수 없어요", "Codru can’t read the clipboard"),
                action: Permissions.openPasteboardSettings)
        }
    }

    private func row(_ text: String, action: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.lamp)
            Text(text).font(.callout).lineLimit(2)
            Spacer(minLength: 8)
            Button(L("켜기", "Turn On"), action: action)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 12).padding(.bottom, 8)
    }
}

/// 남은 시간. 고정이면 핀, 임박하면 "곧 비워요"
private struct RemainingLabel: View {
    let item: Item
    let now: Date
    var compact = false

    var body: some View {
        if item.pinned {
            Label(L("고정", "Pinned"), systemImage: "pin.fill").labelStyle(TightLabel()).foregroundStyle(Theme.accent)
        } else {
            let left = TimeText.duration(item.remaining(at: now))
            if item.isExpiringSoon(at: now) {
                Text(compact ? L("곧 비워요", "Going soon") : L("곧 비워요 · \(left)", "Going soon · \(left)"))
                    .foregroundStyle(Theme.lamp)
            } else {
                Text(compact ? left : L("\(left) 남음", "\(left) left")).foregroundStyle(Theme.faint)
            }
        }
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon.imageScale(.small); configuration.title }
    }
}

private struct RowActions: View {
    let item: Item
    let model: LibraryModel

    var body: some View {
        HStack(spacing: 2) {
            button(item.pinned ? "pin.slash" : "pin", item.pinned ? L("고정 풀기 (⌘P)", "Unpin (⌘P)") : L("고정 (⌘P)", "Pin (⌘P)")) {
                model.togglePin(item)
            }
            if !item.pinned {
                button("clock.arrow.circlepath", L("24시간 더 두기 (⌘E)", "Keep 24 more hours (⌘E)")) { model.extend(item) }
            }
            button("trash", L("비우기 (⌘⌫)", "Remove (⌘⌫)")) { model.delete(item) }
        }
        .padding(2)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.line))
    }

    private func button(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11)).frame(width: 22, height: 20).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.ink)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// 링크 줄 오른쪽에 늘 보이는 열기 버튼
private struct OpenButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(Theme.inside, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
        .help(L("브라우저에서 열기 (⌘O, ⌘ 클릭)", "Open in browser (⌘O or ⌘-click)"))
        .accessibilityLabel(L("링크 열기", "Open link"))
    }
}

/// 누르면 그 항목이 복사되는 숫자 키
private struct KeyCap: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(.system(size: 11, weight: .semibold)).monospacedDigit()
            .foregroundStyle(Theme.accent)
            .frame(width: 18, height: 18)
            .background(Theme.inside, in: RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)
    }
}

private struct ItemChrome: ViewModifier {
    let item: Item
    @ObservedObject var model: LibraryModel
    let actionAlignment: Alignment
    @State private var hovering = false

    func body(content: Content) -> some View {
        let isSelected = model.selection == item.id
        content
            .opacity(item.isExpiringSoon(at: model.now) ? 0.6 : 1)
            .overlay(RoundedRectangle(cornerRadius: 9)
                .strokeBorder(isSelected ? Theme.accent : Theme.line, lineWidth: isSelected ? 2 : 1))
            .overlay(ItemInteraction(item: item, model: model))
            .overlay(alignment: actionAlignment) {
                if hovering {
                    RowActions(item: item, model: model).padding(5).padding(.trailing, item.kind == .link ? 38 : 0)
                }
            }
            .overlay(alignment: .trailing) {
                if item.kind == .link { OpenButton { model.openLink(item) }.padding(.trailing, 8) }
            }
            .onHover { hovering = $0 }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.copy(item) }
            .accessibilityAction(named: Text(item.kind == .link ? L("링크 열기", "Open link") : L("크게 보기", "Preview"))) {
                if item.kind == .link { model.openLink(item) } else { model.preview(item) }
            }
    }
}

private struct TextRow: View {
    let item: Item
    let number: Int?
    @ObservedObject var model: LibraryModel

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let number {
                KeyCap(number: number)
            } else if item.kind != .file {
                Image(systemName: item.kind.symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 18, height: 18)
            }
            if item.kind == .file {
                Thumbnail(item: item, url: model.store.url(for: item)).frame(width: 32, height: 32)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(preview)
                    .lineLimit(item.kind == .text ? 3 : 1)
                    .truncationMode(item.kind == .text ? .tail : .middle)
                HStack(spacing: 6) {
                    RemainingLabel(item: item, now: model.now)
                    if item.kind == .file {
                        Text(ByteCountFormatter.string(fromByteCount: item.byteCount, countStyle: .file))
                            .foregroundStyle(Theme.faint)
                    }
                }
                .font(.caption)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
        .modifier(ItemChrome(item: item, model: model, actionAlignment: .bottomTrailing))
    }

    private var preview: String {
        guard let text = item.text else { return item.name }
        return String(text.prefix(400)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct LinkRow: View {
    let item: Item
    let link: LinkInfo
    let number: Int?
    @ObservedObject var model: LibraryModel

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let number {
                KeyCap(number: number)
            } else {
                Image(systemName: item.kind.symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 18, height: 18)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                if !detail.isEmpty {
                    Text(detail).font(.callout).foregroundStyle(Theme.faint).lineLimit(2).truncationMode(.middle)
                }
                HStack(spacing: 6) {
                    if item.timesCopied > 1 {
                        Text(L("\(item.timesCopied)번 복사", "Copied \(item.timesCopied)×"))
                            .fontWeight(.semibold).foregroundStyle(Theme.accent)
                    }
                    RemainingLabel(item: item, now: model.now)
                }
                .font(.caption)
            }
            Spacer(minLength: 34)   // 열기 버튼 자리
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
        .modifier(ItemChrome(item: item, model: model, actionAlignment: .bottomTrailing))
        .help(item.text ?? "")
    }

    private var title: String { link.slack == nil ? link.site : SlackText.workspace(link.site) }
    private var detail: String { link.slack.flatMap(SlackText.describe) ?? link.detail }
}

private struct ImageTile: View {
    let item: Item
    let number: Int?
    @ObservedObject var model: LibraryModel

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 88)
                .overlay { Thumbnail(item: item, url: model.store.url(for: item)) }
                .clipped()
                .overlay {
                    if item.kind == .recording {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(.black.opacity(0.55), in: Circle())
                    }
                }
            HStack(spacing: 4) {
                Image(systemName: item.kind.symbol).imageScale(.small).foregroundStyle(Theme.faint)
                RemainingLabel(item: item, now: model.now, compact: true).lineLimit(1)
                Spacer(minLength: 0)
                if let number { KeyCap(number: number) }
            }
            .font(.caption)
            .padding(.leading, 7).padding(.trailing, 4)
            .frame(height: 24)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .modifier(ItemChrome(item: item, model: model, actionAlignment: .topTrailing))
        .accessibilityLabel("\(item.kind.title), \(item.name)")
        .help(item.name)
    }
}

private struct Thumbnail: View {
    let item: Item
    let url: URL
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image = image ?? Thumbnails.shared.cached(item) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: item.kind == .file ? .fit : .fill)
            } else {
                Theme.line
            }
        }
        .task(id: item.id) { image = await Thumbnails.shared.load(item, url) }
    }
}

/// Slack 주소를 읽기 쉬운 말로 바꾼다.
enum SlackText {
    static func workspace(_ site: String) -> String {
        URL(string: "https://" + site).flatMap(SlackLink.init)?.workspace ?? "Slack"
    }

    static func describe(_ link: SlackLink) -> String? {
        switch link.target {
        case .message(let date): L("메시지 · \(time(date))", "Message · \(time(date))")
        case .reply(let date): L("스레드 답글 · \(time(date))", "Thread reply · \(time(date))")
        case .channel: L("채널", "Channel")
        case .file(let name): L("파일 · \(name)", "File · \(name)")
        case .other: nil
        }
    }

    private static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Lang.isKorean ? "ko_KR" : "en_US")
        formatter.setLocalizedDateFormatFromTemplate("MMMdjmm")
        return formatter.string(from: date)
    }
}

extension Shelf {
    var title: String {
        switch self {
        case .text: L("텍스트", "Text")
        case .links: L("링크", "Links")
        case .slack: "Slack"
        case .images: L("이미지", "Images")
        case .files: L("파일", "Files")
        }
    }
}

extension ItemKind {
    var title: String {
        switch self {
        case .text: L("텍스트", "Text")
        case .link: L("링크", "Link")
        case .screenshot: L("스크린샷", "Screenshots")
        case .image: L("복사한 이미지", "Copied")
        case .imageFile: L("이미지 파일", "Image files")
        case .recording: L("화면 녹화", "Recordings")
        case .file: L("파일", "File")
        }
    }

    var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .link: "link"
        case .screenshot: "camera.viewfinder"
        case .image: "photo"
        case .imageFile: "photo.on.rectangle"
        case .recording: "record.circle"
        case .file: "doc"
        }
    }
}
