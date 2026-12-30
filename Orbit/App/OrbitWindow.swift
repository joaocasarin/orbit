import SwiftUI

final class OrbitWindow: NSObject, NSWindowDelegate {
    fileprivate static let size = CGSize(width: 380, height: 440)

    private let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: size),
        styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
        backing: .buffered, defer: true
    )
    private let model: OrbitModel
    private var content = size

    init(model: OrbitModel) {
        self.model = model
        super.init()
        let content = NSHostingController(rootView: ScreenView(model: model) { [weak self] in self?.resize(to: $0) })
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
        self.content = content
        // AppKit puts the old bottom-left corner back when a sheet closes, so a resize under one moves the window.
        guard window.attachedSheet == nil, let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrame(WindowFrame.fitting(content, from: window.frame, in: visible), display: true)
    }

    func windowDidEndSheet(_ notification: Notification) {
        resize(to: content)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

extension OrbitModel {
    func contentSize(noticeHeight: CGFloat) -> CGSize {
        let usual = OrbitWindow.size
        switch screen {
        case .main:
            return CGSize(width: usual.width, height: usual.height + noticeHeight)
        case .moon(let id):
            guard let moon = moons.first(where: { $0.id == id }), moon.state == .on else { return usual }
            return CGSize(
                width: max(usual.width, moon.screenSize.width),
                height: max(usual.height, moon.screenSize.height + HeaderView<EmptyView>.height)
            )
        case .find:
            return usual
        }
    }
}

private struct ScreenView: View {
    let model: OrbitModel
    let resize: (CGSize) -> Void

    @State private var noticeHeight: CGFloat = 0

    var body: some View {
        Group {
            switch model.screen {
            case .main:
                VStack(spacing: 0) {
                    MainView(model: model)
                    if let notice = model.notice {
                        NoticeView(notice: notice, model: model)
                            .onGeometryChange(for: CGFloat.self, of: \.size.height) { noticeHeight = $0 }
                    }
                }
            case .find:
                ZStack(alignment: .top) {
                    FindMoonsView(model: model)
                    HeaderView(title: "Find Moons", icon: nil, back: back) {}
                }
            case .moon(let id):
                if let moon = model.moons.first(where: { $0.id == id }) {
                    MoonView(model: model, moon: moon, back: back).id(id)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.orbitWindow)
        .ignoresSafeArea()
        .environment(model)
        .onChange(of: model.contentSize(noticeHeight: model.notice == nil ? 0 : noticeHeight), initial: true) {
            resize($1)
        }
    }

    private func back() {
        model.screen = .main
    }
}
