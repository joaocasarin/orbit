import SwiftUI

@objc(TroubleMoon) final class TroubleMoon: NSObject, OrbitMoon {
    private let host: any OrbitHost
    private var trace: URL { host.folder.appending(path: "trace") }

    init(host: any OrbitHost) {
        self.host = host
    }

    func start() {
        FileManager.default.createFile(atPath: trace.path, contents: nil)
        if host.defaults.bool(forKey: "crashAtStart") { fatalError("Trouble crashed at start") }
        if host.defaults.bool(forKey: "freezeAtStart") { freeze() }
    }

    func stop() {
        cleanUp()
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: trace)
    }

    func makeViewController() -> NSViewController {
        NSHostingController(rootView: TroubleView(defaults: host.defaults))
    }
}

private nonisolated func writeBadMemory() {
    UnsafeMutablePointer<Int>(bitPattern: 8)!.pointee = 0
}

private func freeze() {
    while true { sleep(60) }
}

private struct TroubleView: View {
    @AppStorage private var crashAtStart: Bool
    @AppStorage private var freezeAtStart: Bool

    init(defaults: UserDefaults) {
        _crashAtStart = AppStorage(wrappedValue: false, "crashAtStart", store: defaults)
        _freezeAtStart = AppStorage(wrappedValue: false, "freezeAtStart", store: defaults)
    }

    var body: some View {
        VStack {
            Button("Crash") { fatalError("Trouble crashed") }
            Button("Crash in Background") {
                DispatchQueue.global().async(execute: writeBadMemory)
            }
            Button("Raise Exception") {
                DispatchQueue.main.async {
                    NSException(name: .genericException, reason: "Trouble raised an exception").raise()
                }
            }
            Button("Freeze") { freeze() }
            Toggle("Crash at start", isOn: $crashAtStart)
            Toggle("Freeze at start", isOn: $freezeAtStart)
        }
        .toggleStyle(.switch)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
