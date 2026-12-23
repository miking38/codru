import CodruCore
import SwiftUI

struct OnboardingView: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject var settings: AppSettings
    @State var opensAtLogin: Bool
    let done: (_ opensAtLogin: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Handle()
                    .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 44, height: 22)
                    .padding(.bottom, 8)
                Text(L("반가워요, 챙겨예요", "Hi, I’m Codru")).font(.title.bold())
                Text(L("복사하면 챙겨두고, 스크린샷은 알아서 챙기고, 기간이 지나면 스스로 비워요.",
                       "Copy something and I’ll keep it. I pick up screenshots on my own, and empty things out when their time is up."))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.front)

            VStack(alignment: .leading, spacing: 20) {
                section(L("스크린샷을 이렇게 챙겨요", "What happens to screenshots")) {
                    Text(L("앞으로 찍는 스크린샷과 화면 녹화는 바탕화면 같은 저장 위치에서 보관함으로 옮겨져요. 이미 있던 파일은 건드리지 않아요.",
                           "New screenshots and recordings move from where macOS saves them, such as the Desktop, into the drawer. Files already there are left alone."))
                        .fixedSize(horizontal: false, vertical: true)
                    OriginalsPicker(moves: $settings.movesOriginals)
                }
                section(L("권한", "Permissions")) {
                    PermissionRow(title: L("입력 모니터링 (선택)", "Input Monitoring (optional)"),
                                  detail: L("클립보드로 찍은 스크린샷을 구분할 때 써요. 없어도 복사와 스크린샷 파일은 챙겨요.",
                                            "Tells clipboard screenshots from copied images. Copies and screenshot files work without it."),
                                  ok: model.keysAllowed, action: Permissions.requestKeys)
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: "folder").foregroundStyle(Theme.accent).imageScale(.large)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("스크린샷 폴더", "Screenshot folder"))
                            Text(L("시작하면 macOS가 폴더 접근을 물어볼 수 있어요. 새 스크린샷을 찾는 데 써요.",
                                   "macOS may ask for folder access when you start. It’s used to find new screenshots."))
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                section(L("늘 켜져 있어요", "Always there")) {
                    Text(L("창을 닫아도 메뉴바에서 계속 챙겨요.", "Codru keeps working from the menu bar, even with no window open."))
                    Toggle(L("로그인할 때 열기", "Open at login"), isOn: $opensAtLogin)
                }
                HStack {
                    Text(L("권한은 나중에 켜도 돼요. 모든 내용은 이 맥에만 남아요.",
                           "You can turn these on later. Everything stays on this Mac."))
                        .font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("시작하기", "Start"), action: { done(opensAtLogin) })
                        .keyboardShortcut(.defaultAction)
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(24)
        }
        .tint(Theme.accent)
        .frame(width: 540)
        .fixedSize()
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
    }
}
