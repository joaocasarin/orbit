import AppKit
import CryptoKit
import SwiftUI
import Synchronization
import Testing
@testable import Orbit

private final class Lines {
    var all: [String] = []
}

extension DownloadTests {
    @Suite final class OrbitModelTests {
        private let counter = "com.joaocasarin.orbit.counter"
        private let trouble = "com.joaocasarin.orbit.trouble"
        private let old = AppVersion("0.0.1")!
        private let new = AppVersion("0.0.2")!
        private let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        private let host = "\(UUID().uuidString.lowercased()).test"
        private let folders: Folders
        private let defaults: UserDefaults
        private let lines = Lines()
        private var runners: [MoonRunner] = []

        init() throws {
            folders = Folders(support: temporary.appending(path: "Support"), logs: temporary.appending(path: "Logs"))
            try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
            defaults = try #require(UserDefaults(suiteName: temporary.appending(path: "settings").path))
        }

        isolated deinit {
            runners.forEach { $0.stopAll() }
            try? FileManager.default.removeItem(at: temporary)
        }

        @Test func aDownloadedMoonStartsAtOnce() async throws {
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            await model.look(quietly: false)
            await model.download(counter)
            #expect(model.moons.map(\.id) == [counter])
            #expect(model.moons.first?.name == "Counter")
            #expect(model.moons.first?.state == .on)
            #expect(model.moons.first?.screenSize == CGSize(width: 460, height: 460))
            #expect(model.viewController(for: counter) != nil)
            #expect(try model.rowState(listed(counter, in: model)) == .installed)
        }

        @Test func clickingDownloadTwiceInstallsOnce() async throws {
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            await model.look(quietly: false)
            async let first: Void = model.download(counter)
            async let second: Void = model.download(counter)
            _ = await (first, second)
            #expect(requests("/Counter-0.0.1.zip") == 1)
            #expect(model.moons.map(\.id) == [counter])
        }

        @Test func twoMoonsDownloadTogether() async throws {
            try serve([("Counter", "0.0.1"), ("Trouble", "0.0.1")])
            let model = makeModel()
            await model.look(quietly: false)
            async let first: Void = model.download(counter)
            async let second: Void = model.download(trouble)
            _ = await (first, second)
            #expect(Set(model.moons.map(\.id)) == [counter, trouble])
            #expect(model.moons.allSatisfy { $0.state == .on })
        }

        @Test(.timeLimit(.minutes(1))) func removingWhileDownloadingCancelsIt() async throws {
            let before = try downloads()
            try serve([("Counter", "0.0.1")], hanging: true)
            let model = makeModel()
            await model.look(quietly: false)
            let download = Task { await model.download(counter) }
            while requests("/Counter-0.0.1.zip") == 0 { try await Task.sleep(for: .milliseconds(20)) }
            model.remove(counter, deletingData: false)
            await download.value
            try await Task.sleep(for: .milliseconds(200))
            #expect(model.moons.isEmpty)
            #expect(try model.rowState(listed(counter, in: model)) == .available)
            #expect(try downloads() == before)
        }

        @Test func aFailedDownloadShowsItAndLeavesNoFile() async throws {
            let before = try downloads()
            try serve([("Counter", "0.0.1")], sending: sample("Trouble"))
            let model = makeModel()
            await model.look(quietly: false)
            await model.download(counter)
            #expect(model.moons.isEmpty)
            #expect(try model.rowState(listed(counter, in: model)) == .failed)
            #expect(try downloads() == before)
            #expect(lines.all.contains { $0.contains("Failed check \(counter) 0.0.1") })
            try serve([("Counter", "0.0.1")])
            await model.look(quietly: true)
            await model.download(counter)
            #expect(model.moons.map(\.id) == [counter])
        }

        @Test func aCancelledDownloadIsNotAFailure() async throws {
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            await model.look(quietly: false)
            answer("/Counter-0.0.1.zip", .init(error: .cancelled))
            await model.download(counter)
            #expect(try model.rowState(listed(counter, in: model)) == .available)
        }

        @Test func aMoonThisOrbitIsTooOldForIsNotDownloaded() async throws {
            try serve([("Counter", "0.0.1")], needing: "0.2.0")
            let model = makeModel()
            await model.look(quietly: false)
            await model.download(counter)
            #expect(requests("/Counter-0.0.1.zip") == 0)
            #expect(model.moons.isEmpty)
        }

        @Test func turningOnNeedsNoReopening() throws {
            try install(sample("Counter"), counter)
            let store = MoonStore(folders: folders)
            try store.setOn(false, id: counter)
            let model = makeModel(recovery: Recovery(turnOff: [counter], cleanUp: [], suspect: counter))
            #expect(model.moons.first?.state == .off)
            #expect(model.notice == .turnedOff("Counter"))
            model.turnOn(counter)
            #expect(model.moons.first?.state == .on)
            #expect(MoonStore(folders: folders).records.first?.isOn == true)
        }

