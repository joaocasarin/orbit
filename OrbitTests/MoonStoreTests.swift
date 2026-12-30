import Foundation
import Testing
@testable import Orbit

@Suite final class MoonStoreTests {
    private let counter = "com.joaocasarin.orbit.counter"
    private let trouble = "com.joaocasarin.orbit.trouble"
    private let old = AppVersion("0.0.1")!
    private let new = AppVersion("0.0.2")!
    private let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let folders: Folders
    private let store: MoonStore

    init() throws {
        folders = Folders(support: temporary.appending(path: "Support"), logs: temporary.appending(path: "Logs"))
        store = MoonStore(folders: folders)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
    }

    isolated deinit {
        try? FileManager.default.removeItem(at: temporary)
    }

    @Test func installsAndRemembersOrder() throws {
        try install("Counter", counter, old)
        try install("Trouble", trouble, old)
        let again = MoonStore(folders: folders)
        #expect(again.records.map(\.id) == [counter, trouble])
        #expect(again.records.allSatisfy { $0.isOn && $0.version == old && $0.nextVersion == nil })
        let bundle = try #require(again.bundleURL(for: again.records[0]))
        #expect(Bundle(url: bundle)?.bundleIdentifier == counter)
        #expect(contents(folders.support) == ["Moons", "moons.json"])
    }

    @Test func aLoadedMoonWaitsForReopening() throws {
        try install("Counter", counter, old)
        try install("Counter", counter, new, loaded: old)
        #expect(store.records == [MoonRecord(id: counter, version: old, nextVersion: new, isOn: true)])
        #expect(versions(counter) == ["0.0.1", "0.0.2"])
    }

    @Test func applyingTheNextVersionDropsTheOld() throws {
        try install("Counter", counter, old)
        try install("Counter", counter, new, loaded: old)
        try store.applyNextVersions()
        #expect(store.records == [MoonRecord(id: counter, version: new, nextVersion: nil, isOn: true)])
        #expect(MoonStore(folders: folders).records == store.records)
        #expect(versions(counter) == ["0.0.2"])
    }

    @Test func aMissingWaitingBundleKeepsTheCurrentVersion() throws {
        try install("Counter", counter, old)
        try install("Counter", counter, new, loaded: old)
        try FileManager.default.removeItem(at: folders.moons.appending(path: "\(counter)/0.0.2"))
        try store.applyNextVersions()
        #expect(store.records == [MoonRecord(id: counter, version: old, nextVersion: nil, isOn: true)])
        #expect(versions(counter) == ["0.0.1"])
    }

    @Test func aMoonThatIsNotLoadedChangesAtOnce() throws {
        try install("Counter", counter, old)
        try store.setOn(false, id: counter)
        try install("Counter", counter, new)
        #expect(store.records == [MoonRecord(id: counter, version: new, nextVersion: nil, isOn: false)])
        #expect(versions(counter) == ["0.0.2"])
    }

    @Test func aVersionAlreadyOnDiskIsReplaced() throws {
        try install("Counter", counter, old)
        try install("Counter", counter, old, loaded: old)
        try install("Counter", counter, new, loaded: old)
        try install("Counter", counter, new, loaded: old)
        #expect(store.records == [MoonRecord(id: counter, version: old, nextVersion: new, isOn: true)])
        #expect(versions(counter) == ["0.0.1", "0.0.2"])
        #expect(contents(folders.moons.appending(path: "\(counter)/0.0.2")) == ["Counter.moon"])
    }

    @Test func aMoonInstalledAgainAfterRemovingDoesNotWait() throws {
        try install("Counter", counter, old)
        try store.remove(counter, deletingData: false)
        try install("Counter", counter, new, loaded: old)
        #expect(store.records == [MoonRecord(id: counter, version: new, nextVersion: nil, isOn: true)])
        try install("Counter", counter, new, loaded: old)
        #expect(store.records == [MoonRecord(id: counter, version: new, nextVersion: nil, isOn: true)])
    }

