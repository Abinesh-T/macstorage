import Foundation
import Observation

/// State for the Programming screen: the languages found, which one is open,
/// and deleting one cache at a time. Python's environments come from
/// `PythonModel`; this model only needs to know whether there are any.
@MainActor
@Observable
public final class ProgrammingModel {
    public enum Phase: Equatable {
        case loading
        case ready
        case working(path: String)
    }

    public private(set) var phase: Phase = .loading
    public private(set) var report: DevReport = .empty
    public private(set) var notice: String?
    public var selectedToolID: DevTool.ID?
    public var errorMessage: String?

    private let engine: (any Engine)?

    public init(engine: (any Engine)?) {
        self.engine = engine
        if engine == nil { phase = .ready }
    }

    /// The languages to list. Python is listed for its environments even when
    /// no Python runtime or cache was found.
    public func tools(hasPythonEnvs: Bool) -> [DevTool] {
        guard hasPythonEnvs, !report.tools.contains(where: { $0.id == "python" }) else { return report.tools }
        return [DevTool(id: "python", label: "Python", items: [])] + report.tools
    }

    public func tool(_ id: DevTool.ID?) -> DevTool? { report.tools.first { $0.id == id } }

    public func isWorking(on item: DevItem) -> Bool { phase == .working(path: item.path) }

    public func load() async {
        guard let engine else { return }
        phase = .loading
        defer { phase = .ready }
        do {
            report = try await engine.devTools()
            if selectedToolID == nil { selectedToolID = report.tools.first?.id }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Deletes a cache through the engine's manifest check (`--apply --only`).
    public func delete(_ item: DevItem) async {
        guard let engine, phase == .ready, item.canDelete else { return }
        phase = .working(path: item.path)
        defer { phase = .ready }
        do {
            _ = try await engine.delete(paths: [item.path])
            notice = "\(item.name) deleted"
        } catch {
            errorMessage = error.localizedDescription
        }
        // Reload either way, so sizes show what is true now.
        if let fresh = try? await engine.devTools() { report = fresh }
    }

    public func dismissNotice() { notice = nil }
}
