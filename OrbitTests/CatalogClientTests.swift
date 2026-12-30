import CryptoKit
import Foundation
import Synchronization
import Testing
@testable import Orbit

nonisolated final class Stub: URLProtocol, @unchecked Sendable {
    struct Answer {
        var status = 200
        var chunks: [Data] = []
        var sendsSize = true
        var error: URLError.Code?
        var hangs = false
    }

    static let answers = Mutex<[String: Answer]>([:])
    static let requests = Mutex<[String]>([])

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Stub.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let host = request.url!.host()!
        let address = host + request.url!.path()
        Self.requests.withLock { $0.append(address) }
        let answer = Self.answers.withLock { $0[address] ?? $0[host] } ?? Answer(status: 404)
        if let error = answer.error {
            let failing = [NSURLErrorFailingURLStringErrorKey: request.url!.absoluteString]
            client?.urlProtocol(self, didFailWithError: URLError(error, userInfo: failing))
            return
        }
        let size = answer.chunks.reduce(0) { $0 + $1.count }
        let response = HTTPURLResponse(
            url: request.url!, statusCode: answer.status, httpVersion: nil,
            headerFields: answer.sendsSize ? ["Content-Length": "\(size)"] : [:]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for chunk in answer.chunks {
            client?.urlProtocol(self, didLoad: chunk)
            Thread.sleep(forTimeInterval: 0.05)
        }
        if !answer.hangs { client?.urlProtocolDidFinishLoading(self) }
    }
}

private final class Lines {
    var all: [String] = []
}

private let chunks = (0..<4).map { Data(repeating: $0, count: 200_000) }
private let checksum = SHA256.hash(data: chunks.reduce(Data(), +)).map { String(format: "%02x", $0) }.joined()

private func client(
    _ answer: Stub.Answer, lines: Lines = Lines(), maximumDownload: Int64 = 200_000_000
) -> CatalogClient {
    Stub.answers.withLock { $0["example.com"] = answer }
    return CatalogClient(
        url: URL(string: "https://example.com/catalog.json?token=secret")!,
        key: signingKey.publicKey.rawRepresentation,
        session: Stub.session(),
        log: EventLog { lines.all.append($0) },
        maximumDownload: maximumDownload
    )
}

private func moon(sha256: String = checksum) throws -> CatalogMoon {
    let data = try signed(["moons": [entry("a", ["sha256": sha256])]])
    return try #require(try Catalog(signed: data, key: signingKey.publicKey.rawRepresentation).moons.first)
}

func downloads() throws -> Set<String> {
    let files = try FileManager.default.contentsOfDirectory(atPath: NSTemporaryDirectory())
    return Set(files.filter { $0.hasPrefix("moon-") })
}

extension DownloadTests {
    @Suite struct CatalogClientTests {
        @Test func aCatalogIsFetched() async throws {
            let data = try signed(["moons": [entry("a")]])
            let catalog = try await client(.init(chunks: [data])).fetch()
            #expect(catalog.moons.map(\.name) == ["a"])
        }

        @Test(.timeLimit(.minutes(1))) func anEndlessCatalogIsRefused() async throws {
            let before = try downloads()
            let client = client(.init(chunks: [Data(count: 10_100_000)], sendsSize: false, hangs: true))
            await #expect { try await client.fetch() } throws: { ($0 as? URLError)?.code == .dataLengthExceedsMaximum }
            #expect(try downloads() == before)
        }

        @Test(.timeLimit(.minutes(1))) func anEndlessDownloadIsRefused() async throws {
            let before = try downloads()
            let client = client(.init(chunks: chunks, sendsSize: false, hangs: true), maximumDownload: 100_000)
            let moon = try moon()
            await #expect { try await client.download(moon) { _ in } } throws: {
                ($0 as? URLError)?.code == .dataLengthExceedsMaximum
            }
            #expect(try downloads() == before)
        }

        @Test(.timeLimit(.minutes(1))) func anAnnouncedOversizeIsRefusedAtOnce() async throws {
            let client = client(.init(chunks: chunks, hangs: true), maximumDownload: 100_000)
            let moon = try moon()
            await #expect { try await client.download(moon) { _ in } } throws: {
                ($0 as? URLError)?.code == .dataLengthExceedsMaximum
            }
        }

        @Test func aDownloadGivesTheCheckedFile() async throws {
            let file = try await client(.init(chunks: chunks)).download(moon()) { _ in }
            defer { try? FileManager.default.removeItem(at: file) }
            #expect(try Data(contentsOf: file) == chunks.reduce(Data(), +))
        }

        @Test func aWrongChecksumIsRefused() async throws {
            let before = try downloads()
            let client = client(.init(chunks: chunks))
            let wrong = try moon(sha256: "00")
            await #expect { try await client.download(wrong) { _ in } } throws: {
                if case MoonError.badChecksum = $0 { true } else { false }
            }
            #expect(try downloads() == before)
        }

        @Test func aFailedDownloadLeavesNothing() async throws {
            let before = try downloads()
            let client = client(.init(status: 404, chunks: chunks))
            let moon = try moon()
            await #expect(throws: URLError.self) { try await client.download(moon) { _ in } }
            #expect(try downloads() == before)
        }

        @Test(.timeLimit(.minutes(1))) func aCancelledDownloadStops() async throws {
            let before = try downloads()
            let client = client(.init(chunks: chunks, hangs: true))
            let moon = try moon()
            let download = Task { try await client.download(moon) { _ in } }
            try await Task.sleep(for: .milliseconds(500))
            download.cancel()
            await #expect(throws: (any Error).self) { try await download.value }
            try await Task.sleep(for: .milliseconds(200))
            #expect(try downloads() == before)
        }

        @Test func progressReachesOne() async throws {
            var values: [Double] = []
            let file = try await client(.init(chunks: chunks)).download(moon()) { values.append($0) }
            try? FileManager.default.removeItem(at: file)
            #expect(values.count > 1)
            #expect(values == values.sorted())
            #expect(values.last == 1)
        }

        @Test func noProgressWithoutASize() async throws {
            var values: [Double] = []
            let answer = Stub.Answer(chunks: chunks, sendsSize: false)
            let file = try await client(answer).download(moon()) { values.append($0) }
            try? FileManager.default.removeItem(at: file)
            #expect(values == [1])
        }

        @Test func offlineIsToldApart() async {
            let offline = client(.init(error: .notConnectedToInternet))
            await #expect { try await offline.fetch() } throws: { $0.isOffline }
            let broken = client(.init(status: 500))
            await #expect { try await broken.fetch() } throws: { !$0.isOffline }
        }

        @Test func connectionsAreLogged() async throws {
            let lines = Lines()
            _ = try await client(.init(chunks: [signed(["moons": []])]), lines: lines).fetch()
            _ = try? await client(.init(status: 500), lines: lines).fetch()
            let file = try await client(.init(chunks: chunks), lines: lines).download(moon()) { _ in }
            try? FileManager.default.removeItem(at: file)
            #expect(lines.all.count == 3)
            #expect(lines.all[0].contains(/orbit: example\.com catalog: status 200, \d+ ms$/))
            #expect(lines.all[1].contains(/example\.com catalog: status 500, .+, \d+ ms$/))
            #expect(lines.all[2].contains(/example\.com com\.joaocasarin\.orbit\.a 0\.0\.1: status 200, \d+ ms$/))
            #expect(!lines.all.joined().contains("secret"))
        }
    }
}
