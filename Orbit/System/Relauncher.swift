import AppKit
import OSLog

final class Relauncher {
    private let session: Session
    private var shell: Process?
    private var isStopped = false

    init(session: Session) {
        self.session = session
    }

    // The shell waits for the pipe to close, which happens however Orbit ends. The files left in the session
    // then say whether to open Orbit again.
    func watch() {
        guard shell == nil, !isStopped else { return }
        let pipe = Pipe()
        _ = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETFD, FD_CLOEXEC)
        let script = """
            read -r _; if [ -f "$1" ]; then exec open -n "$0" --args --after-crash; \
            elif [ -f "$2" ]; then exec open -n "$0" --args --reopened; fi
            """
        let shell = Process()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", script, Bundle.main.bundlePath, session.crashFile.path, session.reopenFile.path]
        shell.standardInput = pipe
        do {
            try shell.run()
            self.shell = shell
        } catch {
            Logger.orbit.error("Relauncher: \(error.localizedDescription, privacy: .public)")
        }
    }

    func stop() {
        guard !FileManager.default.fileExists(atPath: session.reopenFile.path) else { return }
        isStopped = true
        shell?.terminate()
    }

    func reopen() {
        FileManager.default.createFile(atPath: session.reopenFile.path, contents: nil)
        watch()
        NSApp.terminate(nil)
    }
}
