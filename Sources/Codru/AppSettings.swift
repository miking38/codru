import CodruCore
import Foundation

final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published var copyLifetime: TimeInterval { didSet { defaults.set(copyLifetime, forKey: "copyLifetime") } }
    @Published var screenshotLifetime: TimeInterval { didSet { defaults.set(screenshotLifetime, forKey: "screenshotLifetime") } }
    @Published var recordingLifetime: TimeInterval { didSet { defaults.set(recordingLifetime, forKey: "recordingLifetime") } }
    /// 켜면 복사할 때마다, 끄면 ⌘C를 두 번 눌렀을 때만 챙긴다.
    @Published var savesEveryCopy: Bool { didSet { defaults.set(savesEveryCopy, forKey: "savesEveryCopy") } }
    @Published var doubleTapInterval: TimeInterval { didSet { defaults.set(doubleTapInterval, forKey: "doubleTapInterval") } }
    @Published var movesOriginals: Bool { didSet { defaults.set(movesOriginals, forKey: "movesOriginals") } }
    @Published var extraFolders: [String] { didSet { defaults.set(extraFolders, forKey: "extraFolders") } }
    @Published var openShortcut: KeyCombo {
        didSet { defaults.set(try? JSONEncoder().encode(openShortcut), forKey: "openShortcut") }
    }
    /// 첫 실행 안내를 마치기 전에는 스크린샷을 옮기지 않는다.
    @Published var didOnboard: Bool { didSet { defaults.set(didOnboard, forKey: "didOnboard") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func number(_ key: String, _ fallback: TimeInterval) -> TimeInterval {
            let value = defaults.double(forKey: key)
            return value > 0 ? value : fallback
        }
        let retention = Retention()
        copyLifetime = number("copyLifetime", retention.copy)
        screenshotLifetime = number("screenshotLifetime", retention.screenshot)
        recordingLifetime = number("recordingLifetime", retention.recording)
        savesEveryCopy = defaults.object(forKey: "savesEveryCopy") as? Bool ?? true
        doubleTapInterval = number("doubleTapInterval", 0.4)
        movesOriginals = defaults.object(forKey: "movesOriginals") as? Bool ?? true
        extraFolders = defaults.stringArray(forKey: "extraFolders") ?? []
        openShortcut = defaults.data(forKey: "openShortcut")
            .flatMap { try? JSONDecoder().decode(KeyCombo.self, from: $0) } ?? .openLibrary
        didOnboard = defaults.bool(forKey: "didOnboard")
    }

    var retention: Retention {
        Retention(copy: copyLifetime, screenshot: screenshotLifetime, recording: recordingLifetime)
    }
}
