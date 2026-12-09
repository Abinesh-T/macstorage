import XCTest
@testable import MacStorageKit

private actor FakeLogEngine: Engine {
    private var json: String
    private let fail: Bool

    init(json: String, fail: Bool = false) {
        self.json = json
        self.fail = fail
    }

    func append(_ json: String) { self.json = json }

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
    func pythonEnvs() async throws -> [PythonEnv] { [] }
    func rebuildEnv(path: String) async throws -> String { "" }
    func removeEnv(path: String) async throws -> String { "" }

    func devTools() async throws -> DevReport { .empty }

    func activityLog() async throws -> ActivityLog {
        if fail { throw EngineError.failed(status: 1, output: "cannot read the log") }
        return try JSONDecoder().decode(ActivityLog.self, from: Data(json.utf8))
    }
}

// The shape `macstorage --log --json` prints, newest first.
private let logJSON = #"""
{"path":"/Users/me/Library/Logs/macstorage/macstorage.log","entries":[
 {"time":"2026-12-09 12:12:00","by":"app","exit":2,"secs":3,"command":"macstorage --link /Volumes/SSD --only /opt/miniconda3/envs --apply","output":"  fail    not enough free space\n  nothing was moved"},
 {"time":"2026-12-09 12:10:00","by":"terminal","exit":0,"secs":41,"command":"macstorage --venvs --rebuild --only /Users/me/My\\ Project/.venv --apply","output":"  ok      rebuilt"}
]}
"""#

@MainActor
final class LogModelTests: XCTestCase {
    func testEntriesDecodeNewestFirstAndTheNewestIsOpened() async throws {
        let model = LogModel(engine: FakeLogEngine(json: logJSON))
        await model.load()

        XCTAssertEqual(model.log.entries.count, 2)
        let newest = try XCTUnwrap(model.selected)
        XCTAssertEqual(newest.time, "2026-12-09 12:12:00")
        XCTAssertFalse(newest.succeeded)
        XCTAssertTrue(newest.byApp)
        XCTAssertEqual(newest.output, "  fail    not enough free space\n  nothing was moved")
        XCTAssertEqual(model.logFile?.path, "/Users/me/Library/Logs/macstorage/macstorage.log")
    }

    func testAnEntryKeepsItsIdWhenNewerOnesArrive() async throws {
        let engine = FakeLogEngine(json: logJSON)
        let model = LogModel(engine: engine)
        await model.load()
        let rebuildID = try XCTUnwrap(model.log.entries.last?.id)

        await engine.append(logJSON.replacingOccurrences(of: #""entries":["#, with: #"""
            "entries":[{"time":"2026-12-09 13:00:00","by":"app","exit":0,"secs":1,"command":"macstorage --unlink --only /Users/me/.gradle --apply","output":""},
            """#))
        await model.load()

        XCTAssertEqual(model.log.entries.count, 3)
        XCTAssertEqual(model.log.entries.last?.id, rebuildID)
    }

    func testTitleAndSubjectComeFromTheCommand() {
        func entry(_ command: String) -> LogEntry {
            LogEntry(id: 1, time: "", caller: "app", exitStatus: 0, seconds: 0, command: command, output: "")
        }
        let cases: [(String, String, String?)] = [
            ("macstorage --link /Volumes/SSD --only /Users/me/.gradle --apply", "Move to drive", "/Users/me/.gradle"),
            ("macstorage --unlink --only /Users/me/.gradle --apply", "Move back to this Mac", "/Users/me/.gradle"),
            ("macstorage --doctor --only /Users/me/.gradle --apply", "Relink", "/Users/me/.gradle"),
            ("macstorage --venvs --rebuild --only /p/My\\ App/.venv --apply", "Rebuild environment", "/p/My App/.venv"),
            ("macstorage --venvs --remove --only /p/x/.venv --apply", "Remove environment", "/p/x/.venv"),
            ("macstorage --uninstall /Applications/Zoom.app --apply", "Uninstall app", "/Applications/Zoom.app"),
            ("macstorage --uninstall /Applications/Zoom.app --apply --only /c", "Remove app files", "/c"),
            ("macstorage --system --apply --only logs", "Clean system files", "logs"),
            ("macstorage --apply --only /Users/me/.npm --only /Users/me/.Trash", "Delete selected items", "/Users/me/.Trash"),
            ("macstorage --deep --apply", "Clean up", nil),
        ]
        for (command, title, subject) in cases {
            XCTAssertEqual(entry(command).title, title, command)
            XCTAssertEqual(entry(command).subject, subject, command)
        }
    }

    func testAnEmptyLogHasNothingSelected() async {
        let model = LogModel(engine: FakeLogEngine(json: #"{"path":"/l","entries":[]}"#))
        await model.load()
        XCTAssertTrue(model.log.entries.isEmpty)
        XCTAssertNil(model.selected)
    }

    func testAFailureToReadTheLogIsShown() async {
        let model = LogModel(engine: FakeLogEngine(json: "", fail: true))
        await model.load()
        XCTAssertNotNil(model.errorMessage)
    }
}
