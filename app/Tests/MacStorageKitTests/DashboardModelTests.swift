import XCTest
@testable import MacStorageKit

/// An engine that answers from memory and records what it was asked to delete.
private actor FakeEngine: Engine {
    private var report: ScanReport
    private(set) var deleted: [[String]] = []
    private let failDelete: Bool

    init(report: ScanReport, failDelete: Bool = false) {
        self.report = report
        self.failDelete = failDelete
    }

    func scan() async throws -> ScanReport { report }

    func delete(paths: [String]) async throws -> String {
        deleted.append(paths)
        if failDelete { throw EngineError.failed(status: 2, output: "not in the manifest") }
        let freed = report.items.filter { paths.contains($0.path) }.reduce(Int64(0)) { $0 + $1.bytes }
        report = ScanReport(
            version: report.version, generated: report.generated,
            disk: .init(total: report.disk.total, free: report.disk.free + freed),
            categories: report.categories,
            items: report.items.filter { !paths.contains($0.path) }
        )
        return "ok"
    }

    func installedApps() async throws -> [InstalledApp] { [] }
    func uninstallPlan(appPath: String) async throws -> UninstallPlan { throw EngineError.engineNotFound }
    func uninstall(appPath: String) async throws -> String { "" }
    func removeLinked(appPath: String, paths: [String]) async throws -> String { "" }
    func systemTasks() async throws -> [SystemTask] { [] }
    func cleanSystem(taskIDs: [String]) async throws -> String { "" }
    func links() async throws -> LinkReport { .empty }
    func drives() async throws -> [ScanReport.Volume] { [] }
    func moveToDrive(path: String, drive: String) async throws -> String { "" }
    func moveBack(path: String) async throws -> String { "" }
    func relink(path: String) async throws -> String { "" }
    func pythonEnvs() async throws -> [PythonEnv] { [] }
    func rebuildEnv(path: String) async throws -> String { "" }
    func removeEnv(path: String) async throws -> String { "" }
    func activityLog() async throws -> ActivityLog { .empty }
    func devTools() async throws -> DevReport { .empty }
}

private extension ScanReport {
    init(version: String, generated: String, disk: Disk, categories: [Category], items: [Item]) {
        self = try! JSONDecoder().decode(ScanReport.self, from: Data(Self.json(
            version: version, generated: generated, disk: disk, categories: categories, items: items
        ).utf8))
    }

    static func json(version: String, generated: String, disk: Disk, categories: [Category], items: [Item]) -> String {
        let cats = categories.map { #"{"id":"\#($0.id)","label":"\#($0.label)"}"# }.joined(separator: ",")
        let rows = items.map {
            #"{"c":"\#($0.category)","p":"\#($0.displayPath)","a":"\#($0.path)","s":\#($0.bytes),"l":\#($0.level.rawValue),"w":"\#($0.why)"}"#
        }.joined(separator: ",")
        return #"{"version":"\#(version)","generated":"\#(generated)","level":2,"disk":{"total":\#(disk.total),"free":\#(disk.free)},"categories":[\#(cats)],"items":[\#(rows)]}"#
    }
}

/// Sizes are chosen so every expected total below is recomputed from these values.
private let trash: Int64 = 3_000
private let npm: Int64 = 40_000
private let yarn: Int64 = 9_000
private let deviceSupport: Int64 = 38_000
private let diskTotal: Int64 = 1_000_000
private let diskFree: Int64 = 200_000

private let sampleJSON = """
{"version":"1.0.0","generated":"2026-12-08 21:00","level":2,
 "disk":{"total":\(diskTotal),"free":\(diskFree)},
 "categories":[{"id":"junk","label":"Junk"},{"id":"node","label":"Node / JavaScript"},
               {"id":"xcode","label":"Xcode / iOS"},{"id":"python","label":"Python / PHP"}],
 "items":[
  {"c":"junk","p":"~/.Trash","a":"/Users/t/.Trash","s":\(trash),"l":1,"w":"emptied trash"},
  {"c":"node","p":"~/Library/Caches/Yarn","a":"/Users/t/Library/Caches/Yarn","s":\(yarn),"l":2,"w":""},
  {"c":"node","p":"~/.npm/_cacache","a":"/Users/t/.npm/_cacache","s":\(npm),"l":2,"w":"npm tarball cache"},
  {"c":"xcode","p":"~/Library/Developer/Xcode/iOS DeviceSupport","a":"/Users/t/Library/Developer/Xcode/iOS DeviceSupport","s":\(deviceSupport),"l":3,"w":""}
 ]}
"""

private func sampleReport() throws -> ScanReport {
    try JSONDecoder().decode(ScanReport.self, from: Data(sampleJSON.utf8))
}

@MainActor
final class DashboardModelTests: XCTestCase {
    private func loadedModel(failDelete: Bool = false) async throws -> (DashboardModel, FakeEngine) {
        let engine = FakeEngine(report: try sampleReport(), failDelete: failDelete)
        let model = DashboardModel(engine: engine)
        await model.scan()
        return (model, engine)
    }

