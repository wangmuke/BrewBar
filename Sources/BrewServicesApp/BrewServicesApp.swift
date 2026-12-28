import SwiftUI

@main
struct BrewServicesApp: App {
    @State private var model = ServicesModel()

    var body: some Scene {
        MenuBarExtra {
            ServiceListView(model: model)
        } label: {
            Image(systemName: "server.rack")
        }
        .menuBarExtraStyle(.window)
    }
}