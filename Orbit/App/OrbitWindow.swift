import SwiftUI

final class OrbitWindow: NSObject, NSWindowDelegate {
    private static let size = CGSize(width: 380, height: 440)

    private let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: size),
        styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
        backing: .buffered, defer: true
    )
    private let model: OrbitModel

    init(model: OrbitModel) {
        self.model = model
        super.init()
        let content = NSHostingController(rootView: ScreenView(model: model))
        content.sizingOptions = []
        window.contentViewController = content
        window.setContentSize(Self.size)
        window.title = "Orbit"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
    }

    func show() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        Task { await model.look(quietly: true) }
    }

    func resize(to content: CGSize) {
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrame(WindowFrame.fitting(content, from: window.frame, in: visible), display: true)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

private struct ScreenView: View {
    let model: OrbitModel

    var body: some View {
        Group {
            switch model.screen {
            case .main:
                MainView(model: model)
            case .find:
                ZStack(alignment: .top) {
                    FindMoonsView(model: model)
                    HeaderView(title: "Find Moons", icon: nil, back: back) {}
                }
            case .moon(let id):
                let moon = model.moons.first { $0.id == id }
                HeaderView(title: moon?.name, icon: moon?.icon, back: back) {}
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.orbitWindow)
        .ignoresSafeArea()
        .environment(model)
    }

    private func back() {
        model.screen = .main
    }
}
