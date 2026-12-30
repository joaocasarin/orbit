enum LaunchReason: String {
    case hand, login, crash, reopened

    static func current(arguments: [String], startedAsLoginItem: Bool) -> LaunchReason {
        if arguments.contains("--after-crash") { return .crash }
        if arguments.contains("--reopened") { return .reopened }
        return startedAsLoginItem ? .login : .hand
    }
}
