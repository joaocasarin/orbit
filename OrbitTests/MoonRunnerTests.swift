import AppKit
import Testing
@testable import Orbit

@Suite(.serialized) final class MoonRunnerTests {
    private let counter = "com.joaocasarin.orbit.counter"
    private let trouble = "com.joaocasarin.orbit.trouble"
    private let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let dataFolder: URL
    private let runner: MoonRunner
    private var saved: [String: [String: Any]] = [:]

    init() throws {
        dataFolder = temporary.appending(path: "Data")
        runner = MoonRunner(dataFolder: dataFolder, log: { _, _ in })
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        for id in [counter, trouble] { saved[id] = UserDefaults.standard.persistentDomain(forName: id) }
        removeSettings()
    }

    isolated deinit {
        runner.stopAll()
        removeSettings()
        for (id, settings) in saved { UserDefaults.standard.setPersistentDomain(settings, forName: id) }
        try? FileManager.default.removeItem(at: temporary)
    }

    @Test func runsAMoonAndKeepsItsSettings() throws {
        UserDefaults(suiteName: counter)?.set(3, forKey: "count")
        try runner.start(sample("Counter"))
        #expect(runner.isRunning(counter))
        #expect(runner.loadedVersion(of: counter) == AppVersion("0.0.1"))
        #expect(runner.viewController(for: counter) != nil)
        runner.stop(counter)
        #expect(!runner.isRunning(counter))
        #expect(runner.viewController(for: counter) == nil)
        try runner.start(sample("Counter"))
        #expect(runner.isRunning(counter))
        #expect(UserDefaults(suiteName: counter)?.integer(forKey: "count") == 3)
    }

    @Test func keepsOneViewControllerPerRun() throws {
        try runner.start(sample("Counter"))
        let first = try #require(runner.viewController(for: counter))
        #expect(runner.viewController(for: counter) === first)
        runner.stop(counter)
        try runner.start(sample("Counter"))
        let next = try #require(runner.viewController(for: counter))
        #expect(next !== first)
    }

    @Test func tellsWhatRunsAndWhereTheCodeIs() throws {
        var events: [String] = []
        var ranges: [Range<UInt>] = []
        runner.willRun = { events.append("\($0) \($1)") }
        runner.didRun = { events.append("done") }
        runner.didLoad = { _, range in
            events.append("loaded")
            ranges.append(range)
        }
        try runner.start(sample("Trouble"))
        try runner.start(sample("Trouble"))
        #expect(events == ["start \(trouble)", "loaded", "done"])
        let range = try #require(ranges.first)
        let code: AnyClass = try #require(NSClassFromString("TroubleMoon"))
        let method = try #require(class_getMethodImplementation(code, NSSelectorFromString("start")))
        #expect(range.contains(UInt(bitPattern: unsafeBitCast(method, to: Int.self))))
    }

    @Test func aMoonLeavesNoTraceWhenItStops() throws {
        let trace = dataFolder.appending(path: "\(trouble)/trace")
        try runner.start(sample("Trouble"))
        #expect(FileManager.default.fileExists(atPath: trace.path))
        runner.stopAll()
        #expect(!FileManager.default.fileExists(atPath: trace.path))
    }

    @Test func cleanUpUndoesWithoutStarting() throws {
        let trace = dataFolder.appending(path: "\(trouble)/trace")
        try FileManager.default.createDirectory(at: trace.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: trace)
        var actions: [String] = []
        runner.willRun = { action, _ in actions.append(action) }
        try runner.cleanUp(sample("Trouble"))
        #expect(!FileManager.default.fileExists(atPath: trace.path))
        #expect(!runner.isRunning(trouble))
        #expect(actions == ["cleanUp"])
    }