        @Test func aMoonToTurnOffIsNotStartedEvenIfStillSavedAsOn() throws {
            try install(sample("Counter"), counter)
            let model = makeModel(recovery: Recovery(turnOff: [counter], cleanUp: [], suspect: nil))
            #expect(model.moons.first?.state == .off)
            #expect(model.notice == .allTurnedOff)
            model.dismissNotice()
            #expect(model.notice == nil)
        }

        @Test func aSuspectNoLongerInstalledGivesNoNotice() {
            let model = makeModel(recovery: Recovery(turnOff: [trouble], cleanUp: [], suspect: trouble))
            #expect(model.notice == nil)
        }

        @Test func aNewVersionOfARunningMoonShowsTheNotice() async throws {
            try install(sample("Counter"), counter)
            try serve([("Counter", "0.0.2")])
            let model = makeModel()
            await model.look(quietly: false)
            await model.download(counter)
            #expect(model.moons.first?.state == .on)
            #expect(model.notice == .ready("Counter", new))
            model.dismissNotice()
            #expect(model.notice == nil)
            #expect(try model.rowState(listed(counter, in: model)) == .readyAfterReopening)
        }

        @Test func twoNewVersionsShareOneNotice() async throws {
            try install(sample("Counter"), counter)
            try install(sample("Trouble"), trouble)
            try serve([("Counter", "0.0.2"), ("Trouble", "0.0.2")])
            let model = makeModel()
            await model.look(quietly: false)
            await model.download(counter)
            await model.download(trouble)
            #expect(model.notice == .severalReady)
            model.remove(trouble, deletingData: false)
            #expect(model.notice == .ready("Counter", new))
        }

        @Test func anotherVersionOfARemovedMoonWaitsForReopening() async throws {
            try install(sample("Counter"), counter)
            try serve([("Counter", "0.0.2")])
            let model = makeModel()
            await model.look(quietly: false)
            model.remove(counter, deletingData: false)
            await model.download(counter)
            #expect(model.moons.first?.state == .waitsForReopening)
            #expect(model.notice == .ready("Counter", new))
            #expect(try model.rowState(listed(counter, in: model)) == .readyAfterReopening)
            model.turnOff(counter)
            model.turnOn(counter)
            #expect(model.moons.first?.state == .waitsForReopening)
            #expect(model.viewController(for: counter) == nil)
        }

        @Test func theProblemNoticeComesFirst() async throws {
            try install(sample("Counter"), counter)
            try install(sample("Trouble"), trouble)
            try serve([("Counter", "0.0.2")])
            let model = makeModel(recovery: Recovery(turnOff: [trouble], cleanUp: [], suspect: trouble))
            await model.look(quietly: false)
            await model.download(counter)
            #expect(model.notice == .turnedOff("Trouble"))
            model.dismissNotice()
            #expect(model.notice == .ready("Counter", new))
        }

        @Test func openingTheListClearsTheMark() async throws {
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            await model.look(quietly: true)
            #expect(model.hasNews)
            model.openFind()
            #expect(model.screen == .find)
            #expect(!model.hasNews)
            await model.look(quietly: true)
            let next = makeModel()
            await next.look(quietly: true)
            #expect(!next.hasNews)
        }

        @Test func openingTheListBeforeItArrivesClearsTheMark() async throws {
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            model.openFind()
            await model.look(quietly: true)
            #expect(!model.hasNews)
        }

        @Test func aNewVersionBringsTheMarkBack() async throws {
            try install(sample("Counter"), counter)
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            await model.look(quietly: true)
            #expect(!model.hasNews)
            model.openFind()
            await model.look(quietly: true)
            model.screen = .main
            try serve([("Counter", "0.0.2")])
            await model.look(quietly: true)
            #expect(model.hasNews)
        }

        @Test func aMoonSeenAndNotWantedDoesNotBringTheMarkBack() async throws {
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            model.openFind()
            await model.look(quietly: true)
            model.screen = .main
            try serve([("Counter", "0.0.2")])
            await model.look(quietly: true)
            #expect(!model.hasNews)
        }

        @Test func aFailedDownloadKeepsItsAddressOutOfTheLog() async throws {
            try serve([("Counter", "0.0.1")], query: "?token=secret")
            let model = makeModel()
            await model.look(quietly: false)
            answer("/Counter-0.0.1.zip", .init(error: .timedOut))
            await model.download(counter)
            #expect(try model.rowState(listed(counter, in: model)) == .failed)
            #expect(lines.all.contains { $0.contains("\(counter) 0.0.1") })
            #expect(!lines.all.joined().contains("secret"))
        }

