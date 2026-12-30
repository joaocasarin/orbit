import SwiftUI
import Testing
@testable import Orbit

@Suite final class ScreenSizeTests {
    private let counter = "com.joaocasarin.orbit.counter"
    private let trouble = "com.joaocasarin.orbit.trouble"
    private let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let model: OrbitModel

    init() throws {
        let folders = Folders(support: temporary.appending(path: "Support"), logs: temporary.appending(path: "Logs"))
        for name in ["Counter", "Trouble"] {
            let folder = folders.moons.appending(path: "com.joaocasarin.orbit.\(name.lowercased())/0.0.1")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: folder.appending(path: "\(name).moon"), withDestinationURL: sample(name))
        }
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
        try? FileManager.default.removeItem(at: temporary)
    }

    @Test func theWindowFollowsTheScreen() {
        let usual = CGSize(width: 380, height: 440)
        #expect(model.contentSize(noticeHeight: 0) == usual)
        #expect(model.contentSize(noticeHeight: 77 + 12) == CGSize(width: 380, height: 529))

        model.screen = .moon(counter)
        #expect(model.contentSize(noticeHeight: 0) == usual)
        model.turnOn(counter)
        let screen = CGSize(width: 460, height: 460 + HeaderView<EmptyView>.height)
        #expect(model.contentSize(noticeHeight: 0) == screen)
        #expect(model.contentSize(noticeHeight: 89) == screen)

        model.turnOn(trouble)
        model.screen = .moon(trouble)
        #expect(model.contentSize(noticeHeight: 0) == usual)
        model.screen = .find
        #expect(model.contentSize(noticeHeight: 89) == usual)
    }
}
