import AppKit
import Observation

struct Moon: Identifiable, Equatable {
    enum State { case on, off, waitsForReopening, needsNewVersion }

    static let missingIcon = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: nil)!

    let id, name: String
    let icon: NSImage
    let state: State
    let screenSize: CGSize
}

enum Screen: Equatable {
    case main, find, moon(String)
}

enum CatalogState: Equatable {
    case none, loading, offline, failed, loaded(Catalog)
}

@Observable final class OrbitModel {
    private(set) var moons: [Moon] = []
    private(set) var catalog = CatalogState.none
    private(set) var notice: Notice?
    private(set) var hasNews = false
    var screen = Screen.main

    private let store: MoonStore
    private let runner: MoonRunner
    private let client: CatalogClient
    private let log: EventLog
    private let defaults: UserDefaults
    private let orbit: AppVersion
    private let reopenOrbit: () -> Void

    private var downloads: [String: Download] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    private var looking: Task<Void, Never>?
    private var showsLook = false
    private var broken: Set<String> = []
    private var problem: Notice?
    private var dismissed: [String: AppVersion] = [:]

    init(
        store: MoonStore, runner: MoonRunner, client: CatalogClient, log: EventLog, recovery: Recovery?,
        defaults: UserDefaults, orbit: AppVersion, reopen: @escaping () -> Void
    ) {
        self.store = store
        self.runner = runner
        self.client = client
        self.log = log
        self.defaults = defaults
        self.orbit = orbit
        reopenOrbit = reopen
        for record in store.records where record.isOn && recovery?.turnOff.contains(record.id) != true {
            start(record)
        }
        if let recovery, !recovery.turnOff.isEmpty {
            if let suspect = recovery.suspect {
                problem = record(suspect).map { .turnedOff(moon($0).name) }
            } else {
                problem = .allTurnedOff
            }
        }
        refresh()
    }

    func rowState(_ moon: CatalogMoon) -> RowState {
        // The store and the runner are not observable. Reading `moons` redraws a row when they change.
        _ = moons
        return .of(
            moon, record: record(moon.id), loaded: runner.loadedVersion(of: moon.id),
            download: downloads[moon.id], orbit: orbit
        )
    }

    func rowVersion(_ moon: CatalogMoon) -> AppVersion {
        _ = moons
        return record(moon.id).map { $0.nextVersion ?? $0.version } ?? moon.version
    }

    func look(quietly: Bool) async {
        if !quietly {
            showsLook = true
            if case .loaded = catalog {} else { catalog = .loading }
        }
        let task = looking ?? Task {
            do {
                catalog = .loaded(try await client.fetch())
                downloads = downloads.filter { $0.value != .failed }
                if screen == .find { markSeen() }
                refresh()
            } catch {
                if case .loaded = catalog {} else if showsLook { catalog = error.isOffline ? .offline : .failed }
            }
            looking = nil
            showsLook = false
        }
        looking = task
        await task.value
    }

    func openFind() {
        screen = .find
        markSeen()
        refresh()
        Task { await look(quietly: false) }
    }

    func download(_ id: String) async {
        guard tasks[id] == nil, let moon = listed.first(where: { $0.id == id }), moon.minimumOrbit <= orbit,
              record(id).map({ moon.version > $0.nextVersion ?? $0.version }) ?? true
        else { return }
        downloads[id] = .running(0)
        let task = Task { await fetch(moon) }
        tasks[id] = task
        await task.value
    }

    func turnOn(_ id: String) {
        guard let record = record(id), save(true, record) else { return }
        start(record)
        refresh()
    }

    func turnOff(_ id: String) {
        guard let record = record(id), save(false, record) else { return }
        stop(id)
        refresh()
    }

    func remove(_ id: String, deletingData: Bool) {
        tasks.removeValue(forKey: id)?.cancel()
        downloads[id] = nil
        guard let record = record(id) else { return }
        stop(id)
        do {
            try store.remove(id, deletingData: deletingData)
            log.write("Remove \(id) \(record.version)")
            broken.remove(id)
            dismissed[id] = nil
            if screen == .moon(id) { screen = .main }
        } catch {
            log.problem("Remove \(id) \(record.version): \(error)")
            if record.isOn { start(record) }
        }
        refresh()
    }

    func dismissNotice() {
        if problem != nil {
            problem = nil
        } else {
            for (record, version) in waiting { dismissed[record.id] = version }
        }
        refresh()
    }

    func reopen() {
        reopenOrbit()
    }

    func viewController(for id: String) -> NSViewController? {
        runner.viewController(for: id)
    }