        @Test func aNewCatalogClearsAFailedDownload() async throws {
            try serve([("Counter", "0.0.1")])
            let model = makeModel()
            await model.look(quietly: false)
            answer("/Counter-0.0.1.zip", .init(status: 500))
            await model.download(counter)
            #expect(try model.rowState(listed(counter, in: model)) == .failed)
            try serve([("Counter", "0.0.1")], needing: "0.2.0")
            await model.look(quietly: true)
            #expect(try model.rowState(listed(counter, in: model)) == .requiresOrbit(AppVersion("0.2.0")!, for: nil))
        }

        @Test func aQuietFailureChangesNothing() async throws {
            let model = makeModel()
            answer("/catalog.json", .init(error: .notConnectedToInternet))
            await model.look(quietly: true)
            #expect(model.catalog == .none)
            await model.look(quietly: false)
            #expect(model.catalog == .offline)
            await model.look(quietly: true)
            #expect(model.catalog == .offline)
            try serve([("Counter", "0.0.1")])
            await model.look(quietly: true)
            let loaded = model.catalog
            #expect(try listed(counter, in: model).name == "counter")
            answer("/catalog.json", .init(error: .notConnectedToInternet))
            await model.look(quietly: true)
            #expect(model.catalog == loaded)
            await model.look(quietly: false)
            #expect(model.catalog == loaded)
        }

        @Test func aSecondLookMakesOneRequest() async {
            answer("/catalog.json", .init(status: 500))
            let model = makeModel()
            async let first: Void = model.look(quietly: true)
            async let second: Void = model.look(quietly: false)
            _ = await (first, second)
            #expect(requests("/catalog.json") == 1)
            #expect(model.catalog == .failed)
        }

        @Test(arguments: [false, true]) func aBrokenMoonDoesNotStopTheOthers(damaged: Bool) throws {
            let broken = try copy("Counter", "0.0.1") { if !damaged { $0["NSPrincipalClass"] = nil } }
            if damaged { try Data("no code".utf8).write(to: broken.appending(path: "Contents/MacOS/Counter")) }
            try install(broken, counter)
            try install(sample("Trouble"), trouble)
            let model = makeModel()
            #expect(model.moons.map(\.state) == [.needsNewVersion, .on])
        }

        @Test func aMoonThatCannotBeReadKeepsAName() throws {
            try install(sample("Counter"), counter)
            let store = MoonStore(folders: folders)
            let bundle = try #require(store.bundleURL(for: store.records[0]))
            try Data().write(to: bundle.appending(path: "Contents/Info.plist"))
            let model = makeModel()
            #expect(model.moons.first?.name == "Counter")
            #expect(model.moons.first?.state == .needsNewVersion)
        }

        @Test func removingWhileOnItsScreenGoesToMain() throws {
            try install(sample("Counter"), counter)
            let model = makeModel()
            model.screen = .moon(counter)
            model.remove(counter, deletingData: false)
            #expect(model.screen == .main)
            #expect(model.moons.isEmpty)
            #expect(MoonStore(folders: folders).records.isEmpty)
        }

        @Test func actionsAreSavedAndLogged() throws {
            try install(sample("Counter"), counter)
            let model = makeModel()
            model.turnOff(counter)
            #expect(model.moons.first?.state == .off)
            #expect(MoonStore(folders: folders).records.first?.isOn == false)
            model.turnOn(counter)
            model.remove(counter, deletingData: false)
            let events = lines.all.map { String($0.split(separator: " ", maxSplits: 2)[2]) }
            #expect(events == ["Start", "Off", "Stop", "On", "Start", "Stop", "Remove"].map { "\($0) \(counter) 0.0.1" })
        }

        @Test func aChangeThatCannotBeSavedChangesNothing() throws {
            try install(sample("Counter"), counter)
            let model = makeModel()
            try FileManager.default.removeItem(at: folders.list)
            try FileManager.default.createDirectory(at: folders.list.appending(path: "in the way"), withIntermediateDirectories: true)
            model.turnOff(counter)
            #expect(model.moons.first?.state == .on)
            model.remove(counter, deletingData: false)
            #expect(model.moons.first?.state == .on)
        }

        @Test func theRowShowsTheVersionOnDisk() async throws {
            try serve([("Counter", "0.0.2")])
            let model = makeModel()
            await model.look(quietly: false)
            #expect(try model.rowVersion(listed(counter, in: model)) == new)
            try install(sample("Counter"), counter)
            let installed = makeModel()
            await installed.look(quietly: false)
            #expect(try installed.rowVersion(listed(counter, in: installed)) == old)
            await installed.download(counter)
            #expect(try installed.rowVersion(listed(counter, in: installed)) == new)
        }

