import Foundation
import Testing
@testable import Orbit

struct CrashLogTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var reports: URL { root.appending(path: "Reports") }
    private var log: CrashLog { CrashLog(folder: root.appending(path: "Logs"), reports: reports) }
    private let date = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 14, minute: 32, second: 10))!
    private let run = LastRun(end: .crash, suspect: "trouble", failedCleanUp: nil, started: .now, events: "last event\n")
    private let moons = [
        (name: "Counter", record: MoonRecord(id: "counter", version: AppVersion("0.0.1")!, nextVersion: nil, isOn: true)),
        (name: "Trouble", record: MoonRecord(id: "trouble", version: AppVersion("0.0.1")!, nextVersion: nil, isOn: false)),
    ]

    private func write(_ run: LastRun, now: Date? = nil) throws -> URL {
        try log.write(run, moons: moons, orbit: "0.0.1 (1)", now: now ?? date)
    }

    private func report(_ name: String, _ text: String, modified: Date) throws {
        try FileManager.default.createDirectory(at: reports, withIntermediateDirectories: true)
        let url = reports.appending(path: name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
    }

    @Test func theLogHasWhatIsNeededToDebug() throws {
        let url = try write(run)
        #expect(url.lastPathComponent == "Orbit-2026-12-30-143210.log")
        let text = try String(contentsOf: url, encoding: .utf8)
        for part in ["2026-12-30T14:32:10", "macOS ", "Mac model: ", "Processor: ", "Orbit: 0.0.1 (1)", "Time zone: ",
                     "Counter 0.0.1, on", "Trouble 0.0.1, off", "Suspect: Trouble", "last event"] {
            #expect(text.contains(part))
        }
    }

    @Test func withoutASuspectItSaysSo() throws {
        let url = try write(LastRun(end: .freeze, suspect: nil, failedCleanUp: nil, started: .now, events: ""))
        #expect(try String(contentsOf: url, encoding: .utf8).contains("Suspect: not found"))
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

    @Test func theReportIsAttached() async throws {
        let url = try write(run)
        let since = Date.now.addingTimeInterval(-60)
        try report("Orbit-old.ips", "old report", modified: since.addingTimeInterval(-60))
        try report("Other-new.ips", "other report", modified: .now)
        try report("Orbit-new.ips", "new report", modified: .now)
        await log.attachReport(to: url, since: since)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("new report"))
        #expect(!text.contains("old report"))
        #expect(!text.contains("other report"))
    }
}
