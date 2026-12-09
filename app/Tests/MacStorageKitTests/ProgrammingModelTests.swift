import XCTest
@testable import MacStorageKit

private actor FakeDevEngine: Engine {
    private var report: DevReport
    private let failDelete: Bool
    private(set) var deleted: [String] = []

    init(report: DevReport, failDelete: Bool = false) {
        self.report = report
        self.failDelete = failDelete
    }

    func scan() async throws -> ScanReport { throw EngineError.engineNotFound }

    func delete(paths: [String]) async throws -> String {
        if failDelete { throw EngineError.failed(status: 2, output: "not in the manifest, refusing") }
        deleted += paths
        report = DevReport(tools: report.tools.map { tool in
            DevTool(id: tool.id, label: tool.label, items: tool.items.filter { !paths.contains($0.path) })
        })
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
    func devTools() async throws -> DevReport { report }
    func activityLog() async throws -> ActivityLog { .empty }
}

// The shape `macstorage --dev --json` prints.
private let devJSON = """
{"tools":[
 {"id":"node","label":"Node.js","items":[
  {"k":"runtime","n":"v22.21.1","p":"/u/.nvm/versions/node/v22.21.1","s":500,"note":"nvm · default","free":0},
  {"k":"cache","n":"npm folder","p":"/u/.npm","s":800,"note":"on /Volumes/SSD/devcache/npm","free":0},
  {"k":"cache","n":"npm cache","p":"/u/.npm/_cacache","s":700,"note":"","free":700}
 ]},
 {"id":"android","label":"Android","items":[
  {"k":"device","n":"Pixel_8","p":"/u/.android/avd/Pixel_8.avd","s":9000,"note":"emulator","free":0}
 ]}
]}
"""

@MainActor
final class ProgrammingModelTests: XCTestCase {
    private func loaded(failDelete: Bool = false) async throws -> (ProgrammingModel, FakeDevEngine) {
        let report = try JSONDecoder().decode(DevReport.self, from: Data(devJSON.utf8))
        let engine = FakeDevEngine(report: report, failDelete: failDelete)
        let model = ProgrammingModel(engine: engine)
        await model.load()
        return (model, engine)
    }

    func testToolsDecodeAndTheFirstIsOpened() async throws {
        let (model, _) = try await loaded()
        XCTAssertEqual(model.report.tools.map(\.id), ["node", "android"])
        XCTAssertEqual(model.selectedToolID, "node")
        let node = try XCTUnwrap(model.tool("node"))
        XCTAssertEqual(node.items(of: .runtime).map(\.name), ["v22.21.1"])
        XCTAssertEqual(node.items(of: .cache).count, 2)
    }

    func testATotalCountsAFolderInsideAnotherOnce() async throws {
        let (model, _) = try await loaded()
        // 500 + 800; the npm cache's 700 is inside the npm folder.
        XCTAssertEqual(model.tool("node")?.totalBytes, 1300)
    }

    func testPythonIsListedForItsEnvironmentsAlone() async throws {
        let (model, _) = try await loaded()
        XCTAssertEqual(model.tools(hasPythonEnvs: false).map(\.id), ["node", "android"])
        XCTAssertEqual(model.tools(hasPythonEnvs: true).map(\.id), ["python", "node", "android"])
    }

    func testOnlyAManifestCacheCanBeDeleted() async throws {
        let (model, engine) = try await loaded()
        let node = try XCTUnwrap(model.tool("node"))
        let runtime = try XCTUnwrap(node.items.first { $0.name == "v22.21.1" })
        let cache = try XCTUnwrap(node.items.first { $0.name == "npm cache" })

        await model.delete(runtime)
        let afterRuntime = await engine.deleted
        XCTAssertEqual(afterRuntime, [])

        await model.delete(cache)
        let afterCache = await engine.deleted
        XCTAssertEqual(afterCache, ["/u/.npm/_cacache"])
        XCTAssertEqual(model.notice, "npm cache deleted")
        XCTAssertNil(model.tool("node")?.items.first { $0.name == "npm cache" })
    }

    func testAFailedDeleteIsShown() async throws {
        let (model, _) = try await loaded(failDelete: true)
        let cache = try XCTUnwrap(model.tool("node")?.items.first { $0.canDelete })
        await model.delete(cache)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(model.phase, .ready)
    }
}
