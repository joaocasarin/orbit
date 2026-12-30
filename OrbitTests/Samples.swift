import Foundation
import Testing

func sample(_ name: String) -> URL {
    Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "\(name).moon")
}

func run(_ tool: String, _ arguments: String...) throws {
    let process = try Process.run(URL(filePath: tool), arguments: arguments)
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
}

private actor Turn {
    private var isTaken = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func take() async {
        guard isTaken else { return isTaken = true }
        await withCheckedContinuation { waiting.append($0) }
    }

    func give() {
        if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
    }
}

struct OneDownloadAtATime: SuiteTrait, TestTrait, TestScoping {
    private static let turn = Turn()

    var isRecursive: Bool { true }

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @Sendable @concurrent () async throws -> Void
    ) async throws {
        guard testCase != nil else { return try await function() }
        await Self.turn.take()
        do {
            try await function()
        } catch {
            await Self.turn.give()
            throw error
        }
        await Self.turn.give()
    }
}

extension Trait where Self == OneDownloadAtATime {
    static var oneDownloadAtATime: Self { Self() }
}
