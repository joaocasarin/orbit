import Testing
@testable import Orbit

@Test func rowTexts() throws {
    let v2 = try #require(AppVersion("0.0.2")), orbit = try #require(AppVersion("0.2.0"))
    #expect(RowState.available.buttonTitle == "Download")
    #expect(RowState.newVersion(v2).buttonTitle == "Download 0.0.2")
    #expect(RowState.readyAfterReopening.extraLine == "Ready after reopening")
    #expect(RowState.requiresOrbit(orbit, for: nil).extraLine == "Requires Orbit 0.2.0")
    #expect(RowState.requiresOrbit(orbit, for: v2).extraLine == "0.0.2 requires Orbit 0.2.0")
    #expect(RowState.requiresOrbit(orbit, for: nil).buttonTitle == "Get Orbit")
    #expect(RowState.failed.extraLine == "Download failed")
    #expect(RowState.failed.buttonTitle == "Try Again")
    #expect(RowState.installed.buttonTitle == nil)
}
