import AppKit
import MacStorageKit
import SwiftUI

@main
struct MacStorageApp: App {
    @State private var models = MacStorageApp.makeModels()

    init() {
        // Lets the window come forward when the binary is started outside an
        // .app bundle (`swift run`); a no-op for the bundled app.
        NSApplication.shared.setActivationPolicy(.regular)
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
                LinksView(model: models.links)
                    .tabItem { Label("External Drive", systemImage: "externaldrive") }
                PythonView(model: models.python)
                    .tabItem { Label("Python", systemImage: "chevron.left.forwardslash.chevron.right") }
            }
            .frame(minWidth: 780, minHeight: 600)
        }
        .defaultSize(width: 920, height: 760)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Rescan") {
                    Task {
                        await models.dashboard.scan()
                        await models.uninstall.load()
                        await models.system.load()
                        await models.links.load()
                        await models.python.load()
                    }
                }
                .keyboardShortcut("r")
            }
        }
    }

    /// Every screen shares one engine; if it cannot be found, the dashboard says so.
    private static func makeModels()
        -> (dashboard: DashboardModel, uninstall: UninstallModel, system: SystemModel, links: LinkModel,
            python: PythonModel) {
        do {
            let engine = try EngineService.bundled()
            return (DashboardModel(engine: engine), UninstallModel(engine: engine),
                    SystemModel(engine: engine), LinkModel(engine: engine), PythonModel(engine: engine))
        } catch {
            return (DashboardModel(engine: nil, startupError: error.localizedDescription),
                    UninstallModel(engine: nil), SystemModel(engine: nil), LinkModel(engine: nil),
                    PythonModel(engine: nil))
        }
    }
}