    @Test(arguments: [("Trouble", "com.joaocasarin.orbit.counter", "0.0.1"), ("Counter", "com.joaocasarin.orbit.counter", "0.0.2")])
    func anArchiveWithAnotherMoonIsRefused(name: String, id: String, version: String) throws {
        try install("Counter", counter, old)
        let records = store.records
        let archive = try archive(of: sample(name))
        #expect { try store.install(archive: archive, id: id, version: AppVersion(version)!, loadedVersion: nil) } throws: {
            if case MoonError.wrongMoon = $0 { true } else { false }
        }
        #expect(store.records == records)
        #expect(versions(counter) == ["0.0.1"])
        #expect(contents(folders.support) == ["Moons", "Staging", "moons.json"])
        #expect(contents(staging) == [])
    }

    @Test func aBrokenArchiveLeavesNothing() throws {
        let archive = temporary.appending(path: "broken.zip")
        try Data((0..<512).map { _ in UInt8.random(in: .min ... .max) }).write(to: archive)
        #expect { try store.install(archive: archive, id: counter, version: old, loadedVersion: nil) } throws: {
            if case MoonError.unzipFailed = $0 { true } else { false }
        }
        #expect(store.records.isEmpty)
        #expect(contents(folders.support) == ["Staging"])
        #expect(contents(staging) == [])
    }

    @Test func aListThatCannotBeSavedKeepsTheInstalledVersion() throws {
        try install("Counter", counter, old)
        let records = store.records
        try FileManager.default.removeItem(at: folders.list)
        try FileManager.default.createDirectory(at: folders.list.appending(path: "in the way"), withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try install("Counter", counter, new) }
        #expect(store.records == records)
        #expect(versions(counter) == ["0.0.1"])
        #expect(contents(folders.support) == ["Moons", "Staging", "moons.json"])
        #expect(contents(staging) == [])
    }

    @Test func anArchiveWithTwoMoonsIsRefused() throws {
        let both = temporary.appending(path: "Both")
        try FileManager.default.createDirectory(at: both, withIntermediateDirectories: true)
        for name in ["Counter", "Trouble"] {
            try FileManager.default.copyItem(at: sample(name), to: both.appending(path: "\(name).moon"))
        }
        let archive = temporary.appending(path: "both.zip")
        try run("/usr/bin/ditto", "-c", "-k", both.path, archive.path)
        #expect { try store.install(archive: archive, id: counter, version: old, loadedVersion: nil) } throws: {
            if case MoonError.wrongMoon = $0 { true } else { false }
        }
        #expect(store.records.isEmpty)
    }

    @Test func otherFoldersInStagingAreLeftAlone() throws {
        let other = staging.appending(path: "other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let counter = try installCopy()
        try store.remove(counter, deletingData: true)
        #expect(contents(staging) == ["other"])
        _ = MoonStore(folders: folders)
        #expect(!FileManager.default.fileExists(atPath: staging.path))
    }

    @Test func aCleanStartWritesNothing() throws {
        #expect(store.problem == nil)
        try store.applyNextVersions()
        #expect(!FileManager.default.fileExists(atPath: folders.support.path))
    }

    @Test func aLostListBringsMoonsBackOff() throws {
        try install("Counter", counter, old)
        try FileManager.default.removeItem(at: folders.list)
        let expected = [MoonRecord(id: counter, version: old, nextVersion: nil, isOn: false)]
        let recovered = MoonStore(folders: folders)
        #expect(recovered.records == expected)
        #expect(recovered.problem != nil)
        #expect(MoonStore(folders: folders).records == expected)
        #expect(MoonStore(folders: folders).problem == nil)
    }

    @Test func aRemoveThatCannotBeSavedChangesNothing() throws {
        let counter = try installCopy()
        let data = folders.data.appending(path: counter)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try Data().write(to: data.appending(path: "file"))
        let records = store.records
        try FileManager.default.removeItem(at: folders.list)
        try FileManager.default.createDirectory(at: folders.list.appending(path: "in the way"), withIntermediateDirectories: true)

        #expect(throws: (any Error).self) { try store.remove(counter, deletingData: true) }
        #expect(store.records == records)
        #expect(store.bundleURL(for: records[0]) != nil)
        #expect(contents(data) == ["file"])
        #expect(contents(staging) == [])

        try FileManager.default.removeItem(at: folders.list)
        try store.remove(counter, deletingData: true)
        #expect(store.records.isEmpty)
        #expect(versions(counter) == [])
        #expect(!FileManager.default.fileExists(atPath: data.path))
    }

    @Test func aRemoveThatCannotMoveTheDataCanBeRetried() throws {
        let counter = try installCopy()
        let data = folders.data.appending(path: counter)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: data.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: data.path) }

        #expect(throws: (any Error).self) { try store.remove(counter, deletingData: true) }
        #expect(store.records.map(\.id) == [counter])
        #expect(versions(counter) == ["0.0.1"])

        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: data.path)
        try store.remove(counter, deletingData: true)
        #expect(store.records.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: data.path))
    }

    @Test func removingKeepsDataUnlessAsked() throws {
        let id = "com.joaocasarin.orbit.store-\(UUID().uuidString)"
        let moon = try copyOfCounter(id: id)
        // macOS writes an empty settings file seconds after the domain is removed, unless `defaults` asks for it first.
        defer {
            try? Process.run(URL(filePath: "/usr/bin/defaults"), arguments: ["delete", id]).waitUntilExit()
            try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(id).plist"))
        }
        let data = folders.data.appending(path: id)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        UserDefaults(suiteName: id)?.set(3, forKey: "count")

        for deletingData in [false, true] {
            try store.install(archive: archive(of: moon), id: id, version: old, loadedVersion: nil)
            try store.install(archive: archive(of: copyOfCounter(id: id, version: "0.0.2")), id: id, version: new, loadedVersion: old)
            try store.remove(id, deletingData: deletingData)
            #expect(store.records.isEmpty)
            #expect(MoonStore(folders: folders).records.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: folders.moons.appending(path: id).path))
            #expect(FileManager.default.fileExists(atPath: data.path) == !deletingData)
            #expect(UserDefaults(suiteName: id)?.integer(forKey: "count") == (deletingData ? 0 : 3))
        }
        try store.remove(id, deletingData: true)
    }

    @Test func aRecordWithoutItsBundleIsDropped() throws {
        try install("Counter", counter, old)
        try install("Trouble", trouble, old)
        try FileManager.default.removeItem(at: folders.moons.appending(path: counter))
        #expect(MoonStore(folders: folders).records.map(\.id) == [trouble])
    }

    @Test func aDamagedListBringsMoonsBackOff() throws {
        try install("Trouble", trouble, old)
        try install("Counter", counter, old)
        try install("Counter", counter, new, loaded: old)
        try Data("{".utf8).write(to: folders.list)
        let expected = [
            MoonRecord(id: counter, version: new, nextVersion: nil, isOn: false),
            MoonRecord(id: trouble, version: old, nextVersion: nil, isOn: false),
        ]
        let recovered = MoonStore(folders: folders)
        #expect(recovered.records == expected)
        #expect(recovered.problem != nil)
        #expect(MoonStore(folders: folders).records == expected)
        #expect(MoonStore(folders: folders).problem == nil)
        #expect(try String(contentsOf: folders.support.appending(path: "moons.damaged.json"), encoding: .utf8) == "{")
    }

    @Test func aDamagedListWithoutMoonsIsStillAProblem() throws {
        try FileManager.default.createDirectory(at: folders.support, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: folders.list)
        #expect(MoonStore(folders: folders).problem != nil)
    }

    private var staging: URL { folders.support.appending(path: "Staging") }

    private func install(_ name: String, _ id: String, _ version: AppVersion, loaded: AppVersion? = nil) throws {
        let moon = version == old ? sample(name) : try copyOfCounter(id: id, version: version.description)
        try store.install(archive: archive(of: moon), id: id, version: version, loadedVersion: loaded)
    }

    private func installCopy() throws -> String {
        let id = "com.joaocasarin.orbit.store-\(UUID().uuidString)"
        try store.install(archive: archive(of: copyOfCounter(id: id)), id: id, version: old, loadedVersion: nil)
        return id
    }

    private func copyOfCounter(id: String, version: String = "0.0.1") throws -> URL {
        let folder = temporary.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: "Counter.moon")
        try FileManager.default.copyItem(at: sample("Counter"), to: copy)
        let file = copy.appending(path: "Contents/Info.plist")
        let info = try #require(NSMutableDictionary(contentsOf: file))
        info["CFBundleIdentifier"] = id
        info["CFBundleShortVersionString"] = version
        try info.write(to: file)
        return copy
    }

    private func archive(of moon: URL) throws -> URL {
        let archive = temporary.appending(path: "\(UUID().uuidString).zip")
        try run("/usr/bin/ditto", "-c", "-k", "--keepParent", moon.path, archive.path)
        return archive
    }

    private func versions(_ id: String) -> [String] {
        contents(folders.moons.appending(path: id))
    }

    private func contents(_ folder: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.sorted() ?? []
    }
}
