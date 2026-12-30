import CryptoKit
import Foundation
import Testing
@testable import Orbit

let signingKey = Curve25519.Signing.PrivateKey()

func entry(_ name: String, _ changes: [String: Any] = [:]) -> [String: Any] {
    [
        "id": "com.joaocasarin.orbit.\(name)", "name": name, "summary": "Does \(name)", "version": "0.0.1",
        "minimumOrbit": "0.0.1", "icon": "aWNvbg==", "download": "https://example.com/\(name).zip", "sha256": "00",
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
            entry("b", ["download": "http://example.com/b.zip"]),
            entry("c", ["download": "file:///tmp/c.zip"]),
            entry("d", ["download": "http://localhost:8787/d.zip"]),
            entry("d", ["name": "again"]),
        ]]))
        #expect(catalog.moons.map(\.name) == ["d"])
    }

    @Test func unknownFieldsAreIgnored() throws {
        let catalog = try open(signed(["moons": [entry("a", ["new": true])], "next": 2]))
        #expect(catalog.moons.map(\.name) == ["a"])
    }
}
