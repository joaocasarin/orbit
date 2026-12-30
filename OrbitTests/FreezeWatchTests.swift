import Foundation
import Synchronization
import Testing
@testable import Orbit

final class FreezeWatchTests {
    private let changes = Mutex<[Bool]>([])

    @Test func aBlockedMainThreadIsNoticedAndForgotten() async throws {
        let watch = FreezeWatch(limit: .milliseconds(200)) { [self] frozen in changes.withLock { $0.append(frozen) } }
        watch.start()
        defer { watch.stop() }
        try await Task.sleep(for: .milliseconds(100))
        usleep(500_000)
        try await Task.sleep(for: .milliseconds(500))
        #expect(changes.withLock { Array($0.prefix(2)) } == [true, false])
    }
}
