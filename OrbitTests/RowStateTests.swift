import CryptoKit
import Foundation
import Testing
@testable import Orbit

struct RowStateTests {
    private let one = AppVersion("0.0.1")!
    private let two = AppVersion("0.0.2")!
    private let later = AppVersion("0.2.0")!

    @Test func aMoonNotDownloadedIsAvailable() throws {
        #expect(try state("0.0.1") == .available)
    }

    @Test func aRunningDownloadShowsItsProgress() throws {
        #expect(try state("0.0.1", download: .running(0.5)) == .downloading(0.5))
    }

    @Test func aCurrentMoonIsInstalled() throws {
        #expect(try state("0.0.1", record: record(one), loaded: one) == .installed)
    }

    @Test func aNewerVersionIsOffered() throws {
        #expect(try state("0.0.2", record: record(one)) == .newVersion(two))
    }

    @Test func aDownloadedVersionWaitsForReopening() throws {
        #expect(try state("0.0.2", record: record(one, next: two), loaded: one) == .readyAfterReopening)
    }

    @Test func aVersionOtherThanTheLoadedOneWaitsForReopening() throws {
        #expect(try state("0.0.2", record: record(two), loaded: one) == .readyAfterReopening)
    }

    @Test func aNewMoonCanNeedANewerOrbit() throws {
        #expect(try state("0.0.1", needs: "0.2.0") == .requiresOrbit(later, for: nil))
    }

    @Test func anOldInstalledMoonNamesTheVersionThatNeedsOrbit() throws {
        #expect(try state("0.0.2", needs: "0.2.0", record: record(one)) == .requiresOrbit(later, for: two))
    }

    @Test func anOlderCatalogOffersNothing() throws {
        #expect(try state("0.0.1", record: record(two)) == .installed)
    }

    @Test func aMoonThatIsOffIsInstalled() throws {
        #expect(try state("0.0.1", record: record(one, isOn: false)) == .installed)
    }

    @Test func aFailedDownloadComesFirst() throws {
        #expect(try state("0.0.2", record: record(one), download: .failed) == .failed)
    }

    private func record(_ version: AppVersion, next: AppVersion? = nil, isOn: Bool = true) -> MoonRecord {
        MoonRecord(id: "com.joaocasarin.orbit.a", version: version, nextVersion: next, isOn: isOn)
    }

    private func state(
        _ version: String, needs: String = "0.0.1", record: MoonRecord? = nil, loaded: AppVersion? = nil,
        download: Download? = nil
    ) throws -> RowState {
        let data = try signed(["moons": [entry("a", ["version": version, "minimumOrbit": needs])]])
        let moon = try #require(try Catalog(signed: data, key: signingKey.publicKey.rawRepresentation).moons.first)
        return .of(moon, record: record, loaded: loaded, download: download, orbit: one)
    }
}
