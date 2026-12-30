import CryptoKit
import Foundation

extension Error {
    var isOffline: Bool {
        switch (self as? URLError)?.code {
        case .notConnectedToInternet?, .networkConnectionLost?, .dataNotAllowed?: true
        default: false
        }
    }
}

final class CatalogClient {
    private let url: URL
    private let key: Data
    private let session: URLSession
    private let log: EventLog
    private let maximumDownload: Int64

    init(url: URL, key: Data, session: URLSession, log: EventLog, maximumDownload: Int64 = 200_000_000) {
        self.maximumDownload = maximumDownload
        self.url = url
        self.key = key
        self.session = session
        self.log = log
    }

    func fetch() async throws -> Catalog {
        try await logged("catalog", from: url) { check in
            let (bytes, response) = try await session.bytes(for: request(url))
            defer { bytes.task.cancel() }
            try check(response)
            let file = temporaryFile()
            defer { try? FileManager.default.removeItem(at: file) }
            let size = response.expectedContentLength
            _ = try await Self.save(bytes, of: size, upTo: 10_000_000, to: file) { _ in }
            return try Catalog(signed: Data(contentsOf: file), key: key)
        }
    }

    func download(_ moon: CatalogMoon, progress: @escaping @MainActor (Double) -> Void) async throws -> URL {
        try await logged("\(moon.id) \(moon.version)", from: moon.download) { check in
            let (bytes, response) = try await session.bytes(for: request(moon.download))
            defer { bytes.task.cancel() }
            try check(response)
            let file = temporaryFile()
            do {
                let size = response.expectedContentLength
                let sha256 = try await Self.save(bytes, of: size, upTo: maximumDownload, to: file, progress: progress)
                guard sha256 == moon.sha256 else { throw MoonError.badChecksum }
                try Task.checkCancellation()
            } catch {
                try? FileManager.default.removeItem(at: file)
                throw error
            }
            progress(1)
            return file
        }
    }

    private func request(_ url: URL) -> URLRequest {
        URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    }

    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "moon-\(UUID().uuidString)")
    }

    private func logged<Value>(
        _ purpose: String,
        from url: URL,
        _ work: (_ check: (URLResponse) throws -> Void) async throws -> Value
    ) async throws -> Value {
        let start = ContinuousClock.now
        var status: String?
        func line(_ results: String?...) -> String {
            let time = (ContinuousClock.now - start) / .milliseconds(1)
            return "\(url.host() ?? "?") \(purpose): \(results.compactMap(\.self).joined(separator: ", ")), \(Int(time)) ms"
        }
        do {
            let value = try await work { response in
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                status = "status \(code)"
                guard code == 200 else { throw URLError(.badServerResponse) }
            }
            log.write(line(status))
            return value
        } catch {
            log.problem(line(status, (error as? URLError)?.localizedDescription ?? "\(error)"))
            throw error
        }
    }

    @concurrent private nonisolated static func save(
        _ bytes: URLSession.AsyncBytes, of size: Int64, upTo limit: Int64, to file: URL,
        progress: @MainActor (Double) -> Void
    ) async throws -> String {
        let tooLarge = URLError(.dataLengthExceedsMaximum)
        guard size <= limit else { throw tooLarge }
        try Data().write(to: file)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        var hash = SHA256()
        var buffer: [UInt8] = []
        var written: Int64 = 0
        func flush() throws {
            written += Int64(buffer.count)
            guard written <= limit else { throw tooLarge }
            try handle.write(contentsOf: buffer)
            hash.update(data: buffer)
            buffer.removeAll(keepingCapacity: true)
        }
        for try await byte in bytes {
            buffer.append(byte)
            guard buffer.count == 65_536 else { continue }
            try flush()
            if written < size { await progress(Double(written) / Double(size)) }
        }
        try flush()
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
