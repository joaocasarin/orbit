import AppKit
import Testing
@testable import Orbit

@Suite final class OrbitWindowTests {
    private let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    isolated deinit {
        try? FileManager.default.removeItem(at: temporary)
    }

    @Test func resizesOnlyAfterItsSheetCloses() async throws {
        let folders = Folders(support: temporary.appending(path: "Support"), logs: temporary.appending(path: "Logs"))
        let log = EventLog { _ in }
        let orbit = OrbitWindow(model: OrbitModel(
            store: MoonStore(folders: folders), runner: MoonRunner(dataFolder: folders.data, log: { _, _ in }),
            client: CatalogClient(url: temporary, key: Data(), session: .shared, log: log), log: log, recovery: nil,
            defaults: try #require(UserDefaults(suiteName: temporary.appending(path: "settings").path)),
            orbit: AppVersion("0.0.1")!, reopen: {}
        ))
        let window = try #require(NSApp.windows.first { $0.delegate === orbit })
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(200))

        let sheet = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: .titled, backing: .buffered, defer: false)
        sheet.isReleasedWhenClosed = false
        window.beginSheet(sheet, completionHandler: nil)
        let before = window.frame
        orbit.resize(to: CGSize(width: 460, height: 492))
        #expect(window.frame == before)

        window.endSheet(sheet)
        for _ in 0..<100 where window.frame.size == before.size { try await Task.sleep(for: .milliseconds(50)) }
        #expect(window.frame.size == CGSize(width: 460, height: 492))
        #expect(window.frame.midX == before.midX)
        #expect(window.frame.maxY == before.maxY)
    }
}
