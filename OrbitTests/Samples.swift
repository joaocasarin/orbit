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

@Suite(.serialized) struct DownloadTests {}
