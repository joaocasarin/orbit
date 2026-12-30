import CryptoKit
import Foundation
import ImageIO

struct CatalogMoon: Codable {
    let id, name, summary, version, minimumOrbit: String
    let icon: Data
    let download: URL
    let sha256: String
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

func makeKey(at path: String) throws {
    let key = Curve25519.Signing.PrivateKey()
    let file = open(path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
    guard file >= 0 else { throw Failure("Cannot create \(path): \(String(cString: strerror(errno)))") }
    try FileHandle(fileDescriptor: file, closeOnDealloc: true).write(contentsOf: Data(key.rawRepresentation.base64EncodedString().utf8))
    print(key.publicKey.rawRepresentation.base64EncodedString())
}

func read(_ zip: URL, from base: URL) throws -> CatalogMoon {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", zip.path, folder.path])
    ditto.waitUntilExit()
    guard ditto.terminationStatus == 0 else { throw Failure("\(zip.lastPathComponent): cannot unzip") }

    let moons = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "moon" }
    guard moons.count == 1, let bundle = Bundle(url: moons[0]) else {
        throw Failure("\(zip.lastPathComponent): expected one .moon")
    }
    func value<Value>(_ key: String, as type: Value.Type = Value.self) throws -> Value {
        guard let value = bundle.object(forInfoDictionaryKey: key) as? Value else {
            throw Failure("\(zip.lastPathComponent): missing or wrong \(key) in Info.plist")
        }
        return value
    }
    for key in ["NSPrincipalClass", "OrbitPermissions", "OrbitScreenWidth", "OrbitScreenHeight", "OrbitContract"] {
        _ = try value(key, as: Any.self)
    }

    guard let url = bundle.url(forResource: "Icon", withExtension: "png") else {
        throw Failure("\(zip.lastPathComponent): missing Icon.png")
    }
    let icon = try Data(contentsOf: url)
    guard let source = CGImageSourceCreateWithData(icon as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
          min(image.width, image.height) >= 144 else {
        throw Failure("\(zip.lastPathComponent): Icon.png must be at least 144 x 144 px")
    }

    func value(_ key: String, matching pattern: Regex<Substring>, _ rule: String) throws -> String {
        let text: String = try value(key)
        guard text.wholeMatch(of: pattern) != nil else {
            throw Failure("\(zip.lastPathComponent): \(key) \"\(text)\" \(rule)")
        }
        return text
    }
    let version = #/[0-9]+(?:\.[0-9]+)*/#.regex
    let numbers = "must be numbers and dots"

    return CatalogMoon(
        id: try value("CFBundleIdentifier", matching: #/com\.joaocasarin\.orbit\.[A-Za-z0-9-]+/#.regex,
                      "must be com.joaocasarin.orbit.<name>"),
        name: try value("CFBundleDisplayName"),
        summary: try value("OrbitSummary"),
        version: try value("CFBundleShortVersionString", matching: version, numbers),
        minimumOrbit: try value("OrbitMinimumVersion", matching: version, numbers),
        icon: icon,
        download: base.appending(path: zip.lastPathComponent),
        sha256: SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
    )
}

func sign(with keyPath: String, to output: String, base: String, zips: [String]) throws {
    guard let raw = Data(base64Encoded: try String(contentsOfFile: keyPath, encoding: .utf8)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else {
        throw Failure("\(keyPath) is not a private key")
    }
    guard let base = URL(string: base),
          base.scheme == "https" || base.scheme == "http" && base.host() == "localhost" else {
        throw Failure("\(base) must be https, or http on localhost")
    }
    let moons = try zips.map { try read(URL(filePath: $0), from: base) }
    let payload = try JSONEncoder().encode(["moons": moons])
    try JSONEncoder().encode(["payload": payload, "signature": key.signature(for: payload)])
        .write(to: URL(filePath: output), options: .atomic)
    for moon in moons { print("\(moon.name) \(moon.version)") }
}

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    switch arguments.first {
    case "key" where arguments.count == 2:
        try makeKey(at: arguments[1])
    case "sign" where arguments.count >= 5:
        try sign(with: arguments[1], to: arguments[2], base: arguments[3], zips: Array(arguments.dropFirst(4)))
    default:
        throw Failure("""
        Usage: catalog.swift key <file>
               catalog.swift sign <key file> <output> <base URL> <zip>...
        """)
    }
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
