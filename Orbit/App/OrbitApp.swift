import SwiftUI

@main
struct OrbitApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            Button("Open Orbit") { delegate.open(.main) }
            Button("About Orbit", action: AppDelegate.showAbout)
            Divider()
            let moons = delegate.model?.moons.filter { $0.state == .on } ?? []
            if !moons.isEmpty {
                ForEach(moons) { moon in
                    Button {
                        delegate.open(.moon(moon.id))
                    } label: {
                        Label { Text(moon.name) } icon: { Image(nsImage: menuIcon(moon.icon)) }
                            .labelStyle(.titleAndIcon)
                    }
                }
                Divider()
            }
            Button("Quit Orbit") { NSApp.terminate(nil) }
        } label: {
            Image("MenuBarIcon", label: Text("Orbit"))
        }
        .menuBarExtraStyle(.menu)
        .commands {
            CommandGroup(replacing: .saveItem) {
                Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                    .keyboardShortcut("w")
            }
        }
    }

    private func menuIcon(_ icon: NSImage) -> NSImage {
        let small = icon.copy() as! NSImage
        small.size = CGSize(width: 16, height: 16)
        return small
    }
}
