import Foundation

enum Lang {
    static var isKorean = Locale.preferredLanguages.first?.hasPrefix("ko") ?? false
}

func L(_ ko: String, _ en: String) -> String { Lang.isKorean ? ko : en }

var appName: String { L("챙겨", "Codru") }

enum TimeText {
    static func duration(_ interval: TimeInterval) -> String {
        let minutes = max(1, Int((interval / 60).rounded(.up)))
        if minutes < 60 { return L("\(minutes)분", "\(minutes)m") }
        let hours = Int((interval / 3600).rounded(.up))
        if hours <= 48 { return L("\(hours)시간", "\(hours)h") }
        let days = Int((interval / 86400).rounded(.up))
        return L("\(days)일", "\(days)d")
    }
}
