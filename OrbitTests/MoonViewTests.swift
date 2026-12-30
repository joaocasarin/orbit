import SwiftUI
import Testing
@testable import Orbit

@Suite final class MoonViewTests {
    private let counter = "com.joaocasarin.orbit.counter"
    private let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let folders: Folders
    private let model: OrbitModel

    init() throws {
        folders = Folders(support: temporary.appending(path: "Support"), logs: temporary.appending(path: "Logs"))
        let folder = folders.moons.appending(path: "\(counter)/0.0.1")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "Counter.moon"), withDestinationURL: sample("Counter"))
        let log = EventLog { _ in }
        model = OrbitModel(
            store: MoonStore(folders: folders), runner: MoonRunner(dataFolder: folders.data, log: { _, _ in }),
            client: CatalogClient(url: temporary, key: Data(), session: .shared, log: log), log: log, recovery: nil,
            defaults: try #require(UserDefaults(suiteName: temporary.appending(path: "settings").path)),
            orbit: AppVersion("0.0.1")!, reopen: {}
        )
    }

    isolated deinit {
        model.stopAll()
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folders.moons.path)
        try? FileManager.default.removeItem(at: temporary)
    }

    @Test func showsTheNewScreenAfterARemovalFails() async throws {
        model.turnOn(counter)
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 460, height: 500), styleMask: .titled, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Screen(model: model))
        defer { window.contentView = nil }
        func shows() async throws -> Bool {
            for _ in 0..<100 {
                window.contentView?.layoutSubtreeIfNeeded()
                if model.viewController(for: counter)?.view.window === window { return true }
                try await Task.sleep(for: .milliseconds(50))
            }
            return false
        }
        #expect(try await shows())

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folders.moons.path)
        model.remove(counter, deletingData: false)
        #expect(model.moons.first?.state == .on)
        #expect(try await shows())
    }

    private struct Screen: View {
        let model: OrbitModel

        var body: some View {
            if let moon = model.moons.first {
                MoonView(model: model, moon: moon, back: {})
            }
        }
    }
}