    func testDecodesTheEngineDocument() throws {
        let report = try sampleReport()
        XCTAssertEqual(report.items.count, 4)
        XCTAssertEqual(report.items[0].path, "/Users/t/.Trash")
        XCTAssertEqual(report.items[0].displayPath, "~/.Trash")
        XCTAssertEqual(report.items[0].level, .junk)
        XCTAssertEqual(report.disk.free, diskFree)
    }

    func testFirstScanTicksTheSafeTiersOnly() async throws {
        let (model, _) = try await loadedModel()
        XCTAssertEqual(model.selectedBytes, trash + npm + yarn)
        XCTAssertEqual(model.matchingLevel, .safe)
        XCTAssertFalse(model.selection.contains("/Users/t/Library/Developer/Xcode/iOS DeviceSupport"))
    }

    func testGroupsDropEmptyCategoriesAndSortLargestFirst() async throws {
        let (model, _) = try await loadedModel()
        XCTAssertEqual(model.groups.map(\.id), ["node", "xcode", "junk"])
        XCTAssertEqual(model.groups[0].items.map(\.bytes), [npm, yarn])
        XCTAssertEqual(model.largestGroupBytes, npm + yarn)
    }

    func testDiskNumbersFollowTheSelection() async throws {
        let (model, _) = try await loadedModel()
        model.select(level: .deep)
        let all = trash + npm + yarn + deviceSupport
        XCTAssertEqual(model.selectedBytes, all)
        XCTAssertEqual(model.freeAfterBytes, diskFree + all)
        XCTAssertEqual(model.keptBytes, diskTotal - diskFree - all)
        model.select(level: .junk)
        XCTAssertEqual(model.selectedBytes, trash)
    }

    func testTogglingACategoryAndAnItem() async throws {
        let (model, _) = try await loadedModel()
        let node = try XCTUnwrap(model.groups.first { $0.id == "node" })
        XCTAssertEqual(model.state(of: node), .all)
        model.toggle(node.items[0])
        XCTAssertEqual(model.state(of: node), .some)
        XCTAssertEqual(model.selectedBytes(in: node), yarn)
        XCTAssertNil(model.matchingLevel, "a hand-edited selection is no longer a preset")
        model.toggle(node)                       // partly ticked -> tick all
        XCTAssertEqual(model.state(of: node), .all)
        model.toggle(node)                       // fully ticked -> clear
        XCTAssertEqual(model.state(of: node), .none)
    }

    func testCleanDeletesExactlyTheTickedPathsAndRescans() async throws {
        let (model, engine) = try await loadedModel()
        model.select(level: .junk)
        await model.cleanSelected()
        let deleted = await engine.deleted
        XCTAssertEqual(deleted, [["/Users/t/.Trash"]])
        XCTAssertEqual(model.lastFreed, trash)
        XCTAssertEqual(model.freeBytes, diskFree + trash)
        XCTAssertNil(model.groups.first { $0.id == "junk" })
        XCTAssertTrue(model.selection.isEmpty, "deleted paths leave the selection")
        XCTAssertEqual(model.phase, .ready)
    }

    func testCleanWithNothingTickedAsksTheEngineForNothing() async throws {
        let (model, engine) = try await loadedModel()
        model.clearSelection()
        await model.cleanSelected()
        let deleted = await engine.deleted
        XCTAssertTrue(deleted.isEmpty)
    }

    func testAFailedCleanIsShownToTheUser() async throws {
        let (model, _) = try await loadedModel(failDelete: true)
        await model.cleanSelected()
        XCTAssertTrue(try XCTUnwrap(model.errorMessage).contains("not in the manifest"))
        XCTAssertNil(model.lastFreed)
        XCTAssertEqual(model.phase, .ready)
    }