    func stopAll() {
        store.records.forEach { stop($0.id) }
    }

    private var listed: [CatalogMoon] {
        if case .loaded(let catalog) = catalog { catalog.moons } else { [] }
    }

    private var waiting: [(record: MoonRecord, version: AppVersion)] {
        store.records.compactMap { record in
            if let next = record.nextVersion { return (record, next) }
            guard let loaded = runner.loadedVersion(of: record.id), loaded != record.version else { return nil }
            return (record, record.version)
        }
    }

    private func record(_ id: String) -> MoonRecord? {
        store.records.first { $0.id == id }
    }

    private func fetch(_ moon: CatalogMoon) async {
        let name = "\(moon.id) \(moon.version)"
        log.write("Download \(name)")
        do {
            let file = try await client.download(moon) { progress in
                if !Task.isCancelled { self.downloads[moon.id] = .running(progress) }
            }
            defer { try? FileManager.default.removeItem(at: file) }
            try Task.checkCancellation()
            try install(file, moon)
            downloads[moon.id] = nil
        } catch {
            if Task.isCancelled { return }
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                downloads[moon.id] = nil
            } else {
                downloads[moon.id] = .failed
                if !(error is URLError) {
                    log.problem("\(error is MoonError ? "Failed check" : "Download") \(name): \(error)")
                }
            }
        }
        tasks[moon.id] = nil
    }

    private func install(_ file: URL, _ moon: CatalogMoon) throws {
        let loaded = runner.loadedVersion(of: moon.id)
        try store.install(archive: file, id: moon.id, version: moon.version, loadedVersion: loaded)
        if loaded == nil || loaded == moon.version, let record = record(moon.id) {
            broken.remove(moon.id)
            if record.isOn { start(record) }
        }
        refresh()
    }

    private func save(_ isOn: Bool, _ record: MoonRecord) -> Bool {
        let action = "\(isOn ? "On" : "Off") \(record.id) \(record.version)"
        do {
            try store.setOn(isOn, id: record.id)
            log.write(action)
            return true
        } catch {
            log.problem("\(action): \(error)")
            return false
        }
    }

    private func start(_ record: MoonRecord) {
        guard !runner.isRunning(record.id), runner.loadedVersion(of: record.id) ?? record.version == record.version,
              let url = store.bundleURL(for: record)
        else { return }
        let action = "Start \(record.id) \(record.version)"
        log.write(action)
        do {
            try runner.start(url)
            broken.remove(record.id)
        } catch {
            broken.insert(record.id)
            log.problem("\(action): \(error)")
        }
    }

    private func stop(_ id: String) {
        guard runner.isRunning(id), let version = runner.loadedVersion(of: id) else { return }
        log.write("Stop \(id) \(version)")
        runner.stop(id)
    }

    private func markSeen() {
        defaults.set(Array(seen.union(listed.map(seenKey))), forKey: "seenMoons")
    }

    private var seen: Set<String> {
        Set(defaults.stringArray(forKey: "seenMoons") ?? [])
    }

    private func seenKey(_ moon: CatalogMoon) -> String {
        "\(moon.id)@\(moon.version)"
    }

    private func refresh() {
        moons = store.records.map(moon)
        let seen = seen
        hasNews = listed.contains { moon in
            guard let record = record(moon.id) else { return !seen.contains { $0.hasPrefix("\(moon.id)@") } }
            return moon.version > record.nextVersion ?? record.version && !seen.contains(seenKey(moon))
        }
        let ready = waiting.filter { dismissed[$0.record.id] != $0.version }
        if let problem {
            notice = problem
        } else if ready.count > 1 {
            notice = .severalReady
        } else {
            notice = ready.first.map { .ready(moon($0.record).name, $0.version) }
        }
    }

    private func moon(_ record: MoonRecord) -> Moon {
        let url = store.bundleURL(for: record)
        let bundle = url.flatMap { Bundle(url: $0) }
        let info = bundle.flatMap { try? MoonInfo(bundle: $0) }
        let icon = bundle?.url(forResource: "Icon", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
        let loaded = runner.loadedVersion(of: record.id)
        let state: Moon.State = if let loaded, loaded != record.version {
            .waitsForReopening
        } else if broken.contains(record.id) {
            .needsNewVersion
        } else {
            runner.isRunning(record.id) ? .on : .off
        }
        return Moon(
            id: record.id,
            name: info?.name ?? url?.deletingPathExtension().lastPathComponent ?? record.id,
            icon: icon ?? Moon.missingIcon,
            state: state,
            screenSize: info?.screenSize ?? MoonInfo.minimumScreen
        )
    }
}
