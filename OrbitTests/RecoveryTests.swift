import Foundation
import Testing
@testable import Orbit

struct RecoveryTests {
    private func records(_ moons: (String, Bool)...) -> [MoonRecord] {
        moons.map { MoonRecord(id: $0.0, version: AppVersion("0.0.1")!, nextVersion: nil, isOn: $0.1) }
    }

    private func run(suspect: String?, failedCleanUp: String? = nil) -> LastRun {
        LastRun(end: .crash, suspect: suspect, failedCleanUp: failedCleanUp, date: .now, events: "")
    }

    @Test func onlyTheSuspectIsTurnedOff() {
        let recovery = Recovery.after(run(suspect: "b"), records: records(("a", true), ("b", true)))
        #expect(recovery == Recovery(turnOff: ["b"], cleanUp: ["b"], suspect: "b"))
    }

    @Test func withoutASuspectAllAreTurnedOff() {
        let recovery = Recovery.after(run(suspect: nil), records: records(("a", true), ("b", true), ("c", false)))
        #expect(recovery == Recovery(turnOff: ["a", "b"], cleanUp: ["a", "b"], suspect: nil))
    }

    @Test func aFailedCleanUpIsNotRepeated() {
        let recovery = Recovery.after(run(suspect: "a", failedCleanUp: "a"), records: records(("a", true)))
        #expect(recovery == Recovery(turnOff: ["a"], cleanUp: [], suspect: "a"))
    }
}
