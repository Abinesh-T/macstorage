import Foundation
import Observation

/// State for the System Files screen: what root-owned files could go, which
/// are ticked, and the administrator cleanup itself.
@MainActor
@Observable
public final class SystemModel {
    public enum Phase: Equatable {
        case loading
        case ready
        case cleaning
    }

    public private(set) var phase: Phase = .loading
    public private(set) var tasks: [SystemTask] = []
    /// Ids of the ticked tasks. Nothing is ticked until the user ticks it.
    public private(set) var ticked: Set<String> = []
    public private(set) var notice: String?
    public var errorMessage: String?

    private let engine: (any Engine)?

    public init(engine: (any Engine)?) {
        self.engine = engine
        if engine == nil { phase = .ready }
    }

    public var tickedTasks: [SystemTask] { tasks.filter { ticked.contains($0.id) } }
    public var tickedBytes: Int64 { tickedTasks.filter(\.hasKnownSize).reduce(0) { $0 + $1.bytes } }

    public func isTicked(_ task: SystemTask) -> Bool { ticked.contains(task.id) }

    public func toggle(_ task: SystemTask) {
        if ticked.contains(task.id) { ticked.remove(task.id) } else { ticked.insert(task.id) }
    }

    public func load() async {
        guard let engine else { return }
        phase = .loading
        defer { phase = .ready }
        do {
            tasks = try await engine.systemTasks()
            ticked.formIntersection(tasks.map(\.id))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Runs the ticked tasks. macOS asks for the administrator password itself.
    public func cleanTicked() async {
        let chosen = tickedTasks
        guard let engine, phase == .ready, !chosen.isEmpty else { return }
        phase = .cleaning
        defer { phase = .ready }
        do {
            _ = try await engine.cleanSystem(taskIDs: chosen.map(\.id))
            notice = "\(chosen.count) system \(chosen.count == 1 ? "task" : "tasks") run"
            ticked = []
        } catch {
            errorMessage = error.localizedDescription
        }
        // Reload either way, so the list shows what is true now.
        if let fresh = try? await engine.systemTasks() { tasks = fresh }
    }

    public func dismissNotice() { notice = nil }
}
