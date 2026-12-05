import SwiftUI

/// 写简主 App 入口。主 App 不打字，只做设置、引导、管理。
@main
struct XieJianApp: App {
    @StateObject private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
        }
    }
}
