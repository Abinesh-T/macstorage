import Foundation
import Observation

/// State for the Activity Log window: the entries, and which one is open.
@MainActor
@Observable
public final class LogModel {
    public private(set) var isLoading = false
    public private(set) var log: ActivityLog = .empty
    public var selectedID: LogEntry.ID?
    public var errorMessage: String?

    private let engine: (any Engine)?

    public init(engine: (any Engine)?) {
        self.engine = engine
    }

    public var selected: LogEntry? { log.entries.first { $0.id == selectedID } }
    public var logFile: URL? { log.path.isEmpty ? nil : URL(fileURLWithPath: log.path) }

    /// Reads the log again and opens the newest entry: after an error, that is
    /// the run that failed.
    public func load() async {
        guard let engine else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            log = try await engine.activityLog()
            selectedID = log.entries.first?.id
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
