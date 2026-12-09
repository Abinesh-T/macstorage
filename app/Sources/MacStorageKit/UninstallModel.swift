import Foundation
import Observation

/// State for the Uninstall screen: the app list, the plan for the app being
/// considered, and the uninstall itself.
@MainActor
@Observable
public final class UninstallModel {
    public enum Phase: Equatable {
        case loading
        case ready
        case planning
        case uninstalling
        /// Moving ticked linked files to the Trash while the app stays.
        case cleaning
    }

    public private(set) var phase: Phase = .loading
    public private(set) var apps: [InstalledApp] = []
    /// The plan awaiting confirmation; nil when none is on screen.
    public private(set) var plan: UninstallPlan?
    /// What the last action did, for the confirmation banner.
    public private(set) var notice: String?
    /// Apps whose row is open, by path.
    public private(set) var expanded: Set<String> = []
    /// The linked files found for each opened app, by app path.
    public private(set) var details: [String: UninstallPlan] = [:]
    /// Linked files ticked for removal, by app path. The bundle is never in here.
    public private(set) var ticked: [String: Set<String>] = [:]
    public var searchText = ""
    public var errorMessage: String?

    private let engine: (any Engine)?

    public init(engine: (any Engine)?) {
        self.engine = engine
        if engine == nil { phase = .ready }
    }

    /// Largest first, narrowed by the search field (name or bundle identifier).
    public var visibleApps: [InstalledApp] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let sorted = apps.sorted { $0.bytes > $1.bytes }
        guard !query.isEmpty else { return sorted }
        return sorted.filter {
            $0.name.localizedCaseInsensitiveContains(query) || $0.bundleID.localizedCaseInsensitiveContains(query)
        }
    }

    public func load() async {
        guard let engine else { return }
        phase = .loading
        defer { phase = .ready }
        do {
            apps = try await engine.installedApps()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Asks the engine what uninstalling this app would remove, for the user to confirm.
    public func prepare(_ app: InstalledApp) async {
        guard let engine, phase == .ready else { return }
        phase = .planning
        defer { phase = .ready }
        do {
            plan = try await engine.uninstallPlan(appPath: app.path)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func cancelPlan() { plan = nil }

    public func confirmUninstall() async {
        guard let engine, let plan, !plan.running else { return }
        phase = .uninstalling
        defer { phase = .ready }
        self.plan = nil
        do {
            _ = try await engine.uninstall(appPath: plan.path)
            notice = "\(plan.name) and its files were moved to the Trash"
        } catch {
            errorMessage = error.localizedDescription
        }
        forget(plan.path)
        // Reload either way: a partial failure may still have moved the app.
        if let fresh = try? await engine.installedApps() { apps = fresh }
    }

    public func dismissNotice() { notice = nil }

    // MARK: Linked files

    public func isExpanded(_ app: InstalledApp) -> Bool { expanded.contains(app.path) }
    public func linkedItems(of app: InstalledApp) -> [UninstallPlan.Item]? { details[app.path]?.leftovers }
    public func isTicked(_ item: UninstallPlan.Item, of app: InstalledApp) -> Bool {
        ticked[app.path]?.contains(item.path) ?? false
    }

    public func tickedItems(of app: InstalledApp) -> [UninstallPlan.Item] {
        linkedItems(of: app)?.filter { isTicked($0, of: app) } ?? []
    }

    public func tickedBytes(of app: InstalledApp) -> Int64 { tickedItems(of: app).reduce(0) { $0 + $1.bytes } }

    /// Opens or closes an app's row. Opening asks the engine for its linked files.
    public func toggleExpanded(_ app: InstalledApp) async {
        if expanded.contains(app.path) { expanded.remove(app.path); return }
        expanded.insert(app.path)
        if details[app.path] == nil { await loadDetails(app.path) }
    }

    /// Ticks or unticks one linked file. The bundle has no tier and cannot be ticked.
    public func toggle(_ item: UninstallPlan.Item, of app: InstalledApp) {
        guard item.kind != .app, !app.running else { return }
        var paths = ticked[app.path] ?? []
        if paths.contains(item.path) { paths.remove(item.path) } else { paths.insert(item.path) }
        ticked[app.path] = paths
    }

    /// Ticks every linked file at this tier, e.g. all of an app's caches.
    public func tick(level: CleanupLevel, of app: InstalledApp) {
        guard !app.running, let items = linkedItems(of: app) else { return }
        ticked[app.path] = Set(items.filter { $0.level == level }.map(\.path))
    }

    /// Moves the ticked linked files to the Trash. The app stays installed.
    public func removeTicked(of app: InstalledApp) async {
        let chosen = tickedItems(of: app)
        guard let engine, phase == .ready, !chosen.isEmpty, !app.running else { return }
        phase = .cleaning
        defer { phase = .ready }
        do {
            _ = try await engine.removeLinked(appPath: app.path, paths: chosen.map(\.path))
            let freed = chosen.reduce(0) { $0 + $1.bytes }
            notice = "\(chosen.count) linked \(chosen.count == 1 ? "item" : "items") of \(app.name) (\(ByteFormat.string(freed))) moved to the Trash. \(app.name) is still installed."
        } catch {
            errorMessage = error.localizedDescription
        }
        // Reload either way: some of them may have moved before a failure.
        ticked[app.path] = nil
        await loadDetails(app.path)
    }

    private func loadDetails(_ appPath: String) async {
        guard let engine else { return }
        do {
            details[appPath] = try await engine.uninstallPlan(appPath: appPath)
        } catch {
            errorMessage = error.localizedDescription
            expanded.remove(appPath)
        }
    }

    private func forget(_ appPath: String) {
        expanded.remove(appPath); details[appPath] = nil; ticked[appPath] = nil
    }
}
