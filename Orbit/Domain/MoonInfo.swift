import Foundation

enum MoonError: Error {
    case badInfo(String), noPrincipalClass, unsupportedContract(Int), wrongMoon, badChecksum, unzipFailed
}

struct MoonInfo: Equatable, Identifiable {
    static let minimumScreen = CGSize(width: 380, height: 396)

    let id, name, summary: String
    let version, minimumOrbit: AppVersion
    let permissions: [String]
    let screenSize: CGSize
    let contract: Int

    static func isValidID(_ id: String) -> Bool {
        id.wholeMatch(of: /com\.joaocasarin\.orbit\.[A-Za-z0-9-]+/) != nil
    }

    init(bundle: Bundle) throws {
        func value<Value>(_ key: String, as type: Value.Type = Value.self) throws -> Value {
            guard let value = bundle.object(forInfoDictionaryKey: key) as? Value else { throw MoonError.badInfo(key) }
            return value
        }
        func version(_ key: String) throws -> AppVersion {
            guard let version = AppVersion(try value(key)) else { throw MoonError.badInfo(key) }
            return version
        }

        id = try value("CFBundleIdentifier")
        guard Self.isValidID(id) else {
            throw MoonError.badInfo("CFBundleIdentifier")
        }
        name = try value("CFBundleDisplayName")
        summary = try value("OrbitSummary")
        self.version = try version("CFBundleShortVersionString")
        minimumOrbit = try version("OrbitMinimumVersion")
        permissions = try value("OrbitPermissions")
        screenSize = CGSize(
            width: max(try value("OrbitScreenWidth", as: Double.self), Self.minimumScreen.width),
            height: max(try value("OrbitScreenHeight", as: Double.self), Self.minimumScreen.height)
        )
        contract = try value("OrbitContract")
    }
}
