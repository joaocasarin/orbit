enum Notice: Equatable {
    case turnedOff(String), allTurnedOff, ready(String, AppVersion), severalReady

    var text: String {
        switch self {
        case .turnedOff(let name): "Orbit reopened after a problem and turned off \(name)."
        case .allTurnedOff: "Orbit reopened after a problem and turned off all moons."
        case .ready(let name, let version): "\(name) \(version) is ready. Reopen Orbit to load it."
        case .severalReady: "New versions are ready. Reopen Orbit to load them."
        }
    }
}
