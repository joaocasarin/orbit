import AppKit
import MachO

final class MoonRunner {
    static let contracts = 1...1

    var willRun: (_ action: String, _ id: String) -> Void = { _, _ in }
    var didRun: () -> Void = {}
    var didLoad: (_ id: String, _ range: Range<UInt>) -> Void = { _, _ in }

    private let dataFolder: URL
    private let log: (_ message: String, _ source: String) -> Void
    private var loaded: [String: (version: AppVersion, type: (any OrbitMoon.Type)?)] = [:]
    private var running: [String: any OrbitMoon] = [:]
    private var controllers: [String: NSViewController] = [:]

    init(dataFolder: URL, log: @escaping (_ message: String, _ source: String) -> Void) {
        self.dataFolder = dataFolder
        self.log = log
    }

    func start(_ bundleURL: URL) throws {
        let (bundle, info) = try open(bundleURL)
        guard running[info.id] == nil else { return }
        try run("start", bundle, info) { moon in
            moon.start()
            running[info.id] = moon
        }
    }

    func stop(_ id: String) {
        controllers[id] = nil
        running.removeValue(forKey: id)?.stop()
    }

    func stopAll() {
        running.keys.forEach(stop)
    }

    func cleanUp(_ bundleURL: URL) throws {
        let (bundle, info) = try open(bundleURL)
        try run("cleanUp", bundle, info) { $0.cleanUp() }
    }

    func viewController(for id: String) -> NSViewController? {
        controllers[id] = controllers[id] ?? running[id]?.makeViewController()
        return controllers[id]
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

    private func open(_ bundleURL: URL) throws -> (Bundle, MoonInfo) {
        guard let bundle = Bundle(url: bundleURL) else { throw MoonError.badInfo(bundleURL.lastPathComponent) }
        return (bundle, try MoonInfo(bundle: bundle))
    }

    private func run(_ action: String, _ bundle: Bundle, _ info: MoonInfo, _ body: (any OrbitMoon) -> Void) throws {
        if let known = loaded[info.id] {
            guard known.type != nil else { throw MoonError.noPrincipalClass }
        } else {
            guard bundle.object(forInfoDictionaryKey: "NSPrincipalClass") is String else { throw MoonError.noPrincipalClass }
            guard Self.contracts.contains(info.contract) else { throw MoonError.unsupportedContract(info.contract) }
        }
        willRun(action, info.id)
        defer { didRun() }
        if loaded[info.id] == nil {
            try bundle.loadAndReturnError()
            loaded[info.id] = (info.version, nil)
            if let range = codeRange(of: bundle) { didLoad(info.id, range) }
            loaded[info.id]?.type = bundle.principalClass as? any OrbitMoon.Type
        }
        guard let type = loaded[info.id]?.type else { throw MoonError.noPrincipalClass }
        body(try make(type, for: info))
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
