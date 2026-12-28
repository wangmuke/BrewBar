import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Notifier.requestPermission()
    }
}

@main
struct BrewServicesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = ServicesModel()

    var body: some Scene {
        MenuBarExtra {
            ServiceListView(model: model)
        } label: {
            Image(systemName: model.menuBarSymbolName)
        }
        .menuBarExtraStyle(.window)
    }
}