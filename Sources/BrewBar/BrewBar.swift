import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Notifier.requestPermission()
    }
}

/// 菜单栏机架图标:自绘加粗横条的模板图(monochrome),
/// 笔画与大小和相邻的实心菜单栏图标相当;SF Symbol server.rack 线条过细
enum MenuBarIcon {
    static let rack: NSImage = {
        let width: CGFloat = 18
        let barH: CGFloat = 3.5
        let gap: CGFloat = 1.5
        let total = 3 * barH + 2 * gap
        let height = total + 1
        let img = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            NSColor.black.setFill()
            let y0 = (height - total) / 2
            for i in 0..<3 {
                let rect = CGRect(x: 0, y: y0 + CGFloat(i) * (barH + gap), width: width, height: barH)
                NSBezierPath(roundedRect: rect, xRadius: 1.2, yRadius: 1.2).fill()
            }
            return true
        }
        img.isTemplate = true
        return img
    }()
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
            if model.brewMissing || model.hasError {
                Image(systemName: "exclamationmark.triangle.fill")
            } else {
                Image(nsImage: MenuBarIcon.rack)
            }
        }
        .menuBarExtraStyle(.window)
    }
}
