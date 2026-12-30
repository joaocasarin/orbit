import Foundation
import Testing
@testable import Orbit

struct CrashLogTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var reports: URL { root.appending(path: "Reports") }
    private var log: CrashLog { CrashLog(folder: root.appending(path: "Logs"), reports: reports) }
    private let date = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 14, minute: 32, second: 10))!
    private var run: LastRun {
        LastRun(end: .crash, suspect: "trouble", failedCleanUp: nil, date: date.addingTimeInterval(-3600), events: "last event\n")
    }
    private let moons = [
        (name: "Counter", record: MoonRecord(id: "counter", version: AppVersion("0.0.1")!, nextVersion: nil, isOn: true)),
        (name: "Trouble", record: MoonRecord(id: "trouble", version: AppVersion("0.0.1")!, nextVersion: nil, isOn: false)),
    ]

    private func write(_ run: LastRun, now: Date? = nil) throws -> URL {
        try log.write(run, moons: moons, orbit: "0.0.1 (1)", now: now ?? date)
    }

    private func report(_ name: String, _ text: String, modified: Date, bundle: String = "com.joaocasarin.orbit") throws {
        try FileManager.default.createDirectory(at: reports, withIntermediateDirectories: true)
        let url = reports.appending(path: name)
        try "{\"bundleID\":\"\(bundle)\"}\n\(text)".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
    }

    @Test func theLogHasWhatIsNeededToDebug() throws {
        let url = try write(run)
        #expect(url.lastPathComponent == "Orbit-2026-12-30-143210.log")
        let text = try String(contentsOf: url, encoding: .utf8)
        for part in ["Date: 2026-12-30T13:32:10", "macOS ", "Mac model: ", "Processor: ", "Orbit: 0.0.1 (1)", "Time zone: ",
                     "Counter 0.0.1, on", "Trouble 0.0.1, off", "Suspect: Trouble", "last event"] {
            #expect(text.contains(part))
        }
    }

    @Test func withoutASuspectItSaysSo() throws {
        let url = try write(LastRun(end: .freeze, suspect: nil, failedCleanUp: nil, date: .now, events: ""))
        #expect(try String(contentsOf: url, encoding: .utf8).contains("Suspect: not found"))
    }

    @Test func theLogSaysWhereItStopped() throws {
        var frozen = run
        frozen.stack = "freeze() (in Trouble)"
        let text = try String(contentsOf: write(frozen), encoding: .utf8)
        #expect(text.contains("Where it stopped:\nfreeze() (in Trouble)"))
        #expect(try !String(contentsOf: write(run), encoding: .utf8).contains("Where it stopped:"))
    }

    @Test func onlyTwentyLogsAreKept() throws {
        let urls = try (0..<25).map { try write(run, now: date.addingTimeInterval(Double($0) * 60)) }
        let kept = try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Logs").path)
        #expect(kept.sorted() == urls.suffix(20).map(\.lastPathComponent))
    }

    @Test func twoCrashesInOneSecondMakeTwoFiles() throws {
        let first = try write(run)
        let second = try write(run)
        #expect(first != second)
        #expect(second.lastPathComponent == "Orbit-2026-12-30-143210-2.log")
    }

    @Test func theOldestReportAfterTheProblemIsAttached() async throws {
        let url = try write(run)
        let problem = Date.now.addingTimeInterval(-60)
        try report("Orbit-old.ips", "old report", modified: problem.addingTimeInterval(-1))
        try report("Other-new.ips", "other name", modified: problem.addingTimeInterval(1))
        try report("Orbit-copy.ips", "other bundle", modified: problem.addingTimeInterval(1), bundle: "com.example.orbit")
        try report("Orbit-b.ips", "later report", modified: problem.addingTimeInterval(20))
        try report("Orbit-a.ips", "first report", modified: problem.addingTimeInterval(2))
        try report("Orbit-c.ips", "latest report", modified: problem.addingTimeInterval(30))
        await log.attachReport(to: url, since: problem)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("first report"))
        for other in ["old report", "other name", "other bundle", "later report", "latest report"] {
            #expect(!text.contains(other))
        }
    }

    @Test func theReportOfAnEarlierCrashOfTheSameRunIsNotAttached() async throws {
        let session = try Session(folder: root.appending(path: "Session"))
        try report("Orbit-previous.ips", "previous report", modified: .now)
        try await Task.sleep(for: .milliseconds(20))
        try Data().write(to: session.crashFile)
        try await Task.sleep(for: .milliseconds(20))
        try report("Orbit-this.ips", "this report", modified: .now)
        let found = try #require(Session.lastRun(in: root.appending(path: "Session")))
        let url = try write(found)
        await log.attachReport(to: url, since: found.date)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("this report"))
        #expect(!text.contains("previous report"))
    }
}
