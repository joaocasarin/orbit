import Foundation
import Testing

func sample(_ name: String) -> URL {
    if name == "Trouble" { ignoreBreakingSettings() }
    return Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "\(name).moon")
}

// The test host reads the real settings of the sample moons. The argument domain wins over them and is never saved.
private func ignoreBreakingSettings() {
    let defaults = UserDefaults.standard
    var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
    arguments.merge(["crashAtStart": false, "freezeAtStart": false]) { $1 }
    defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
    defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
}

func run(_ tool: String, _ arguments: String...) throws {
    let process = try Process.run(URL(filePath: tool), arguments: arguments)
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
}

@Suite(.serialized) struct DownloadTests {}
