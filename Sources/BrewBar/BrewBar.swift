import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Notifier.requestPermission()
    }
}

@main
struct BrewBar: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = ServicesModel()

    init() {
        // BrewBar 是纯菜单栏应用,用不到系统自动填充;
        // 关闭 AppKit 的 AutoFill 启发式,避免拉起多余的 "AutoFill (BrewBar)" helper 进程。
        // macOS 26 (Tahoe) 起 helper 由 NSAutoFillHeuristicsEnabled 控制(SafariPlatformSupport.Helper),
        // 旧版由 NSAutoFillHeuristicControllerEnabled 控制,两个键都注册以确保覆盖。
        // 注册到 registration domain(不写盘),用户仍可通过 UserDefaults 显式覆盖。
        UserDefaults.standard.register(defaults: [
            "NSAutoFillHeuristicControllerEnabled": false,
            "NSAutoFillHeuristicsEnabled": false,
        ])
    }

    var body: some Scene {
        MenuBarExtra {
            ServiceListView(model: model)
        } label: {
            Image(systemName: model.menuBarSymbolName)
        }
        .menuBarExtraStyle(.window)
    }
}
