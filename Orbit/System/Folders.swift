import Foundation

struct Folders {
    let support: URL
    let logs: URL

    static let standard = Folders(
        support: URL.applicationSupportDirectory.appending(path: "Orbit"),
        logs: URL.libraryDirectory.appending(path: "Logs/Orbit")
    )

    var moons: URL { support.appending(path: "Moons") }
    var data: URL { support.appending(path: "Data") }
    var session: URL { support.appending(path: "Session") }
    var list: URL { support.appending(path: "moons.json") }
}
