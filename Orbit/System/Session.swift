import Foundation

final class Session {
    private let folder: URL
    private var lines: [String] = []

    init(folder: URL, orbit: String) throws {
        self.folder = folder
        let files = FileManager.default
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "images"))
        try Data().write(to: folder.appending(path: "events.log"))
        append("Orbit \(orbit)")
    }

    var crashFile: URL { folder.appending(path: "crash") }
    var reopenFile: URL { folder.appending(path: "reopen") }

    static func lastRun(in folder: URL) -> LastRun? {
        func text(_ name: String) -> String {
            (try? Data(contentsOf: folder.appending(path: name))).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
        let crash = try? Data(contentsOf: folder.appending(path: "crash"))
        let frozen = FileManager.default.fileExists(atPath: folder.appending(path: "frozen").path)
        let parts = text("busy").split(separator: " ").map(String.init)
        let busy = parts.count == 2 ? (action: parts[0], id: parts[1]) : nil
        guard crash != nil || frozen || busy != nil,
              let started = try? folder.appending(path: "images").resourceValues(forKeys: [.creationDateKey]).creationDate
        else { return nil }
        return LastRun(
            end: crash != nil ? .crash : .freeze,
            suspect: crash.flatMap { moon(at: $0, images: text("images")) } ?? busy?.id,
            failedCleanUp: busy?.action == "cleanUp" ? busy?.id : nil,
            started: started,
            events: text("events.log")
        )
    }

    // The crash file holds raw addresses and may end in the middle of one.
    private static func moon(at crash: Data, images: String) -> String? {
        let moons = images.split(separator: "\n").compactMap { line -> (id: String, range: Range<UInt>)? in
            let parts = line.split(separator: " ")
            guard parts.count == 3, let start = UInt(parts[1]), let end = UInt(parts[2]), start <= end else { return nil }
            return (String(parts[0]), start..<end)
        }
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
        }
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
