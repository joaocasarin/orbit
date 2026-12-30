struct Recovery: Equatable {
    let turnOff: [String]
    let cleanUp: [String]
    let suspect: String?

    static func after(_ run: LastRun, records: [MoonRecord]) -> Recovery {
        let turnOff = run.suspect.map { [$0] } ?? records.filter(\.isOn).map(\.id)
        return Recovery(turnOff: turnOff, cleanUp: turnOff.filter { $0 != run.failedCleanUp }, suspect: run.suspect)
    }
}
