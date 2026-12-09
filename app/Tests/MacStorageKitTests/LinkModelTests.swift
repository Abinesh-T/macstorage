import XCTest
@testable import MacStorageKit

private actor FakeLinkEngine: Engine {
    private var report: LinkReport
    private let fail: Bool
    private(set) var calls: [String] = []

    init(report: LinkReport, fail: Bool = false) {
        self.report = report
        self.fail = fail
    }

    func scan() async throws -> ScanReport { throw EngineError.engineNotFound }
    func delete(paths: [String]) async throws -> String { "" }
    func installedApps() async throws -> [InstalledApp] { [] }
    func uninstallPlan(appPath: String) async throws -> UninstallPlan { throw EngineError.engineNotFound }
    func uninstall(appPath: String) async throws -> String { "" }
    func removeLinked(appPath: String, paths: [String]) async throws -> String { "" }
    func systemTasks() async throws -> [SystemTask] { [] }
    func cleanSystem(taskIDs: [String]) async throws -> String { "" }
    func links() async throws -> LinkReport { report }

    func drives() async throws -> [ScanReport.Volume] { report.drives }
    func moveToDrive(path: String, drive: String) async throws -> String {
        try record("move \(path) \(drive)", path: path, to: .linked)
    }

    func moveBack(path: String) async throws -> String {
        try record("back \(path)", path: path, to: .local)
    }

    func relink(path: String) async throws -> String {
        try record("relink \(path)", path: path, to: .linked)
    }

    func pythonEnvs() async throws -> [PythonEnv] { [] }
    func rebuildEnv(path: String) async throws -> String { "" }
    func removeEnv(path: String) async throws -> String { "" }
    func activityLog() async throws -> ActivityLog { .empty }
    func devTools() async throws -> DevReport { .empty }

    private func record(_ call: String, path: String, to state: LinkFolder.State) throws -> String {
        if fail { throw EngineError.failed(status: 1, output: "Gradle caches is in use") }
        calls.append(call)
        let items = report.items.map { folder in
            folder.path == path
                ? LinkFolder(id: folder.id, label: folder.label, path: folder.path, destination: folder.destination,
                             state: state, bytes: folder.bytes, busy: folder.busy)
                : folder
        }
        report = LinkReport(target: report.target, mounted: report.mounted, free: report.free,
                            drives: report.drives, items: items)
        return "ok"
    }
}

private let avdBytes: Int64 = 12_000_000_000
private let npmBytes: Int64 = 700_000_000
private func reportJSON(target: String = "/Volumes/SSD", mounted: Bool = true, free: Int64 = 600_000_000_000,
                        avd: String = "local", npm: String = "linked", gradleBusy: Bool = true) -> String {
    """
    {"target":"\(target)","mounted":\(mounted),"free":\(mounted ? free : 0),
     "drives":\(mounted ? "[{\"name\":\"SSD\",\"path\":\"/Volumes/SSD\",\"total\":1000000000000,\"free\":\(free)}]" : "[]"),
     "items":[
      {"id":"android-avd","label":"Android emulators","p":"/Users/me/.android/avd","dest":"/Volumes/SSD/devcache/android-avd","state":"\(avd)","s":\(avdBytes),"busy":false},
      {"id":"npm","label":"npm cache","p":"/Users/me/.npm","dest":"/Volumes/SSD/devcache/npm","state":"\(npm)","s":\(npmBytes),"busy":false},
      {"id":"gradle","label":"Gradle caches","p":"/Users/me/.gradle","dest":"/Volumes/SSD/devcache/gradle","state":"local","s":1000,"busy":\(gradleBusy)},
      {"id":"m2","label":"Maven repository","p":"/Users/me/.m2","dest":"/Users/me/elsewhere","state":"elsewhere","s":0,"busy":false}
     ]}
    """
}

@MainActor
final class LinkModelTests: XCTestCase {
    private func loaded(_ json: String = reportJSON(), fail: Bool = false) async throws -> (LinkModel, FakeLinkEngine) {
        let report = try JSONDecoder().decode(LinkReport.self, from: Data(json.utf8))
        let engine = FakeLinkEngine(report: report, fail: fail)
        let model = LinkModel(engine: engine)
        await model.load()
        return (model, engine)
    }

    private func folder(_ model: LinkModel, _ id: String) throws -> LinkFolder {
        try XCTUnwrap(model.folders.first { $0.id == id })
    }

