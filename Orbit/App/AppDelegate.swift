import AppKit
import OSLog

extension Logger {
    static let orbit = Logger(subsystem: "com.joaocasarin.orbit", category: "orbit")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    func applicationWillFinishLaunching(_ notification: Notification) {
        guard !Self.isTesting, let id = Bundle.main.bundleIdentifier,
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
        Logger.orbit.notice("Opened: \(reason.rawValue, privacy: .public)")
    }
}
