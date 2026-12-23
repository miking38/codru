import ServiceManagement

/// 로그인할 때 창 없이 메뉴바에서 바로 시작하게 한다.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// 원하는 상태가 되었으면 true. 사용자가 시스템 설정에서 꺼둔 경우에는 false일 수 있다.
    @discardableResult
    static func set(_ on: Bool) -> Bool {
        if isOn == on { return true }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        return isOn == on
    }
}