    func testAMissingEngineIsReportedNotSilent() {
        let model = DashboardModel(engine: nil, startupError: EngineError.engineNotFound.localizedDescription)
        XCTAssertEqual(model.phase, .ready)
        XCTAssertNotNil(model.errorMessage)
    }

    // MARK: External disks

    private let gradle: Int64 = 70_000
    private let volumeTotal: Int64 = 5_000_000
    private let volumeFree: Int64 = 900_000

    /// The sample report plus one external disk holding a relocated Gradle cache.
    private func modelWithExternalDisk() async throws -> DashboardModel {
        let json = sampleJSON
            .replacingOccurrences(
                of: #""categories":["#,
                with: #""volumes":[{"name":"Work","path":"/Volumes/Work","total":\#(volumeTotal),"free":\#(volumeFree)}],"categories":[{"id":"android","label":"Android"},"#
            )
            .replacingOccurrences(
                of: #""items":["#,
                with: #""items":[{"c":"android","p":"~/.gradle/caches","a":"/Users/t/.gradle/caches","s":\#(gradle),"l":2,"w":"","v":"/Volumes/Work"},"#
            )
        let report = try JSONDecoder().decode(ScanReport.self, from: Data(json.utf8))
        let model = DashboardModel(engine: FakeEngine(report: report, failDelete: false))
        await model.scan()
        return model
    }

    func testBytesOnAnExternalDiskDoNotCountTowardsTheInternalDisk() async throws {
        let model = try await modelWithExternalDisk()
        let onInternal = trash + npm + yarn
        XCTAssertEqual(model.selectedBytes, onInternal + gradle)
        XCTAssertEqual(model.freeAfterBytes, diskFree + onInternal)
        XCTAssertEqual(model.keptBytes, diskTotal - diskFree - onInternal)
    }

    func testEachDiskReportsItsOwnSelection() async throws {
        let model = try await modelWithExternalDisk()
        XCTAssertEqual(model.disks.map(\.id), ["", "/Volumes/Work"])
        let external = try XCTUnwrap(model.disks.last)
        XCTAssertEqual(external.selected, gradle)
        XCTAssertEqual(external.freeAfter, volumeFree + gradle)
        XCTAssertEqual(external.kept, volumeTotal - volumeFree - gradle)
        XCTAssertEqual(model.disks[0].selected, trash + npm + yarn)
    }

    func testAScanWithoutVolumesShowsOnlyTheInternalDisk() async throws {
        let (model, _) = try await loadedModel()
        XCTAssertEqual(model.disks.map(\.id), [""])
        XCTAssertTrue(model.items.allSatisfy(\.isOnInternalDisk))
    }

    // MARK: Review items

    func testReviewItemsAreNeverPartOfAPreset() async throws {
        let backup: Int64 = 2_000_000
        let json = sampleJSON.replacingOccurrences(
            of: #""items":["#,
            with: #""items":[{"c":"backups","p":"~/Projects/dump.sql.bak","a":"/Users/t/Projects/dump.sql.bak","s":\#(backup),"l":4,"w":"yours to judge"},"#
        )
        let report = try JSONDecoder().decode(ScanReport.self, from: Data(json.utf8))
        let model = DashboardModel(engine: FakeEngine(report: report, failDelete: false))
        await model.scan()
        let item = try XCTUnwrap(model.items.first { $0.level == .review })
        XCTAssertFalse(model.isSelected(item), "the first scan must not tick a review item")
        model.select(level: .deep)
        XCTAssertFalse(model.isSelected(item), "no preset may tick a review item")
        XCTAssertFalse(CleanupLevel.presets.contains(.review))

        model.toggle(item)
        XCTAssertTrue(model.isSelected(item))
        XCTAssertNil(model.matchingLevel, "a hand-picked review item matches no preset")
        XCTAssertEqual(model.selectedBytes, trash + npm + yarn + deviceSupport + backup)
    }
}

final class ByteFormatTests: XCTestCase {
    func testMatchesTheEngineFormat() {
        XCTAssertEqual(ByteFormat.string(0), "0 B")
        XCTAssertEqual(ByteFormat.string(1023), "1023 B")
        XCTAssertEqual(ByteFormat.string(1024), "1.0 KB")
        XCTAssertEqual(ByteFormat.string(1536), "1.5 KB")
        XCTAssertEqual(ByteFormat.string(5 * 1024 * 1024 * 1024), "5.0 GB")
        XCTAssertEqual(ByteFormat.string(-5), "0 B")
    }
}
