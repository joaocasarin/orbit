import Foundation
import Testing
@testable import Orbit

struct EventLogTests {
    @Test func theHomeFolderIsHidden() throws {
        var lines: [String] = []
        let log = EventLog { lines.append($0) }
        log.write("Read \(NSHomeDirectory())/file")
        log.problem("Failed", source: "Trouble")
        #expect(lines.first?.hasSuffix(" orbit: Read ~/file") == true)
        #expect(lines.last?.hasSuffix(" Trouble: Failed") == true)
        let time = try #require(lines.first?.split(separator: " ").first)
        #expect(throws: Never.self) { try Date(String(time), strategy: .iso8601) }
    }
}
