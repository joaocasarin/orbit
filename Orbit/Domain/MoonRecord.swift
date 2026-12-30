struct MoonRecord: Codable, Identifiable, Equatable {
    let id: String
    var version: AppVersion
    var nextVersion: AppVersion?
    var isOn: Bool
}
