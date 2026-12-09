import XCTest
@testable import MacStorageKit

private actor FakeAppsEngine: Engine {
    private var apps: [InstalledApp]
    private let plans: [String: UninstallPlan]
    private let failUninstall: Bool
    private(set) var uninstalled: [String] = []
    private(set) var removedLinked: [String] = []

    init(apps: [InstalledApp], plans: [String: UninstallPlan], failUninstall: Bool = false) {
        self.apps = apps
        self.plans = plans
        self.failUninstall = failUninstall
    }

    func scan() async throws -> ScanReport { throw EngineError.engineNotFound }
    func delete(paths: [String]) async throws -> String { "" }
    func installedApps() async throws -> [InstalledApp] { apps }

    func uninstallPlan(appPath: String) async throws -> UninstallPlan {
        guard let plan = plans[appPath] else { throw EngineError.failed(status: 2, output: "cannot uninstall") }
        return plan
    }

    func uninstall(appPath: String) async throws -> String {
        if failUninstall { throw EngineError.failed(status: 1, output: "it may belong to an administrator") }
        uninstalled.append(appPath)
        apps.removeAll { $0.path == appPath }
        return "ok"
    }

    func removeLinked(appPath: String, paths: [String]) async throws -> String {
        if failUninstall { throw EngineError.failed(status: 1, output: "macOS may be protecting it") }
        removedLinked.append(contentsOf: paths)
        return "ok"
    }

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

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

private let appsJSON = """
{"apps":[
 {"name":"Small","path":"/Applications/Small.app","id":"com.example.small","bytes":1000,"running":false},
 {"name":"Big Editor","path":"/Applications/Big Editor.app","id":"org.tools.bigeditor","bytes":9000,"running":false},
 {"name":"Busy","path":"/Applications/Busy.app","id":"com.example.busy","bytes":5000,"running":true}
]}
"""

private func planJSON(path: String, name: String, running: Bool) -> String {
    """
    {"name":"\(name)","path":"\(path)","id":"x.y","running":\(running),"total":9340,"items":[
     {"a":"\(path)","p":"\(path)","s":9000,"kind":"app","l":0},
     {"a":"/Users/t/Library/Caches/x.y","p":"~/Library/Caches/x.y","s":300,"kind":"data","l":2},
     {"a":"/Users/t/Library/Preferences/x.y.plist","p":"~/Library/Preferences/x.y.plist","s":40,"kind":"data","l":3},
     {"a":"/usr/local/bin/xy","p":"/usr/local/bin/xy","s":0,"kind":"link","l":3}]}
    """
}

@MainActor
final class UninstallModelTests: XCTestCase {
    private func loaded(failUninstall: Bool = false) async throws -> (UninstallModel, FakeAppsEngine) {
        let apps = try decode(InstalledAppList.self, appsJSON).apps
        let plans = [
            "/Applications/Big Editor.app": try decode(UninstallPlan.self, planJSON(path: "/Applications/Big Editor.app", name: "Big Editor", running: false)),
            "/Applications/Busy.app": try decode(UninstallPlan.self, planJSON(path: "/Applications/Busy.app", name: "Busy", running: true)),
        ]
        let engine = FakeAppsEngine(apps: apps, plans: plans, failUninstall: failUninstall)
        let model = UninstallModel(engine: engine)
        await model.load()
        return (model, engine)
    }

    func testDecodesAppsAndPlan() throws {
        let apps = try decode(InstalledAppList.self, appsJSON).apps
        XCTAssertEqual(apps[1].bundleID, "org.tools.bigeditor")
        let plan = try decode(UninstallPlan.self, planJSON(path: "/Applications/A.app", name: "A", running: false))
        XCTAssertEqual(plan.items.count, 4)
        XCTAssertEqual(plan.leftovers.map(\.displayPath),
                       ["~/Library/Caches/x.y", "~/Library/Preferences/x.y.plist", "/usr/local/bin/xy"])
        XCTAssertNil(plan.items[0].level, "the app bundle has no tier")
        XCTAssertEqual(plan.leftovers.map(\.level), [.safe, .deep, .deep])
        XCTAssertEqual(plan.leftovers.last?.kind, .link)
        XCTAssertEqual(plan.total, plan.items.reduce(0) { $0 + $1.bytes })
    }

    func testAppsAreListedLargestFirstAndSearchable() async throws {
        let (model, _) = try await loaded()
        XCTAssertEqual(model.visibleApps.map(\.name), ["Big Editor", "Busy", "Small"])
        model.searchText = "editor"
        XCTAssertEqual(model.visibleApps.map(\.name), ["Big Editor"])
        model.searchText = "com.example"
        XCTAssertEqual(model.visibleApps.map(\.name), ["Busy", "Small"])
    }

    func testNothingIsUninstalledUntilThePlanIsConfirmed() async throws {
        let (model, engine) = try await loaded()
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        await model.prepare(app)
        XCTAssertEqual(model.plan?.name, "Big Editor")
        var uninstalled = await engine.uninstalled
        XCTAssertTrue(uninstalled.isEmpty, "showing the plan must not act")

        model.cancelPlan()
        await model.confirmUninstall()
        uninstalled = await engine.uninstalled
        XCTAssertTrue(uninstalled.isEmpty, "a cancelled plan must not act")

        await model.prepare(app)
        await model.confirmUninstall()
        uninstalled = await engine.uninstalled
        XCTAssertEqual(uninstalled, ["/Applications/Big Editor.app"])
        XCTAssertTrue(try XCTUnwrap(model.notice).contains("Big Editor"))
        XCTAssertNil(model.plan)
        XCTAssertFalse(model.apps.contains { $0.name == "Big Editor" })
    }

    func testARunningAppIsNeverUninstalled() async throws {
        let (model, engine) = try await loaded()
        let busy = try XCTUnwrap(model.apps.first { $0.name == "Busy" })
        await model.prepare(busy)
        await model.confirmUninstall()
        let uninstalled = await engine.uninstalled
        XCTAssertTrue(uninstalled.isEmpty)
        XCTAssertNil(model.notice)
    }

    func testFailuresAreShownToTheUser() async throws {
        let (model, _) = try await loaded(failUninstall: true)
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        await model.prepare(app)
        await model.confirmUninstall()
        XCTAssertTrue(try XCTUnwrap(model.errorMessage).contains("administrator"))
        XCTAssertNil(model.notice)

        model.errorMessage = nil
        let small = try XCTUnwrap(model.apps.first { $0.name == "Small" })   // the engine has no plan for it
        await model.prepare(small)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(model.plan)
    }

    // MARK: Linked files

    private let cache = "/Users/t/Library/Caches/x.y"
    private let prefs = "/Users/t/Library/Preferences/x.y.plist"

    func testOpeningARowLoadsItsLinkedFilesWithNothingTicked() async throws {
        let (model, _) = try await loaded()
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        XCTAssertNil(model.linkedItems(of: app))
        await model.toggleExpanded(app)
        XCTAssertTrue(model.isExpanded(app))
        XCTAssertEqual(model.linkedItems(of: app)?.count, 3)
        XCTAssertTrue(model.tickedItems(of: app).isEmpty)
        await model.toggleExpanded(app)
        XCTAssertFalse(model.isExpanded(app))
    }

    func testTheAppItselfCannotBeTicked() async throws {
        let (model, _) = try await loaded()
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        await model.toggleExpanded(app)
        let bundle = try XCTUnwrap(model.details[app.path]?.items.first { $0.kind == .app })
        model.toggle(bundle, of: app)
        XCTAssertTrue(model.tickedItems(of: app).isEmpty)
    }

    func testOnlyTickedLinkedFilesAreRemovedAndTheAppStays() async throws {
        let (model, engine) = try await loaded()
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        await model.toggleExpanded(app)
        let items = try XCTUnwrap(model.linkedItems(of: app))
        let cacheItem = try XCTUnwrap(items.first { $0.path == cache })
        model.toggle(cacheItem, of: app)
        XCTAssertEqual(model.tickedBytes(of: app), cacheItem.bytes)

        await model.removeTicked(of: app)
        let removed = await engine.removedLinked
        let uninstalled = await engine.uninstalled
        XCTAssertEqual(removed, [cache])
        XCTAssertTrue(uninstalled.isEmpty, "removing linked files must not uninstall the app")
        XCTAssertTrue(model.apps.contains { $0.name == "Big Editor" })
        XCTAssertTrue(try XCTUnwrap(model.notice).contains("still installed"))
        XCTAssertTrue(model.tickedItems(of: app).isEmpty)
    }

    func testTickCachesTicksTheSafeTierOnly() async throws {
        let (model, _) = try await loaded()
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        await model.toggleExpanded(app)
        model.tick(level: .safe, of: app)
        XCTAssertEqual(model.tickedItems(of: app).map(\.path), [cache])
        XCTAssertFalse(model.tickedItems(of: app).contains { $0.path == prefs })
    }

    func testNothingIsRemovedWithoutATickOrWhileTheAppRuns() async throws {
        let (model, engine) = try await loaded()
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        await model.toggleExpanded(app)
        await model.removeTicked(of: app)

        let busy = try XCTUnwrap(model.apps.first { $0.name == "Busy" })
        await model.toggleExpanded(busy)
        let item = try XCTUnwrap(model.linkedItems(of: busy)?.first)
        model.toggle(item, of: busy)
        await model.removeTicked(of: busy)
        let removed = await engine.removedLinked
        XCTAssertTrue(removed.isEmpty)
    }

    func testAFailedRemovalIsShownToTheUser() async throws {
        let (model, _) = try await loaded(failUninstall: true)
        let app = try XCTUnwrap(model.apps.first { $0.name == "Big Editor" })
        await model.toggleExpanded(app)
        model.tick(level: .safe, of: app)
        await model.removeTicked(of: app)
        XCTAssertTrue(try XCTUnwrap(model.errorMessage).contains("protecting"))
        XCTAssertNil(model.notice)
    }
}
