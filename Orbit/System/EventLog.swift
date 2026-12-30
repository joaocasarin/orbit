import Foundation
import OSLog

final class EventLog {
    private let append: (String) -> Void

    init(append: @escaping (String) -> Void) {
        self.append = append
    }

    func write(_ message: String, source: String = "orbit") {
        record(message, source, .default)
    }

    func problem(_ message: String, source: String = "orbit") {
        record(message, source, .error)
    }

    private func record(_ message: String, _ source: String, _ level: OSLogType) {
        append(Self.report(message, source, level))
    }

    @discardableResult
    nonisolated static func report(_ message: String, _ source: String = "orbit", _ level: OSLogType = .error) -> String {
        let line = "\(Date.now.ISO8601Format(.init(timeZone: .current))) \(source): \(message)"
            .replacingOccurrences(of: NSHomeDirectory(), with: "~")
        Logger.orbit.log(level: level, "\(line, privacy: .public)")
        try? FileHandle.standardError.write(contentsOf: Data("\(line)\n".utf8))
        return line
    }
}
