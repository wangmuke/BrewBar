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
        // 注册为默认值,用户仍可通过 UserDefaults 覆盖。
        UserDefaults.standard.register(defaults: ["NSAutoFillHeuristicControllerEnabled": false])
    }

    var body: some Scene {
        MenuBarExtra {
            ServiceListView(model: model)
        } label: {
            if model.menuBarShowsAlert {
                Image(systemName: "exclamationmark.triangle.fill")
            } else {
                Image(nsImage: BrewBarIcon.menuBarImage)
            }
        }
        .menuBarExtraStyle(.window)
    }
}
