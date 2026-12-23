import AppKit

let arguments = CommandLine.arguments
if let index = arguments.firstIndex(of: "--lang"), arguments.indices.contains(index + 1) {
    Lang.isKorean = arguments[index + 1] == "ko"
}

// uninstall.sh가 앱을 지우기 전에 부른다.
if arguments.contains("--unregister-login") {
    exit(LoginItem.set(false) ? 0 : 1)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

if let index = arguments.firstIndex(of: "--render"), arguments.indices.contains(index + 1) {
    try DemoRenderer.render(to: URL(fileURLWithPath: arguments[index + 1]))
    exit(0)
}

if arguments.contains("--self-check") {
    exit(try SelfCheck.run() ? 0 : 1)
}

let delegate = AppDelegate(demo: arguments.contains("--demo"))
app.delegate = delegate
app.run()
