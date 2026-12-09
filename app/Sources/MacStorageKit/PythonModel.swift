import Foundation
import Observation

/// State for the Python screen: every environment, which ones are broken,
/// and one rebuild or removal at a time.
@MainActor
@Observable
public final class PythonModel {
    public enum Phase: Equatable {
        case loading
        case ready
        case working(id: String)
    }

    public enum Action: Equatable {
        /// Recreate a broken venv with the same Python version and packages.
        case rebuild
        case moveToTrash
    }

    public private(set) var phase: Phase = .loading
    /// Broken ones first, as they need attention; then the largest.
    public private(set) var envs: [PythonEnv] = []
    public private(set) var notice: String?
    public var errorMessage: String?

    private let engine: (any Engine)?

    public init(engine: (any Engine)?) {
        self.engine = engine
        if engine == nil { phase = .ready }
    }

    public var brokenCount: Int { envs.filter { $0.state == .broken }.count }
    public var totalBytes: Int64 { envs.reduce(0) { $0 + $1.bytes } }

    public func isWorking(on env: PythonEnv) -> Bool { phase == .working(id: env.id) }

    /// What can be done with an environment now; nothing while it is in use.
    public func actions(for env: PythonEnv) -> [Action] {
        guard !env.busy else { return [] }
        return env.kind == .venv && env.state == .broken ? [.rebuild, .moveToTrash] : [.moveToTrash]
    }

    public func load() async {
        guard let engine else { return }
        phase = .loading
        defer { phase = .ready }
        do {
            envs = Self.ordered(try await engine.pythonEnvs())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func perform(_ action: Action, on env: PythonEnv) async {
        guard let engine, phase == .ready, actions(for: env).contains(action) else { return }
        phase = .working(id: env.id)
        defer { phase = .ready }
        do {
            switch action {
            case .rebuild:
                _ = try await engine.rebuildEnv(path: env.path)
                notice = "\(env.name) rebuilt"
            case .moveToTrash:
                _ = try await engine.removeEnv(path: env.path)
                notice = "\(env.name) moved to the Trash"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        // Reload either way, so the list shows what is true now.
        if let fresh = try? await engine.pythonEnvs() { envs = Self.ordered(fresh) }
    }

    public func dismissNotice() { notice = nil }

    private static func ordered(_ envs: [PythonEnv]) -> [PythonEnv] {
        envs.sorted { a, b in
            if (a.state == .broken) != (b.state == .broken) { return a.state == .broken }
            return a.bytes > b.bytes
        }
    }
}
