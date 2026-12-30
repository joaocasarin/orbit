import Foundation

final class MoonHost: NSObject, OrbitHost {
    let defaults: UserDefaults
    let folder: URL
    private let write: (String) -> Void

    init(id: String, folder: URL, log: @escaping (String) -> Void) {
        defaults = UserDefaults(suiteName: id)!
        self.folder = folder
        write = log
    }

    func log(_ message: String) {
        write(message)
    }
}
