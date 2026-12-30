import Foundation

final class Session {
    private let folder: URL
    private var lines: [String] = []

    init(folder: URL) throws {
        self.folder = folder
        let files = FileManager.default
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "images"))
        try Data().write(to: folder.appending(path: "events.log"))
    }

    var crashFile: URL { folder.appending(path: "crash") }
    var reopenFile: URL { folder.appending(path: "reopen") }

    static func lastRun(in folder: URL) -> LastRun? {
        func modified(_ name: String) -> Date? {
            try? folder.appending(path: name).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }
        let crash = try? Data(contentsOf: folder.appending(path: "crash"))
        let parts = text("busy", in: folder).split(separator: " ").map(String.init)
        let busy = parts.count == 2 ? (action: parts[0], id: parts[1]) : nil
        guard let date = modified("crash") ?? modified("frozen") ?? (busy == nil ? nil : modified("busy"))
        else { return nil }
        let images = text("images", in: folder)
        let stack = callGraph(in: folder)
        let found = if let crash { moon(at: crash, images: images) } else { stack.flatMap { moon(in: $0, images: images) } }
        return LastRun(
            end: crash != nil ? .crash : .freeze,
            suspect: found ?? busy?.id,
            failedCleanUp: busy?.action == "cleanUp" ? busy?.id : nil,
            date: date,
            events: text("events.log", in: folder),
            stack: stack
        )
    }

    private nonisolated static func text(_ name: String, in folder: URL) -> String {
        (try? Data(contentsOf: folder.appending(path: name))).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    private nonisolated static func callGraph(in folder: URL) -> String? {
        let record = text("stack", in: folder)
        guard let start = record.range(of: "Call graph:"),
              let end = record.range(of: "Binary Images:", range: start.upperBound..<record.endIndex)
        else { return nil }
        return String(record[start.lowerBound..<end.lowerBound])
    }

    private nonisolated static func moons(in images: String) -> [(id: String, range: Range<UInt>)] {
        images.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ")
            guard parts.count == 3, let start = UInt(parts[1]), let end = UInt(parts[2]), start <= end else { return nil }
            return (String(parts[0]), start..<end)
        }
    }

    private nonisolated static func moon(in stack: String, images: String) -> String? {
        let moons = moons(in: images)
        let lines = stack.split(separator: "\n").drop { !$0.contains(" Thread_") }
        let mainThread = lines.prefix(1) + lines.dropFirst().prefix { !$0.contains(" Thread_") }
        return mainThread.reversed().lazy.compactMap { line -> String? in
            guard let match = line.firstMatch(of: /\[0x([0-9a-f]+)/), let address = UInt(match.1, radix: 16) else { return nil }
            return moons.first { $0.range.contains(address) }?.id
        }.first
    }

    private static func moon(at crash: Data, images: String) -> String? {
        let moons = moons(in: images)
        return crash.withUnsafeBytes { bytes in
            for offset in stride(from: 0, to: bytes.count - 7, by: 8) {
                let address = bytes.loadUnaligned(fromByteOffset: offset, as: UInt.self)
                if let moon = moons.first(where: { $0.range.contains(address) }) { return moon.id }
            }
            return nil
        }
    }

    func catchCrashes() {
        crash_mark_install(crashFile.path)
        NSSetUncaughtExceptionHandler(markException)
    }

    func began(_ action: String, _ id: String) {
        try? Data("\(action) \(id)".utf8).write(to: folder.appending(path: "busy"))
    }

    func ended() {
        try? FileManager.default.removeItem(at: folder.appending(path: "busy"))
    }

    func loaded(_ id: String, _ range: Range<UInt>) {
        add("\(id) \(range.lowerBound) \(range.upperBound)\n", to: "images")
    }

    nonisolated func setFrozen(_ frozen: Bool) {
        let mark = folder.appending(path: "frozen")
        if frozen {
            FileManager.default.createFile(atPath: mark.path, contents: nil)
        } else {
            try? FileManager.default.removeItem(at: mark)
            try? FileManager.default.removeItem(at: folder.appending(path: "stack"))
        }
    }

    nonisolated func recordFreeze() -> String? {
        let sample = Process()
        sample.executableURL = URL(filePath: "/usr/bin/sample")
        sample.arguments = ["\(getpid())", "1", "-mayDie", "-file", folder.appending(path: "stack").path]
        sample.standardOutput = FileHandle.nullDevice
        sample.standardError = FileHandle.nullDevice
        guard (try? sample.run()) != nil else { return nil }
        sample.waitUntilExit()
        let images = Self.text("images", in: folder)
        return Self.callGraph(in: folder).flatMap { Self.moon(in: $0, images: images) }
    }

    func append(_ line: String) {
        lines += line.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        guard lines.count > 1000 else { return add("\(line)\n", to: "events.log") }
        lines = lines.suffix(500)
        let kept = lines.joined(separator: "\n") + "\n"
        try? Data(kept.utf8).write(to: folder.appending(path: "events.log"), options: .atomic)
    }

    func close() {
        let files = FileManager.default
        for name in (try? files.contentsOfDirectory(atPath: folder.path)) ?? [] where name != "reopen" {
            try? files.removeItem(at: folder.appending(path: name))
        }
        rmdir(folder.path)
    }

    private func add(_ text: String, to name: String) {
        guard let file = try? FileHandle(forWritingTo: folder.appending(path: name)) else { return }
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data(text.utf8))
    }
}

private nonisolated func markException(_ exception: NSException) {
    let frames = exception.callStackReturnAddresses.map { UnsafeMutableRawPointer(bitPattern: $0.uintValue) }
    crash_mark_write(frames, Int32(frames.count))
}
