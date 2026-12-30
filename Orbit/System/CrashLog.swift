import Foundation

struct CrashLog {
    let folder: URL
    let reports: URL

    private let files = FileManager.default

    func write(_ run: LastRun, moons: [(name: String, record: MoonRecord)], orbit: String, now: Date) throws -> URL {
        let suspect = moons.first { $0.record.id == run.suspect }?.name ?? run.suspect ?? "not found"
        let installed = moons.map { "\($0.name) \($0.record.version), \($0.record.isOn ? "on" : "off")" }
        let text = """
            Date: \(run.date.ISO8601Format(.init(timeZone: .current)))
            Time zone: \(TimeZone.current.identifier)
            macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
            Mac model: \(system("hw.model"))
            Processor: \(system("machdep.cpu.brand_string"))
            Orbit: \(orbit)
            Problem: \(run.end)
            Suspect: \(suspect)

            Moons:
            \(installed.joined(separator: "\n"))

            Last events:
            \(run.events)
            \(run.stack.map { "\nWhere it stopped:\n\($0)" } ?? "")
            """
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd-HHmmss"
        let name = "Orbit-\(stamp.string(from: now))"
        var url = folder.appending(path: "\(name).log")
        var number = 2
        while files.fileExists(atPath: url.path) {
            url = folder.appending(path: "\(name)-\(number).log")
            number += 1
        }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        prune()
        return url
    }

    func attachReport(to log: URL, since: Date) async {
        for _ in 0..<30 {
            if let text = report(since: since),
               let file = try? FileHandle(forWritingTo: log) {
                defer { try? file.close() }
                _ = try? file.seekToEnd()
                try? file.write(contentsOf: Data("\nmacOS crash report:\n".utf8) + text)
                return
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func report(since: Date) -> Data? {
        let found = (try? files.contentsOfDirectory(at: reports, includingPropertiesForKeys: nil)) ?? []
        let newer = found.compactMap { url -> (url: URL, date: Date)? in
            guard url.lastPathComponent.hasPrefix("Orbit-"), url.pathExtension == "ips",
                  let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  date > since
            else { return nil }
            return (url, date)
        }
        return newer.sorted { $0.date < $1.date }.lazy.compactMap { report -> Data? in
            guard let text = try? Data(contentsOf: report.url), let header = text.split(separator: 10, maxSplits: 1).first,
                  let fields = try? JSONSerialization.jsonObject(with: header) as? [String: Any],
                  fields["bundleID"] as? String == Bundle.main.bundleIdentifier
            else { return nil }
            return text
        }.first
    }

    private func prune() {
        let logs = ((try? files.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasPrefix("Orbit-") && $0.hasSuffix(".log") }
        for name in logs.sorted().dropLast(20) {
            try? files.removeItem(at: folder.appending(path: name))
        }
    }

    private func system(_ name: String) -> String {
        var size = 0
        sysctlbyname(name, nil, &size, nil, 0)
        var value = [UInt8](repeating: 0, count: size)
        sysctlbyname(name, &value, &size, nil, 0)
        return String(decoding: value.prefix { $0 != 0 }, as: UTF8.self)
    }
}
