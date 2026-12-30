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

    private var stack: URL { folder.appending(path: "stack") }

    private func freeze(_ record: String) throws {
        try record.write(to: stack, atomically: true, encoding: .utf8)
        session.setFrozen(true)
    }

    private let sample = """
        Call graph:
            855 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)
            + 855 main  (in Orbit) + 136  [0x32]
            +   855 freeze()  (in Trouble) + 168  [0x15e]
            855 Thread_2
              855 work()  (in Counter) + 8  [0x96]

        Binary Images:
        """

    @Test func theMoonDeepestInTheMainThreadIsTheSuspect() throws {
        session.loaded("a", 100..<200)
        session.loaded("b", 300..<400)
        try freeze(sample)
        #expect(lastRun?.end == .freeze)
        #expect(lastRun?.suspect == "b")
        #expect(lastRun?.stack?.contains("freeze()") == true)
        #expect(lastRun?.stack?.contains("Binary Images") == false)
    }

    @Test func theBusiestPathNamesTheMoon() throws {
        session.loaded("a", 100..<200)
        session.loaded("b", 300..<400)
        try freeze("""
            Call graph:
                759 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)
                + 759 main  (in Orbit) + 96  [0x32]
                +   737 loop()  (in Counter) + 20  [0x96]
                +   ! 737 work()  (in Counter) + 24,32  [0x97,0x98]
                +   !   : 700 spin()  (in Counter) + 8  [0x99]
                +   !   : | 700 usleep  (in libsystem_c.dylib) + 68  [0x1000]
                +   22 loop()  (in Counter) + 24  [0x9a]
                +     22 post()  (in Orbit) + 20  [0x33]
                +       22 observe()  (in Trouble) + 24  [0x15e]

            Binary Images:
            """)
        #expect(lastRun?.suspect == "a")
    }

    @Test func aCrashDoesNotShowAnEarlierFreeze() throws {
        session.loaded("b", 300..<400)
        try freeze(sample)
        try crash([50])
        #expect(lastRun?.end == .crash)
        #expect(lastRun?.suspect == nil)
        #expect(lastRun?.stack == nil)
    }

    @Test func aMoonInAnotherThreadIsNotTheSuspect() throws {
        session.loaded("a", 100..<200)
        try freeze(sample)
        #expect(lastRun?.suspect == nil)
    }

    @Test(arguments: ["", "Call graph:"]) func aCutRecordIsStillAFreeze(text: String) throws {
        session.loaded("a", 0..<1000)
        try freeze(text)
        #expect(lastRun?.end == .freeze)
        #expect(lastRun?.suspect == nil)
    }

    @Test func aFreezeIsRecorded() async throws {
        let id = await Task.detached { [session] in session.recordFreeze() }.value
        #expect(id == nil)
        let record = try String(contentsOf: stack, encoding: .utf8)
        #expect(record.contains("com.apple.main-thread") || record.contains("Main Thread"))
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

    @Test func aRecoveredFreezeIsNotAProblem() throws {
        try freeze(sample)
        session.setFrozen(false)
        #expect(lastRun == nil)
        #expect(!FileManager.default.fileExists(atPath: stack.path))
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