        @Test func aRowOnScreenFollowsItsMoon() async throws {
            try serve([("Counter", "0.0.1")], hanging: true)
            let model = makeModel()
            await model.look(quietly: false)
            let moon = try listed(counter, in: model)
            let live = host(CatalogRowView(moon: moon).environment(model))
            func shown() async throws -> Data {
                let shown = try await picture(of: live)
                #expect(try await shown == picture(of: host(CatalogRowView(moon: moon).environment(model))))
                return shown
            }
            let available = try await shown()

            let download = Task { await model.download(counter) }
            let downloading = try await shown()
            #expect(downloading != available)
            model.remove(counter, deletingData: false)
            await download.value
            #expect(try await shown() == available)

            try serve([("Counter", "0.0.1")])
            await model.download(counter)
            let installed = try await shown()
            #expect(installed != available && installed != downloading)
            model.turnOff(counter)
            #expect(try await shown() == installed)
            model.remove(counter, deletingData: false)
            #expect(try await shown() == available)
        }

        @Test func reopenIsPassedOn() {
            var reopened = false
            makeModel { reopened = true }.reopen()
            #expect(reopened)
        }

        private func host(_ view: some View) -> NSWindow {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 356, height: 70), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view.frame(width: 356, height: 70))
            return window
        }

        private func picture(of window: NSWindow) async throws -> Data {
            try await Task.sleep(for: .milliseconds(600))
            let view = try #require(window.contentView)
            view.layoutSubtreeIfNeeded()
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return try #require(bitmap.representation(using: .png, properties: [:]))
        }

        private func makeModel(recovery: Recovery? = nil, reopen: @escaping () -> Void = {}) -> OrbitModel {
            let log = EventLog { [lines] in lines.all.append($0) }
            let runner = MoonRunner(dataFolder: folders.data, log: { _, _ in })
            runners.append(runner)
            let client = CatalogClient(
                url: URL(string: "https://\(host)/catalog.json")!, key: signingKey.publicKey.rawRepresentation,
                session: Stub.session(), log: log
            )
            return OrbitModel(
                store: MoonStore(folders: folders), runner: runner, client: client, log: log,
                recovery: recovery, defaults: defaults, orbit: old, reopen: reopen
            )
        }

        private func answer(_ path: String, _ answer: Stub.Answer) {
            Stub.answers.withLock { $0[host + path] = answer }
        }

        private func requests(_ path: String) -> Int {
            Stub.requests.withLock { $0.filter { $0 == host + path }.count }
        }

        private func serve(
            _ moons: [(name: String, version: String)], needing: String = "0.0.1", sending: URL? = nil, hanging: Bool = false,
            query: String = ""
        ) throws {
            let entries = try moons.map { name, version in
                let moon = version == "0.0.1" ? sample(name) : try copy(name, version)
                let zip = try Data(contentsOf: archive(of: sending ?? moon))
                answer("/\(name)-\(version).zip", .init(chunks: [zip], hangs: hanging))
                return entry(name.lowercased(), [
                    "version": version, "minimumOrbit": needing, "download": "https://\(host)/\(name)-\(version).zip\(query)",
                    "sha256": SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined(),
                ])
            }
            answer("/catalog.json", .init(chunks: [try signed(["moons": entries])]))
        }

        private func listed(_ id: String, in model: OrbitModel) throws -> CatalogMoon {
            guard case .loaded(let catalog) = model.catalog else { throw MoonError.wrongMoon }
            return try #require(catalog.moons.first { $0.id == id })
        }

        private func install(_ moon: URL, _ id: String) throws {
            try MoonStore(folders: folders).install(archive: archive(of: moon), id: id, version: old, loadedVersion: nil)
        }

        private func copy(_ name: String, _ version: String, edit: (NSMutableDictionary) -> Void = { _ in }) throws -> URL {
            let folder = temporary.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: "\(name).moon")
            try FileManager.default.copyItem(at: sample(name), to: copy)
            let file = copy.appending(path: "Contents/Info.plist")
            let info = try #require(NSMutableDictionary(contentsOf: file))
            info["CFBundleShortVersionString"] = version
            edit(info)
            try info.write(to: file)
            try run("/usr/bin/codesign", "-s", "-", "-f", copy.path)
            return copy
        }

        private func archive(of moon: URL) throws -> URL {
            let archive = temporary.appending(path: "\(UUID().uuidString).zip")
            try run("/usr/bin/ditto", "-c", "-k", "--keepParent", moon.path, archive.path)
            return archive
        }
    }
}
