import CryptoKit
import Foundation

struct CatalogMoon: Codable, Identifiable, Equatable {
    let id, name, summary: String
    let version, minimumOrbit: AppVersion
    let icon: Data
    let download: URL
    let sha256: String
}

enum CatalogError: Error {
    case badSignature, badFormat
}

struct Catalog: Equatable {
    let moons: [CatalogMoon]

    init(signed data: Data, key: Data) throws {
        struct File: Decodable { let payload, signature: Data }
        struct Payload: Decodable { let moons: [Entry] }
        struct Entry: Decodable {
            let moon: CatalogMoon?
            init(from decoder: any Decoder) { moon = try? CatalogMoon(from: decoder) }
        }

        guard let file = try? JSONDecoder().decode(File.self, from: data) else { throw CatalogError.badFormat }
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
              key.isValidSignature(file.signature, for: file.payload) else { throw CatalogError.badSignature }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: file.payload) else { throw CatalogError.badFormat }

        var ids: Set<String> = []
        moons = payload.moons.compactMap(\.moon).filter { moon in
            let url = moon.download
            let isSafe = url.scheme == "https" || url.scheme == "http" && url.host() == "localhost"
            return isSafe && MoonInfo.isValidID(moon.id) && ids.insert(moon.id).inserted
        }
    }
}
