import Foundation

/// One group of root-owned system files, as listed by `macstorage --system --json`.
public struct SystemTask: Decodable, Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    /// Measured without privileges. Time Machine snapshots report no size and come as 1.
    public let bytes: Int64
    /// The exact command the engine runs as an administrator, shown before anything happens.
    public let command: String

    public var hasKnownSize: Bool { bytes > 1 }
}

struct SystemTaskList: Decodable {
    let tasks: [SystemTask]
}
