import CodruCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject var settings: AppSettings
    var height: CGFloat = 660
    @State private var opensAtLogin = LoginItem.isOn
    @State private var loginProblem = false
    @State private var confirmsEmpty = false

    var body: some View {
        Form {
            Section(L("얼마나 챙겨둘까요?", "How long to keep things")) {
                LifetimePicker(title: L("복사한 것", "Copies"), value: $settings.copyLifetime)
                LifetimePicker(title: L("스크린샷", "Screenshots"), value: $settings.screenshotLifetime)
                LifetimePicker(title: L("화면 녹화", "Screen recordings"), value: $settings.recordingLifetime)
                note(L("바꾼 기간은 새로 챙기는 것부터 적용돼요.", "Changes apply to things you keep from now on."))
            }

            Section(L("복사를 챙기는 방법", "When to keep a copy")) {
                Picker(selection: $settings.savesEveryCopy) {
                    Text(L("복사할 때마다", "Every time I copy")).tag(true)
                    Text(L("⌘C를 두 번 눌렀을 때만", "Only when I press ⌘C twice")).tag(false)
                } label: { EmptyView() }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                if !settings.savesEveryCopy {
                    LabeledContent(L("두 번 누르는 간격", "Double-press speed")) {
                        HStack {
                            Slider(value: $settings.doubleTapInterval, in: 0.2...0.8, step: 0.05).frame(width: 150)
                            Text(String(format: L("%.2f초", "%.2fs"), settings.doubleTapInterval))
                                .monospacedDigit().frame(width: 48, alignment: .trailing)
                        }
                    }
                }
            }

            Section(L("단축키", "Shortcuts")) {
                LabeledContent(L("보관함 열기", "Open the drawer")) { ShortcutRecorder(combo: $settings.openShortcut) }
                if model.shortcutUsedBySystem {
                    note(L("macOS가 \(settings.openShortcut.label)를 쓰고 있어요. 키보드 단축키 설정에서 그 항목을 꺼주세요(⌥⌘Space는 Spotlight의 \"Finder 검색 윈도우 보기\"). 그동안은 \(KeyCombo.openLibraryFallback.label)로 열 수 있어요.",
                           "macOS already uses \(settings.openShortcut.label). Turn that item off in Keyboard Shortcuts (⌥⌘Space is \"Show Finder search window\" under Spotlight). Until then, \(KeyCombo.openLibraryFallback.label) works too."),
                         warning: true)
                    Button(L("키보드 설정 열기", "Open Keyboard Settings"), action: Permissions.openKeyboardSettings)
                } else if model.shortcutTaken {
                    note(L("다른 앱이 쓰는 단축키예요. 다른 조합을 골라주세요.", "Another app uses this shortcut. Pick a different one."), warning: true)
                }
            }

            Section(L("스크린샷 저장 방식", "Screenshot originals")) {
                OriginalsPicker(moves: $settings.movesOriginals)
            }

            Section(L("살펴보는 폴더", "Watched folders")) {
                FolderRow(url: model.systemFolder, note: L("시스템 스크린샷 저장 위치", "System screenshot location"),
                          readable: !model.unreadable.contains(model.systemFolder))
                ForEach(settings.extraFolders, id: \.self) { path in
                    let url = URL(fileURLWithPath: path).standardizedFileURL
                    FolderRow(url: url, note: L("직접 추가함", "Added by you"), readable: !model.unreadable.contains(url)) {
                        settings.extraFolders.removeAll { $0 == path }
                    }
                }
                Button(L("폴더 추가…", "Add Folder…"), action: addFolder)
                note(L("다른 캡처 앱의 저장 폴더를 추가하세요. 추가한 폴더에 새로 생기는 이미지와 영상은 모두 스크린샷으로 챙겨요.",
                       "Add the folder another capture app saves to. Every new image or video there is kept as a screenshot."))
            }

            Section(L("권한", "Permissions")) {
                PermissionRow(title: settings.savesEveryCopy ? L("입력 모니터링 (선택)", "Input Monitoring (optional)")
                                                             : L("입력 모니터링", "Input Monitoring"),
                              detail: settings.savesEveryCopy
                                ? L("클립보드로 찍은 스크린샷을 복사한 이미지와 구분할 때만 써요.",
                                    "Only used to tell clipboard screenshots from copied images.")
                                : L("⌘C 두 번을 알아챌 때 써요.", "Used to notice ⌘C pressed twice."),
                              ok: model.keysAllowed, action: Permissions.requestKeys)
                if !model.keysAllowed {
                    note(L("켰는데도 꺼진 것으로 보이면 목록에서 챙겨를 − 버튼으로 지우고 앱을 다시 열어주세요.",
                           "Already on? Remove Codru from the list with the − button, then reopen the app."))
                }
                PermissionRow(title: L("스크린샷 폴더", "Screenshot folder"),
                              ok: !model.unreadable.contains(model.systemFolder), action: Permissions.openFolderSettings)
                if model.pasteboardDenied {
                    PermissionRow(title: L("클립보드", "Clipboard"), ok: false, action: Permissions.openPasteboardSettings)
                }
            }

            Section(L("일반", "General")) {
                Toggle(L("로그인할 때 열기", "Open at login"), isOn: Binding(get: { opensAtLogin }, set: setLogin))
                note(L("창 없이 메뉴바에서 조용히 시작해요.", "Starts quietly in the menu bar, with no window."))
                if loginProblem {
                    note(L("시스템 설정 > 일반 > 로그인 항목에서 확인해주세요.", "Check System Settings > General > Login Items."), warning: true)
                }
                LabeledContent(L("챙겨둔 것 \(model.items.count)개", "\(model.items.count) kept")) {
                    Button(L("전체 비우기…", "Empty Everything…"), role: .destructive) { confirmsEmpty = true }
                        .disabled(model.items.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
        .tint(Theme.accent)
        .frame(width: 500, height: height)
        .confirmationDialog(L("모두 비울까요?", "Empty everything?"), isPresented: $confirmsEmpty) {
            Button(L("모두 비우기", "Empty"), role: .destructive) { model.store.removeAll() }
            Button(L("그만두기", "Cancel"), role: .cancel) {}
        } message: {
            Text(L("고정한 것도 함께 비워요. 텍스트는 바로 삭제하고 이미지와 파일은 휴지통으로 옮겨요.",
                   "Pinned items go too. Text is deleted right away; images and files move to the Trash."))
        }
    }

    private func note(_ text: String, warning: Bool = false) -> some View {
        Text(text).font(.callout).foregroundStyle(warning ? Theme.lamp : .secondary)
    }

    private func setLogin(_ on: Bool) {
        loginProblem = !LoginItem.set(on)
        opensAtLogin = LoginItem.isOn
    }

    private func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = L("추가", "Add")
        guard panel.runModal() == .OK, let url = panel.url?.standardizedFileURL else { return }
        guard url != model.systemFolder, !settings.extraFolders.contains(url.path),
              !url.path.hasPrefix(model.store.root.standardizedFileURL.path) else { return NSSound.beep() }
        settings.extraFolders.append(url.path)
    }
}

struct OriginalsPicker: View {
    @Binding var moves: Bool

    var body: some View {
        Picker(selection: $moves) {
            option(L("원본 옮기기", "Move originals"),
                   L("바탕화면에서 사라지고 보관함에만 남아요.", "They leave the Desktop and live only in the drawer.")).tag(true)
            option(L("원본 두기", "Leave originals"),
                   L("원본은 그대로 두고 보관함에 사본을 넣어요.", "Originals stay put; the drawer gets a copy.")).tag(false)
        } label: { EmptyView() }
        .pickerStyle(.radioGroup)
        .labelsHidden()
    }

    private func option(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

private struct LifetimePicker: View {
    let title: String
    @Binding var value: TimeInterval
    private static let hours: [Double] = [1, 6, 12, 24, 48, 72, 168, 720]

    var body: some View {
        Picker(title, selection: $value) {
            ForEach(Self.hours, id: \.self) { hours in
                Text(TimeText.duration(hours * Retention.hour)).tag(hours * Retention.hour)
            }
        }
    }
}

private struct FolderRow: View {
    let url: URL
    let note: String
    let readable: Bool
    var remove: (() -> Void)?

    var body: some View {
        HStack {
            Image(systemName: "folder").foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(FileManager.default.displayName(atPath: url.path)).lineLimit(1)
                Text(readable ? note : L("볼 수 없어요", "Can’t be read"))
                    .font(.callout).foregroundStyle(readable ? .secondary : Theme.lamp)
            }
            Spacer()
            if let remove {
                Button(action: remove) { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(L("폴더 빼기", "Remove folder"))
            }
        }
        .help(url.path)
    }
}

struct PermissionRow: View {
    let title: String
    var detail: String?
    let ok: Bool
    var button = L("설정 열기", "Open Settings")
    let action: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ok ? Theme.accent : Theme.lamp)
                .imageScale(.large)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            if ok { Text(L("켜짐", "On")).foregroundStyle(.secondary) } else { Button(button, action: action) }
        }
    }
}

/// 눌러서 새 단축키를 입력받는 버튼
struct ShortcutRecorder: NSViewRepresentable {
    @Binding var combo: KeyCombo

    func makeNSView(context: Context) -> RecorderButton { RecorderButton() }
    func updateNSView(_ view: RecorderButton, context: Context) {
        view.combo = combo
        view.onChange = { combo = $0 }
    }

    final class RecorderButton: NSButton {
        var combo = KeyCombo.openLibrary { didSet { refresh() } }
        var onChange: ((KeyCombo) -> Void)?
        private var recording = false { didSet { refresh() } }

        init() {
            super.init(frame: .zero)
            bezelStyle = .rounded
            target = self
            action = #selector(begin)
            setContentHuggingPriority(.required, for: .horizontal)
            refresh()
        }

        required init?(coder: NSCoder) { fatalError("init(coder:)") }

        private func refresh() {
            title = recording ? L("새 단축키를 누르세요", "Press a new shortcut") : combo.label
            invalidateIntrinsicContentSize()
        }

        override var acceptsFirstResponder: Bool { true }

        @objc private func begin() {
            recording = true
            window?.makeFirstResponder(self)
        }

        override func resignFirstResponder() -> Bool {
            recording = false
            return super.resignFirstResponder()
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard recording else { return super.performKeyEquivalent(with: event) }
            record(event)
            return true
        }

        override func keyDown(with event: NSEvent) {
            if recording { record(event) } else { super.keyDown(with: event) }
        }

        private func record(_ event: NSEvent) {
            if event.keyCode == 53 { recording = false; return }
            let new = KeyCombo(keyCode: event.keyCode, modifiers: KeyModifiers(rawValue: UInt64(event.modifierFlags.rawValue)))
            // 글자만으로는 평소 입력과 부딪히므로 ⌘, ⌥, ⌃ 중 하나는 있어야 한다.
            guard !new.modifiers.isDisjoint(with: [.command, .option, .control]) else { return NSSound.beep() }
            recording = false
            onChange?(new)
        }
    }
}
