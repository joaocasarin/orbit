import Testing
@testable import Orbit

struct LaunchReasonTests {
    @Test func argumentsWinOverLogin() {
        #expect(LaunchReason.current(arguments: ["Orbit"], startedAsLoginItem: false) == .hand)
        #expect(LaunchReason.current(arguments: ["Orbit"], startedAsLoginItem: true) == .login)
        #expect(LaunchReason.current(arguments: ["Orbit", "--after-crash"], startedAsLoginItem: true) == .crash)
        #expect(LaunchReason.current(arguments: ["Orbit", "--reopened"], startedAsLoginItem: false) == .reopened)
    }
}
