import AppKit
import MachO

final class MoonRunner {
    static let contracts = 1...1

    var willRun: (_ action: String, _ id: String) -> Void = { _, _ in }
    var didRun: () -> Void = {}
    var didLoad: (_ id: String, _ range: Range<UInt>) -> Void = { _, _ in }

    private let dataFolder: URL
    private let log: (_ message: String, _ source: String) -> Void
    private var loaded: [String: (version: AppVersion, type: any OrbitMoon.Type)] = [:]
    private var running: [String: any OrbitMoon] = [:]

    init(dataFolder: URL, log: @escaping (_ message: String, _ source: String) -> Void) {
        self.dataFolder = dataFolder
        self.log = log
    }

    func start(_ bundleURL: URL) throws {
        let (info, type) = try load(bundleURL)
        guard running[info.id] == nil else { return }
        willRun("start", info.id)
        defer { didRun() }
        let moon = try make(type, for: info)
        moon.start()
        running[info.id] = moon
    }

    func stop(_ id: String) {
        running.removeValue(forKey: id)?.stop()
    }

    func stopAll() {
        running.keys.forEach(stop)
    }

    func cleanUp(_ bundleURL: URL) throws {
        let (info, type) = try load(bundleURL)
        willRun("cleanUp", info.id)
        defer { didRun() }
        try make(type, for: info).cleanUp()
    }

    func viewController(for id: String) -> NSViewController? {
        running[id]?.makeViewController()
    }

    func loadedVersion(of id: String) -> AppVersion? {
        loaded[id]?.version
    }

    func isRunning(_ id: String) -> Bool {
        running[id] != nil
    }

    private func make(_ type: any OrbitMoon.Type, for info: MoonInfo) throws -> any OrbitMoon {
        let folder = dataFolder.appending(path: info.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return type.init(host: MoonHost(id: info.id, folder: folder) { [log] in log($0, info.name) })
    }

    private func load(_ bundleURL: URL) throws -> (MoonInfo, any OrbitMoon.Type) {
        guard let bundle = Bundle(url: bundleURL) else { throw MoonError.badInfo(bundleURL.lastPathComponent) }
        let info = try MoonInfo(bundle: bundle)
        if let type = loaded[info.id]?.type { return (info, type) }
        guard bundle.object(forInfoDictionaryKey: "NSPrincipalClass") is String else { throw MoonError.noPrincipalClass }
        guard Self.contracts.contains(info.contract) else { throw MoonError.unsupportedContract(info.contract) }
        try bundle.loadAndReturnError()
        guard let type = bundle.principalClass as? any OrbitMoon.Type else { throw MoonError.noPrincipalClass }
        loaded[info.id] = (info.version, type)
        if let range = codeRange(of: bundle) { didLoad(info.id, range) }
        return (info, type)
    }

    private func codeRange(of bundle: Bundle) -> Range<UInt>? {
        let executable = bundle.executableURL?.resolvingSymlinksInPath().path
        for index in 0..<_dyld_image_count() {
            guard URL(filePath: String(cString: _dyld_get_image_name(index))).resolvingSymlinksInPath().path == executable,
                  let header = _dyld_get_image_header(index)
            else { continue }
            var size: UInt = 0
            let header64 = UnsafeRawPointer(header).assumingMemoryBound(to: mach_header_64.self)
            guard let start = getsegmentdata(header64, "__TEXT", &size) else { return nil }
            return UInt(bitPattern: start)..<UInt(bitPattern: start) + size
        }
        return nil
    }
}
