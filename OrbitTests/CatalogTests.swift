import CryptoKit
import Foundation
import Testing
@testable import Orbit

let signingKey = Curve25519.Signing.PrivateKey()

func entry(_ name: String, _ changes: [String: Any] = [:]) -> [String: Any] {
    [
        "id": "com.joaocasarin.orbit.\(name)", "name": name, "summary": "Does \(name)", "version": "0.0.1",
        "minimumOrbit": "0.0.1", "icon": "aWNvbg==", "repository": "https://example.com/\(name)", "sha256": "00",
    ].merging(changes) { $1 }
}

func signed(_ payload: [String: Any]) throws -> Data {
    let payload = try JSONSerialization.data(withJSONObject: payload)
    return try file(payload, signature: signingKey.signature(for: payload))
}

private func file(_ payload: Data, signature: Data) throws -> Data {
    try JSONEncoder().encode(["payload": payload, "signature": signature])
}

private func open(_ data: Data, key: Data = signingKey.publicKey.rawRepresentation) throws -> Catalog {
    try Catalog(signed: data, key: key)
}

struct CatalogTests {
    @Test func aSignedCatalogOpens() throws {
        let catalog = try open(signed(["moons": [entry("b"), entry("a")]]))
        #expect(catalog.moons.map(\.name) == ["b", "a"])
        #expect(catalog.moons[0].icon == Data("icon".utf8))
    }

    @Test func aChangedPayloadIsRefused() throws {
        let original = try JSONSerialization.data(withJSONObject: ["moons": [entry("a")]])
        var changed = original
        changed[changed.count - 1] ^= 1
        let data = try file(changed, signature: signingKey.signature(for: original))
        #expect(throws: CatalogError.badSignature) { try open(data) }
    }

    @Test func anotherKeyIsRefused() throws {
        let data = try signed(["moons": [entry("a")]])
        for key in [Curve25519.Signing.PrivateKey().publicKey.rawRepresentation, Data()] {
            #expect(throws: CatalogError.badSignature) { try open(data, key: key) }
        }
    }

    @Test func somethingElseIsNotACatalog() throws {
        #expect(throws: CatalogError.badFormat) { try open(Data("<html>".utf8)) }
        #expect(throws: CatalogError.badFormat) { try open(signed(["other": 1])) }
    }

    @Test func oneBadMoonDoesNotHideTheOthers() throws {
        let catalog = try open(signed(["moons": [entry("a"), entry("b", ["version": "x"]), entry("c")]]))
        #expect(catalog.moons.map(\.name) == ["a", "c"])
    }

    @Test func unsafeOrRepeatedMoonsAreDropped() throws {
        let catalog = try open(signed(["moons": [
            entry("a", ["id": "com.joaocasarin.orbit.../a"]),
            entry("b", ["repository": "http://example.com/b"]),
            entry("c", ["repository": "file:///tmp/c"]),
            entry("e", ["repository": "https:"]),
            entry("f", ["repository": "https:///f"]),
            entry("g", ["repository": NSNull()]),
            entry("d", ["repository": "http://localhost:8787/d"]),
            entry("d", ["name": "again"]),
        ]]))
        #expect(catalog.moons.map(\.name) == ["d"])
    }

    @Test func moonsFromOtherGitHubUsersAreListed() throws {
        let catalog = try open(signed(["moons": [entry("a", ["id": "com.octo-cat1.orbit.a"])]]))
        #expect(catalog.moons.map(\.id) == ["com.octo-cat1.orbit.a"])
    }

    @Test func theDownloadComesFromTheRepository() throws {
        let moon = try #require(try open(signed(["moons": [entry("a", ["version": "0.0.2"])]])).moons.first)
        #expect(moon.repository.absoluteString == "https://example.com/a")
        #expect(moon.download.absoluteString == "https://example.com/a/releases/download/v0.0.2/a.zip")
    }

    @Test func unknownFieldsAreIgnored() throws {
        let catalog = try open(signed(["moons": [entry("a", ["new": true])], "next": 2]))
        #expect(catalog.moons.map(\.name) == ["a"])
    }
}
