import XCTest
@testable import MacStorageKit

private actor FakePythonEngine: Engine {
    private var envs: [PythonEnv]
    private let fail: Bool
    private(set) var calls: [String] = []

    init(envs: [PythonEnv], fail: Bool = false) {
        self.envs = envs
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
    func links() async throws -> LinkReport { .empty }
    func drives() async throws -> [ScanReport.Volume] { [] }
    func moveToDrive(path: String, drive: String) async throws -> String { "" }
    func moveBack(path: String) async throws -> String { "" }
    func relink(path: String) async throws -> String { "" }
    func pythonEnvs() async throws -> [PythonEnv] { envs }

    func rebuildEnv(path: String) async throws -> String {
        if fail { throw EngineError.failed(status: 1, output: "rebuild failed — the old environment is back as it was") }
        calls.append("rebuild \(path)")
        envs = envs.map { env in
            env.path == path
                ? PythonEnv(path: env.path, name: env.name, kind: env.kind, version: env.version, state: .ok,
                            bytes: env.bytes, idleDays: env.idleDays, busy: env.busy)
                : env
        }
        return "ok"
    }

    func removeEnv(path: String) async throws -> String {
        calls.append("remove \(path)")
        envs.removeAll { $0.path == path }
        return "ok"
    }

    func activityLog() async throws -> ActivityLog { .empty }
    func devTools() async throws -> DevReport { .empty }
}

private let envsJSON = """
{"conda":"/opt/miniconda3","items":[
 {"p":"/p/shop/.venv","name":"shop","kind":"venv","py":"3.13.5","state":"ok","s":500,"idle":3,"busy":false},
 {"p":"/p/algo/.venv","name":"algo","kind":"venv","py":"3.11.7","state":"broken","s":100,"idle":700,"busy":false},
 {"p":"/opt/miniconda3/envs/lab","name":"lab","kind":"conda","py":"","state":"ok","s":900,"idle":40,"busy":false},
 {"p":"/p/api/.venv","name":"api","kind":"venv","py":"3.14.3","state":"broken","s":50,"idle":1,"busy":true}
]}
"""

@MainActor
final class PythonModelTests: XCTestCase {
    private func loaded(fail: Bool = false) async throws -> (PythonModel, FakePythonEngine) {
        let envs = try JSONDecoder().decode(PythonEnvList.self, from: Data(envsJSON.utf8)).items
        let engine = FakePythonEngine(envs: envs, fail: fail)
        let model = PythonModel(engine: engine)
        await model.load()
        return (model, engine)
    }

    private func env(_ model: PythonModel, _ name: String) throws -> PythonEnv {
        try XCTUnwrap(model.envs.first { $0.name == name })
    }

    func testBrokenEnvironmentsComeFirstThenTheLargest() async throws {
        let (model, _) = try await loaded()
        XCTAssertEqual(model.envs.map(\.name), ["algo", "api", "lab", "shop"])
        XCTAssertEqual(model.brokenCount, 2)
        XCTAssertEqual(model.totalBytes, 1550)
    }

    func testOnlyABrokenVenvCanBeRebuiltAndNothingInUseCanBeTouched() async throws {
        let (model, _) = try await loaded()
        XCTAssertEqual(model.actions(for: try env(model, "algo")), [.rebuild, .moveToTrash])
        XCTAssertEqual(model.actions(for: try env(model, "shop")), [.moveToTrash])
        XCTAssertEqual(model.actions(for: try env(model, "lab")), [.moveToTrash], "conda envs are rebuilt with conda")
        XCTAssertEqual(model.actions(for: try env(model, "api")), [])
    }

    func testRebuildingRunsTheEngineAndReloads() async throws {
        let (model, engine) = try await loaded()
        await model.perform(.rebuild, on: try env(model, "algo"))
        let calls = await engine.calls
        XCTAssertEqual(calls, ["rebuild /p/algo/.venv"])
        XCTAssertEqual(try env(model, "algo").state, .ok)
        XCTAssertNotNil(model.notice)
    }

    func testAnActionTheEnvironmentDoesNotAllowNeverRuns() async throws {
        let (model, engine) = try await loaded()
        await model.perform(.rebuild, on: try env(model, "shop"))
        await model.perform(.moveToTrash, on: try env(model, "api"))
        let calls = await engine.calls
        XCTAssertTrue(calls.isEmpty)
    }

    func testAFailedRebuildIsShownToTheUser() async throws {
        let (model, _) = try await loaded(fail: true)
        await model.perform(.rebuild, on: try env(model, "algo"))
        XCTAssertTrue(try XCTUnwrap(model.errorMessage).contains("old environment is back"))
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.phase, .ready)
    }
}
