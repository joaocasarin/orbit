import Foundation
import Testing
@testable import Orbit

final class SessionTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let session: Session

    init() throws {
        session = try Session(folder: folder)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private var lastRun: LastRun? { Session.lastRun(in: folder) }

    private func crash(_ addresses: [UInt]) throws {
        try addresses.withUnsafeBytes { Data($0) }.write(to: session.crashFile)
    }

    @Test func aNormalQuitLeavesNothing() throws {
        session.began("start", "a")
        session.close()
        #expect(lastRun == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func closingKeepsOnlyTheReopenFile() throws {
        try Data().write(to: session.reopenFile)
        try crash([50])
        session.close()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["reopen"])
        #expect(lastRun == nil)
        _ = try Session(folder: folder)
        #expect(!FileManager.default.fileExists(atPath: session.reopenFile.path))
    }

    @Test(arguments: ["crash", "frozen", "busy"]) func theProblemIsDatedByItsMark(mark: String) throws {
        let url = folder.appending(path: mark)
        try Data("start a".utf8).write(to: url)
        let date = Date(timeIntervalSinceReferenceDate: 500)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
        #expect(lastRun?.date == date)
    }

    @Test func aForceQuitIsNotAProblem() {
        session.loaded("a", 100..<200)
        session.began("start", "a")
        session.ended()
        #expect(lastRun == nil)
    }

    @Test func theFirstAddressInsideAMoonIsTheSuspect() throws {
        session.loaded("a", 100..<200)
        session.loaded("b", 300..<400)
        session.append("hello")
        try crash([50, 350, 150])
        #expect(lastRun?.end == .crash)
        #expect(lastRun?.suspect == "b")
        #expect(lastRun?.events.contains("hello") == true)
        #expect(try #require(lastRun).date.timeIntervalSinceNow > -60)
    }

    @Test func addressesOutsideMoonsHaveNoSuspect() throws {
        session.loaded("a", 100..<200)
        try crash([50])
        #expect(lastRun?.end == .crash)
        #expect(lastRun?.suspect == nil)
    }

    @Test(arguments: [0, 5, 12]) func aShortCrashFileIsStillACrash(bytes: Int) throws {
        session.loaded("a", 0..<200)
        try Data(repeating: 255, count: bytes).write(to: session.crashFile)
        #expect(lastRun?.end == .crash)
        #expect(lastRun?.suspect == nil)
    }

    @Test func aMoonBeingStartedIsTheSuspect() {
        session.began("start", "a")
        #expect(lastRun?.end == .freeze)
        #expect(lastRun?.suspect == "a")
        #expect(lastRun?.failedCleanUp == nil)
    }

    @Test func aFreezeWhileStartingAMoonSuspectsIt() {
        session.began("start", "a")
        session.setFrozen(true)
        #expect(lastRun?.end == .freeze)
        #expect(lastRun?.suspect == "a")
    }

    @Test func aFailedCleanUpIsRemembered() throws {
        session.began("cleanUp", "a")
        try crash([50])
        #expect(lastRun?.suspect == "a")
        #expect(lastRun?.failedCleanUp == "a")
    }

    @Test func aFreezeHasNoSuspect() async {
        await Task.detached { [session] in session.setFrozen(true) }.value
        #expect(lastRun?.end == .freeze)
        #expect(lastRun?.suspect == nil)
    }

    @Test func aRecoveredFreezeIsNotAProblem() {
        session.setFrozen(true)
        session.setFrozen(false)
        #expect(lastRun == nil)
    }

    @Test func onlyRecentEventsAreKept() throws {
        for number in 1...1200 { session.append("event \(number)") }
        session.setFrozen(true)
        let lines = try #require(lastRun).events.split(separator: "\n")
        #expect(lines.count <= 1000)
        #expect(lines.count >= 500)
        #expect(lines.last == "event 1200")
    }
}
