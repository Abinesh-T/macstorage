import AppKit
import MacStorageKit
import SwiftUI

/// One model per screen, all sharing one engine.
@MainActor
private struct Models {
    let dashboard: DashboardModel
    let uninstall: UninstallModel
    let system: SystemModel
    let links: LinkModel
    let python: PythonModel
    let programming: ProgrammingModel
    let log: LogModel

    /// If the engine cannot be found, the dashboard says so.
    static func make() -> Models {
        do {
            let engine = try EngineService.bundled()
            return Models(dashboard: DashboardModel(engine: engine), uninstall: UninstallModel(engine: engine),
                          system: SystemModel(engine: engine), links: LinkModel(engine: engine),
                          python: PythonModel(engine: engine), programming: ProgrammingModel(engine: engine),
                          log: LogModel(engine: engine))
        } catch {
            return Models(dashboard: DashboardModel(engine: nil, startupError: error.localizedDescription),
                          uninstall: UninstallModel(engine: nil), system: SystemModel(engine: nil),
                          links: LinkModel(engine: nil), python: PythonModel(engine: nil),
                          programming: ProgrammingModel(engine: nil), log: LogModel(engine: nil))
        }
    }

    func reloadAll() async {
        await dashboard.scan()
        await uninstall.load()
        await system.load()
        await links.refreshDrives()
        if links.hasDrive { await links.load() }
        await python.load()
        await programming.load()
    }
}

@main
struct MacStorageApp: App {
    @State private var models = Models.make()

    init() {
        // Lets the window come forward when the binary is started outside an
        // .app bundle (`swift run`); a no-op for the bundled app.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    /// A drive came or went: show or hide the tab, and refresh what it lists
    /// if it was already loaded.
    private func drivesChanged() async {
        await models.links.refreshDrives()
        if models.links.hasDrive && !models.links.folders.isEmpty { await models.links.load() }
    }

    var body: some Scene {
        Window("MacStorage", id: "main") {
            TabView {
                DashboardView(model: models.dashboard)
                    .tabItem { Label("Clean Up", systemImage: "sparkles") }
                UninstallView(model: models.uninstall)
                    .tabItem { Label("Uninstall Apps", systemImage: "trash") }
                SystemView(model: models.system)
                    .tabItem { Label("System Files", systemImage: "gearshape.2") }
                if models.links.hasDrive {
                    LinksView(model: models.links)
                        .tabItem { Label("External Drive", systemImage: "externaldrive") }
                }
                ProgrammingView(model: models.programming, python: models.python)
                    .tabItem { Label("Programming", systemImage: "chevron.left.forwardslash.chevron.right") }
            }
            .toolbar {
                ToolbarItem { ShowLogButton() }
            }
            // The External Drive tab exists only while a drive is plugged in,
            // so drives are looked for at launch and on every mount or eject.
            .task { await models.links.refreshDrives() }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in
                Task { await drivesChanged() }
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification)) { _ in
                Task { await drivesChanged() }
            }
            .modifier(ProvidesShowLog(log: models.log))
            .frame(minWidth: 780, minHeight: 600)
        }
        .defaultSize(width: 920, height: 760)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Rescan") { Task { await models.reloadAll() } }
                    .keyboardShortcut("r")
                ShowLogButton()
                    .modifier(ProvidesShowLog(log: models.log))
                    .keyboardShortcut("l")
            }
        }

        Window("Activity Log", id: LogView.windowID) {
            LogView(model: models.log)
        }
        .defaultSize(width: 900, height: 560)
    }
}
