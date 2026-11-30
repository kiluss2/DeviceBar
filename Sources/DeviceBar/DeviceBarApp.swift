import SwiftUI

@main
struct DeviceBarApp: App {
    @State private var store = DeviceStore()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(store: store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)

        Window("DeviceBar", id: MainWindow.id) {
            MainWindow(store: store)
        }
        .defaultLaunchBehavior(.suppressed)
        .windowResizability(.contentSize)
    }
}