    func testEachFolderGetsTheActionItsStateAllows() async throws {
        let (model, _) = try await loaded()
        XCTAssertEqual(model.action(for: try folder(model, "android-avd")), .move)
        XCTAssertEqual(model.action(for: try folder(model, "npm")), .moveBack)
        guard case .unavailable = model.action(for: try folder(model, "gradle")) else {
            return XCTFail("a folder in use must not be movable")
        }
        guard case .unavailable = model.action(for: try folder(model, "m2")) else {
            return XCTFail("a link made by hand must be left alone")
        }
        XCTAssertEqual(model.bytesOnDrive, npmBytes)
        XCTAssertEqual(model.bytesMovable, avdBytes + 1000)
    }

    func testMovingAFolderUsesTheRememberedDriveAndReloads() async throws {
        let (model, engine) = try await loaded()
        XCTAssertFalse(model.canChooseDrive, "the drive is fixed while folders live on it")
        let avd = try folder(model, "android-avd")
        await model.perform(.move, on: avd)
        let calls = await engine.calls
        XCTAssertEqual(calls, ["move /Users/me/.android/avd /Volumes/SSD"])
        XCTAssertEqual(try folder(model, "android-avd").state, .linked)
        XCTAssertNotNil(model.notice)
        XCTAssertEqual(model.phase, .ready)
    }

    func testAFolderTooBigForTheDriveCannotMove() async throws {
        let (model, _) = try await loaded(reportJSON(free: avdBytes - 1))
        guard case .unavailable = model.action(for: try folder(model, "android-avd")) else {
            return XCTFail("a folder larger than the free space must not be movable")
        }
    }

    func testABrokenLinkOffersRelink() async throws {
        let (model, engine) = try await loaded(reportJSON(npm: "broken"))
        let npm = try folder(model, "npm")
        XCTAssertEqual(model.action(for: npm), .relink)
        await model.perform(.relink, on: npm)
        let calls = await engine.calls
        XCTAssertEqual(calls, ["relink /Users/me/.npm"])
    }

    func testAnUnpluggedDriveOffersNothing() async throws {
        let (model, _) = try await loaded(reportJSON(mounted: false, npm: "offline"))
        guard case let .unavailable(reason) = model.action(for: try folder(model, "npm")) else {
            return XCTFail("a folder on an unplugged drive cannot be acted on")
        }
        XCTAssertTrue(reason.contains("SSD"))
        guard case .unavailable = model.action(for: try folder(model, "android-avd")) else {
            return XCTFail("nothing can move with no drive plugged in")
        }
    }

    func testTheScreenIsShownOnlyWhileADriveIsPluggedIn() async throws {
        let (plugged, _) = try await loaded()
        XCTAssertTrue(plugged.hasDrive)
        // Folders already on the drive do not keep the screen: none of them can
        // be moved back or relinked until the drive returns.
        let (unplugged, _) = try await loaded(reportJSON(mounted: false, npm: "offline"))
        XCTAssertFalse(unplugged.hasDrive)
        XCTAssertFalse(LinkModel(engine: nil).hasDrive)
    }

    func testTheQuickDriveCheckDecidesWithoutLoadingFolders() async throws {
        let report = try JSONDecoder().decode(LinkReport.self, from: Data(reportJSON().utf8))
        let model = LinkModel(engine: FakeLinkEngine(report: report))
        await model.refreshDrives()
        XCTAssertTrue(model.hasDrive)
        XCTAssertTrue(model.folders.isEmpty)

        let none = try JSONDecoder().decode(LinkReport.self, from: Data(reportJSON(mounted: false, npm: "offline").utf8))
        let unplugged = LinkModel(engine: FakeLinkEngine(report: none))
        await unplugged.refreshDrives()
        XCTAssertFalse(unplugged.hasDrive)
    }

    func testWithNothingOnADriveTheFirstPluggedInDriveIsChosen() async throws {
        let (model, _) = try await loaded(reportJSON(target: "", npm: "local"))
        XCTAssertTrue(model.canChooseDrive)
        XCTAssertEqual(model.drive, "/Volumes/SSD")
    }

    func testAFailedMoveIsShownToTheUser() async throws {
        let (model, _) = try await loaded(fail: true)
        await model.perform(.move, on: try folder(model, "android-avd"))
        XCTAssertTrue(try XCTUnwrap(model.errorMessage).contains("in use"))
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.phase, .ready)
    }
}
