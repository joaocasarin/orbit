import Foundation
import Testing
@testable import Orbit

struct AppVersionTests {
    @Test func comparesByNumber() throws {
        #expect(try #require(AppVersion("0.0.10")) > #require(AppVersion("0.0.9")))
        #expect(AppVersion("0.2") == AppVersion("0.2.0"))
        #expect(AppVersion("1.x") == nil)
        #expect(AppVersion("") == nil)
        #expect(AppVersion("1..0") == nil)
        #expect(AppVersion("-1") == nil)
    }

    @Test func equalVersionsHashAlike() throws {
        #expect(Set([try #require(AppVersion("0.2")), try #require(AppVersion("0.2.0"))]).count == 1)
    }

    @Test func isCodedAsAString() throws {
        let data = try JSONEncoder().encode([try #require(AppVersion("0.0.10"))])
        #expect(String(decoding: data, as: UTF8.self) == #"["0.0.10"]"#)
        #expect(try JSONDecoder().decode([AppVersion].self, from: data) == [AppVersion("0.0.10")])
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([AppVersion].self, from: Data(#"["x"]"#.utf8)) }
    }
}
