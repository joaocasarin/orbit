import Foundation

final class FreezeWatch {
    private let thread: Thread

    // DispatchTime stops while the Mac sleeps, so sleeping is not a freeze.
    init(limit: Duration = .seconds(10), changed: @escaping @Sendable (Bool) -> Void) {
        let seconds = limit / .seconds(1)
        thread = Thread {
            let answered = DispatchSemaphore(value: 0)
            while !Thread.current.isCancelled {
                DispatchQueue.main.async { answered.signal() }
                if answered.wait(timeout: .now() + seconds) == .timedOut {
                    changed(true)
                    answered.wait()
                    changed(false)
                }
                Thread.sleep(forTimeInterval: min(2, seconds / 4))
            }
        }
    }

    func start() {
        thread.start()
    }

    func stop() {
        thread.cancel()
    }
}
