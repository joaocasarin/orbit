import AppKit
import OSLog

nonisolated extension Logger {
    static let orbit = Logger(subsystem: "com.joaocasarin.orbit", category: "orbit")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    private(set) var recovery: Recovery?

    private let folders = Folders.standard
    private var lastRun: LastRun?
    private var session: Session?
    private var runner: MoonRunner?
    private var relauncher: Relauncher?
    private var freezeWatch: FreezeWatch?
    private let crashLog = CrashLog(folder: Folders.standard.logs,
                                    reports: URL.libraryDirectory.appending(path: "Logs/DiagnosticReports"))
    private lazy var log = EventLog { [weak self] in self?.session?.append($0) }

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard !Self.isTesting else { return }
        quitIfAlreadyOpen()
        lastRun = Session.lastRun(in: folders.session)
        do {
            session = try Session(folder: folders.session)
        } catch {
            log.problem("Session record: \(error)")
        }
        // Before anything starts a thread: only threads started afterwards can record a stack overflow.
        session?.catchCrashes()
    }

    private func quitIfAlreadyOpen() {
        guard let id = Bundle.main.bundleIdentifier,
              let openCopy = NSRunningApplication.runningApplications(withBundleIdentifier: id)
                .first(where: { $0 != .current }),
              let url = openCopy.bundleURL
        else { return }
        NSWorkspace.shared.open(url)
        exit(0)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.isTesting else { return }
        let event = NSAppleEventManager.shared().currentAppleEvent
        let startedAsLoginItem = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        let reason = LaunchReason.current(arguments: CommandLine.arguments, startedAsLoginItem: startedAsLoginItem)
        start(reason)
    }

    func applicationWillTerminate(_ notification: Notification) {
        relauncher?.stop()
        runner?.stopAll()
        freezeWatch?.stop()
        log.write("Quitting")
        session?.close()
    }

    private func start(_ reason: LaunchReason) {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
        log.write("Opened: \(reason.rawValue), Orbit \(version)")
        watchForCrashes(reason)

        let runner = MoonRunner(dataFolder: folders.data) { [log] in log.write($0, source: $1) }
        runner.willRun = { [session] in session?.began($0, $1) }
        runner.didRun = { [session] in session?.ended() }
        runner.didLoad = { [session] in session?.loaded($0, $1) }
        self.runner = runner

        let store = MoonStore(folders: folders)
        let logFile = lastRun.flatMap { writeLog(of: $0, store: store, orbit: version) }
        attempt("Apply new versions") { try store.applyNextVersions() }
        if let lastRun { recover(from: lastRun, store: store, runner: runner) }
        for record in store.records where record.isOn && recovery?.turnOff.contains(record.id) != true {
            guard let url = store.bundleURL(for: record) else { continue }
            attempt("Start \(record.id) \(record.version)") { try runner.start(url) }
        }
        watchForFreezes()
        if let logFile, let lastRun, lastRun.end == .crash {
            Task { await crashLog.attachReport(to: logFile, since: lastRun.started) }
        }
    }

    private func writeLog(of run: LastRun, store: MoonStore, orbit: String) -> URL? {
        let moons = store.records.map { record in
            let info = store.bundleURL(for: record).flatMap { Bundle(url: $0) }.flatMap { try? MoonInfo(bundle: $0) }
            return (name: info?.name ?? record.id, record: record)
        }
        do {
            return try crashLog.write(run, moons: moons, orbit: orbit, now: .now)
        } catch {
            log.problem("Log file: \(error)")
            return nil
        }
    }

    private func watchForCrashes(_ reason: LaunchReason) {
        guard let session else { return }
        let relauncher = Relauncher(session: session)
        self.relauncher = relauncher
        guard reason == .crash else { return relauncher.watch() }
        Task {
            try? await Task.sleep(for: .seconds(60))
            relauncher.watch()
        }
    }

    private func watchForFreezes() {
        let freezeWatch = FreezeWatch { [session, log] frozen in
            session?.setFrozen(frozen)
            if frozen {
                Logger.orbit.error("Not responding")
            } else {
                Task { @MainActor in log.problem("Stopped responding for a while, then recovered") }
            }
        }
        freezeWatch.start()
        self.freezeWatch = freezeWatch
    }

    private func recover(from run: LastRun, store: MoonStore, runner: MoonRunner) {
        let recovery = Recovery.after(run, records: store.records)
        self.recovery = recovery
        log.problem("Last run ended in a \(run.end). Suspect: \(recovery.suspect ?? "not found")")
        for id in recovery.turnOff {
            attempt("Turn off \(id)") { try store.setOn(false, id: id) }
        }
        // Only moons saved as off: a crash in the clean up must not repeat at every start.
        for record in store.records where recovery.cleanUp.contains(record.id) && !record.isOn {
            guard let url = store.bundleURL(for: record) else { continue }
            attempt("Clean up \(record.id) \(record.version)") { try runner.cleanUp(url) }
        }
    }

    private func attempt(_ action: String, _ body: () throws -> Void) {
        do {
            try body()
            log.write(action)
        } catch {
            log.problem("\(action): \(error)")
        }
    }
}
