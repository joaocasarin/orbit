enum Download: Equatable {
    case running(Double), failed
}

enum RowState: Equatable {
    case available, downloading(Double), installed, newVersion(AppVersion), readyAfterReopening
    case requiresOrbit(AppVersion, for: AppVersion?), failed

    static func of(
        _ moon: CatalogMoon, record: MoonRecord?, loaded: AppVersion?, download: Download?, orbit: AppVersion
    ) -> RowState {
        switch download {
        case .running(let progress): return .downloading(progress)
        case .failed: return .failed
        case nil: break
        }
        guard let record, moon.version <= record.nextVersion ?? record.version else {
            if moon.minimumOrbit > orbit {
                return .requiresOrbit(moon.minimumOrbit, for: record == nil ? nil : moon.version)
            }
            return record == nil ? .available : .newVersion(moon.version)
        }
        let isWaiting = record.nextVersion != nil || loaded != nil && loaded != record.version
        return isWaiting ? .readyAfterReopening : .installed
    }
}