    @Test func aMoonWithoutAClassThrows() throws {
        let moon = try copyOfCounter(removingKey: "NSPrincipalClass")
        #expect { try runner.start(moon) } throws: {
            if case MoonError.noPrincipalClass = $0 { true } else { false }
        }
        #expect(Bundle(url: moon)?.isLoaded == false)
    }

    @Test func codeThatIsNotAMoonStaysLoaded() throws {
        let name = "Stranger\(UUID().uuidString.replacing("-", with: ""))"
        let moon = try copyOfCounter(setting: "NSPrincipalClass", to: name, code: """
            #import <Foundation/Foundation.h>
            @interface \(name) : NSObject
            @end
            @implementation \(name)
            - (void)ping {}
            @end
            """)
        var events: [String] = []
        var ranges: [Range<UInt>] = []
        runner.willRun = { action, _ in events.append(action) }
        runner.didRun = { events.append("done") }
        runner.didLoad = { _, range in
            events.append("loaded")
            ranges.append(range)
        }
        let refused: (any Error) -> Bool = { if case MoonError.noPrincipalClass = $0 { true } else { false } }

        #expect { try runner.start(moon) } throws: { refused($0) }
        #expect(events == ["start", "loaded", "done"])
        #expect(runner.loadedVersion(of: "com.joaocasarin.orbit.copy") == AppVersion("0.0.1"))
        let code: AnyClass = try #require(NSClassFromString(name))
        let method = try #require(class_getMethodImplementation(code, NSSelectorFromString("ping")))
        #expect(ranges.first?.contains(UInt(bitPattern: unsafeBitCast(method, to: Int.self))) == true)

        let next = try copyOfCounter(setting: "CFBundleShortVersionString", to: "0.0.2")
        #expect { try runner.start(next) } throws: { refused($0) }
        #expect { try runner.cleanUp(next) } throws: { refused($0) }
        #expect(Bundle(url: next)?.isLoaded == false)
        #expect(events.count == 3)
    }

    @Test func anUnknownContractThrows() throws {
        let moon = try copyOfCounter(setting: "OrbitContract", to: 99)
        runner.willRun = { _, _ in Issue.record("a refused moon never runs") }
        #expect { try runner.start(moon) } throws: {
            if case MoonError.unsupportedContract(99) = $0 { true } else { false }
        }
        #expect(Bundle(url: moon)?.isLoaded == false)
    }

    @Test(arguments: ["com.example.counter", "com.joaocasarin.orbit.", "com.joaocasarin.orbit.a/../../b"])
    func anIDOutsideOrbitThrows(id: String) throws {
        let moon = try copyOfCounter(setting: "CFBundleIdentifier", to: id)
        #expect(throws: MoonError.self) { try MoonInfo(bundle: #require(Bundle(url: moon))) }
    }

    @Test func readsInfoAndNeverShrinksTheScreen() throws {
        let moon = try copyOfCounter(setting: "OrbitScreenWidth", to: 100)
        let info = try MoonInfo(bundle: #require(Bundle(url: moon)))
        #expect(info.name == "Counter")
        #expect(info.summary == "Counts how many times you click")
        #expect(info.permissions == [])
        #expect(info.screenSize == CGSize(width: 380, height: 460))
    }

    private func copyOfCounter(removingKey: String? = nil, setting key: String? = nil, to value: Any? = nil, code: String? = nil) throws -> URL {
        let copy = temporary.appending(path: "\(UUID().uuidString).moon")
        try FileManager.default.copyItem(at: sample("Counter"), to: copy)
        let file = copy.appending(path: "Contents/Info.plist")
        var info = try #require(NSDictionary(contentsOf: file) as? [String: Any])
        info["CFBundleIdentifier"] = "com.joaocasarin.orbit.copy"
        if let removingKey { info[removingKey] = nil }
        if let key { info[key] = value }
        try (info as NSDictionary).write(to: file)
        if let code {
            let source = temporary.appending(path: "\(UUID().uuidString).m")
            try code.write(to: source, atomically: true, encoding: .utf8)
            let executable = copy.appending(path: "Contents/MacOS/Counter")
            try run("/usr/bin/xcrun", "clang", "-bundle", "-framework", "Foundation", "-o", executable.path, source.path)
        }
        try run("/usr/bin/codesign", "-s", "-", "-f", copy.path)
        return copy
    }

    private func removeSettings() {
        for id in [counter, trouble] { UserDefaults.standard.removePersistentDomain(forName: id) }
    }
}
