import XCTest
@testable import MacStorageKit

private actor FakeSystemEngine: Engine {
    private var tasks: [SystemTask]
    private let fail: Bool
    private(set) var cleaned: [String] = []

    init(tasks: [SystemTask], fail: Bool = false) {
        self.tasks = tasks
        self.fail = fail
    }

    func scan() async throws -> ScanReport { throw EngineError.engineNotFound }
    func delete(paths: [String]) async throws -> String { "" }
    func installedApps() async throws -> [InstalledApp] { [] }
    func uninstallPlan(appPath: String) async throws -> UninstallPlan { throw EngineError.engineNotFound }
    func uninstall(appPath: String) async throws -> String { "" }
    func removeLinked(appPath: String, paths: [String]) async throws -> String { "" }
    func systemTasks() async throws -> [SystemTask] { tasks }

    func cleanSystem(taskIDs: [String]) async throws -> String {
        if fail { throw EngineError.failed(status: 1, output: "the administrator password was not given") }
        cleaned.append(contentsOf: taskIDs)
        tasks.removeAll { taskIDs.contains($0.id) }
        return "ok"
    }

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

private let logBytes: Int64 = 1_700_000
private let rotatedBytes: Int64 = 19_000
private let tasksJSON = """
{"tasks":[
 {"id":"logs","label":"System log archive","bytes":\(logBytes),"command":"/usr/bin/log erase --all"},
 {"id":"rotated","label":"Old rotated logs","bytes":\(rotatedBytes),"command":"/usr/bin/find /private/var/log -delete"},
 {"id":"snapshots","label":"Time Machine local snapshots","bytes":1,"command":"/usr/bin/tmutil deletelocalsnapshots /"}
]}
"""

@MainActor
final class SystemModelTests: XCTestCase {
    private func loaded(fail: Bool = false) async throws -> (SystemModel, FakeSystemEngine) {
        let tasks = try JSONDecoder().decode(SystemTaskList.self, from: Data(tasksJSON.utf8)).tasks
        let engine = FakeSystemEngine(tasks: tasks, fail: fail)
        let model = SystemModel(engine: engine)
        await model.load()
        return (model, engine)
    }

    func testNothingIsTickedUntilTheUserTicksIt() async throws {
        let (model, engine) = try await loaded()
        XCTAssertEqual(model.tasks.count, 3)
        XCTAssertTrue(model.tickedTasks.isEmpty)
        await model.cleanTicked()
        let cleaned = await engine.cleaned
        XCTAssertTrue(cleaned.isEmpty, "with nothing ticked, nothing may run")
    }

    func testOnlyTickedTasksRun() async throws {
        let (model, engine) = try await loaded()
        model.toggle(model.tasks[1])
        XCTAssertEqual(model.tickedBytes, rotatedBytes)
        await model.cleanTicked()
        let cleaned = await engine.cleaned
        XCTAssertEqual(cleaned, ["rotated"])
        XCTAssertNotNil(model.notice)
        XCTAssertFalse(model.tasks.contains { $0.id == "rotated" })
        XCTAssertTrue(model.tickedTasks.isEmpty)
    }

    func testATaskWithNoReportedSizeAddsNothingToTheTotal() async throws {
        let (model, _) = try await loaded()
        model.toggle(model.tasks[0])
        model.toggle(model.tasks[2])
        XCTAssertFalse(model.tasks[2].hasKnownSize)
        XCTAssertEqual(model.tickedBytes, logBytes)
    }

    func testARefusedPasswordIsShownToTheUser() async throws {
        let (model, _) = try await loaded(fail: true)
        model.toggle(model.tasks[0])
        await model.cleanTicked()
        XCTAssertTrue(try XCTUnwrap(model.errorMessage).contains("password"))
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.tasks.count, 3)
    }
}
