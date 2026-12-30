import SwiftUI

@main
struct OrbitApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    @State private var opensAtLogin = LoginItem.isOn

    var body: some Scene {
        MenuBarExtra {
            Button("About Orbit") {
                NSApp.activate()
                NSApp.orderFrontStandardAboutPanel()
            }
            Toggle("Open at Login", isOn: Binding(get: { opensAtLogin }, set: { _ in
                LoginItem.toggle()
                opensAtLogin = LoginItem.isOn
            }))
            Divider()
            Button("Quit Orbit") { NSApp.terminate(nil) }
        } label: {
            Image("MenuBarIcon", label: Text("Orbit"))
                .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
                    opensAtLogin = LoginItem.isOn
                }
        }
        .menuBarExtraStyle(.menu)
    }
}
