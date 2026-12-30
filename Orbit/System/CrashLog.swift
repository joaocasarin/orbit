import Foundation

struct CrashLog {
    let folder: URL
    let reports: URL

    private let files = FileManager.default

    func write(_ run: LastRun, moons: [(name: String, record: MoonRecord)], orbit: String, now: Date) throws -> URL {
        let suspect = moons.first { $0.record.id == run.suspect }?.name ?? run.suspect ?? "not found"
        let installed = moons.map { "\($0.name) \($0.record.version), \($0.record.isOn ? "on" : "off")" }
        let text = """
            Date: \(now.ISO8601Format(.init(timeZone: .current)))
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
            if let report = report(since: since), let text = try? Data(contentsOf: report),
               let file = try? FileHandle(forWritingTo: log) {
                defer { try? file.close() }
                _ = try? file.seekToEnd()
                try? file.write(contentsOf: Data("\nmacOS crash report:\n".utf8) + text)
                return
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func report(since: Date) -> URL? {
        let found = (try? files.contentsOfDirectory(at: reports, includingPropertiesForKeys: nil)) ?? []
        return found.first {
            let name = $0.lastPathComponent
            guard name.hasPrefix("Orbit-"), name.hasSuffix(".ips") else { return false }
            let modified = try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            return modified.map { $0 > since } ?? false
        }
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
