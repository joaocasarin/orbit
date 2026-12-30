import Foundation

final class MoonStore {
    private(set) var records: [MoonRecord] = []
    private(set) var problem: String?

    private let folders: Folders
    private let files = FileManager.default
    private var staging: URL { folders.support.appending(path: "Staging") }

    init(folders: Folders) {
        self.folders = folders
        try? files.removeItem(at: staging)
        do {
            let saved = try JSONDecoder().decode([MoonRecord].self, from: Data(contentsOf: folders.list))
            records = saved.filter { bundleURL(for: $0) != nil }
        } catch {
            recover()
        }
    }

    func install(archive: URL, id: String, version: AppVersion, loadedVersion: AppVersion?) throws {
        let work = staging.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: work) }
        let unzipped = work.appending(path: "Unzipped")
        try files.createDirectory(at: unzipped, withIntermediateDirectories: true)
        let ditto = try Process.run(URL(filePath: "/usr/bin/ditto"), arguments: ["-x", "-k", archive.path, unzipped.path])
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else { throw MoonError.unzipFailed }

        let moons = try files.contentsOfDirectory(at: unzipped, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "moon" && $0.hasDirectoryPath }
        guard moons.count == 1, let bundle = Bundle(url: moons[0]) else { throw MoonError.wrongMoon }
        let info = try MoonInfo(bundle: bundle)
        guard info.id == id, info.version == version else { throw MoonError.wrongMoon }

        var updated = records
        var record = MoonRecord(id: id, version: version, nextVersion: nil, isOn: true)
        if let index = updated.firstIndex(where: { $0.id == id }) {
            record = updated[index]
            if let loadedVersion, loadedVersion != version, record.version != version {
                record.nextVersion = version
            } else {
                record.version = version
                record.nextVersion = nil
            }
            updated[index] = record
        } else {
            updated.append(record)
        }

        let destination = folder(id, version)
        let isNew = !files.fileExists(atPath: destination.path)
        let prepared = work.appending(path: "Version")
        try files.createDirectory(at: prepared, withIntermediateDirectories: true)
        try files.moveItem(at: moons[0], to: prepared.appending(path: moons[0].lastPathComponent))
        if isNew {
            try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.moveItem(at: prepared, to: destination)
        } else {
            _ = try files.replaceItemAt(destination, withItemAt: prepared)
        }
        do {
            try save(updated)
        } catch {
            if isNew { try? files.removeItem(at: destination) }
            throw error
        }
        prune(record)
    }

    func applyNextVersions() throws {
        var updated = records
        for index in updated.indices {
            guard let next = updated[index].nextVersion else { continue }
            updated[index].nextVersion = nil
            var promoted = updated[index]
            promoted.version = next
            if bundleURL(for: promoted) != nil { updated[index] = promoted }
        }
        if updated != records { try save(updated) }
        records.forEach(prune)
    }

    func setOn(_ isOn: Bool, id: String) throws {
        var updated = records
        guard let index = updated.firstIndex(where: { $0.id == id }) else { return }
        updated[index].isOn = isOn
        try save(updated)
    }

    func remove(_ id: String, deletingData: Bool) throws {
        guard records.contains(where: { $0.id == id }) else { return }
        let trash = staging.appending(path: UUID().uuidString)
        try files.createDirectory(at: trash, withIntermediateDirectories: true)
        var sources = [folders.moons.appending(path: id)]
        if deletingData { sources.append(folders.data.appending(path: id)) }
        var moved: [(from: URL, to: URL)] = []
        do {
            for (index, source) in sources.enumerated() where files.fileExists(atPath: source.path) {
                let target = trash.appending(path: "\(index)")
                try files.moveItem(at: source, to: target)
                moved.append((source, target))
            }
            try save(records.filter { $0.id != id })
        } catch {
            for item in moved { try? files.moveItem(at: item.to, to: item.from) }
            rmdir(trash.path)
            throw error
        }
        if deletingData { UserDefaults.standard.removePersistentDomain(forName: id) }
        try? files.removeItem(at: trash)
    }

    func bundleURL(for record: MoonRecord) -> URL? {
        let contents = try? files.contentsOfDirectory(at: folder(record.id, record.version), includingPropertiesForKeys: nil)
        return contents?.first { $0.pathExtension == "moon" }
    }

    private func folder(_ id: String, _ version: AppVersion) -> URL {
        folders.moons.appending(path: "\(id)/\(version)")
    }

    private func save(_ updated: [MoonRecord]) throws {
        try files.createDirectory(at: folders.support, withIntermediateDirectories: true)
        try JSONEncoder().encode(updated).write(to: folders.list, options: .atomic)
        records = updated
    }

    private func prune(_ record: MoonRecord) {
        let moon = folders.moons.appending(path: record.id)
        let kept = [record.version.description, record.nextVersion?.description]
        for name in (try? files.contentsOfDirectory(atPath: moon.path)) ?? [] where !kept.contains(name) {
            try? files.removeItem(at: moon.appending(path: name))
        }
    }

    private func recover() {
        let backup = folders.support.appending(path: "moons.damaged.json")
        let damaged = files.fileExists(atPath: folders.list.path)
        if damaged { try? files.removeItem(at: backup) }
        try? files.moveItem(at: folders.list, to: backup)
        let found = ((try? files.contentsOfDirectory(atPath: folders.moons.path)) ?? []).sorted().compactMap { id in
            ((try? files.contentsOfDirectory(atPath: folders.moons.appending(path: id).path)) ?? [])
                .compactMap { AppVersion($0) }
                .map { MoonRecord(id: id, version: $0, nextVersion: nil, isOn: false) }
                .filter { bundleURL(for: $0) != nil }
                .max { $0.version < $1.version }
        }
        records = found
        if damaged || !found.isEmpty { problem = "The list of moons was damaged or lost, so every moon is off" }
        if !found.isEmpty, !files.fileExists(atPath: folders.list.path) { try? save(found) }
    }
}
