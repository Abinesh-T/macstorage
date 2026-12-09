import Foundation

/// Folders that can live on an external drive, as printed by `macstorage --links --json`.
/// What `macstorage --drives --json` prints.
struct DriveList: Decodable {
    let drives: [ScanReport.Volume]
}

public struct LinkReport: Decodable, Sendable, Equatable {
    /// Mount point of the chosen drive; empty when none has been chosen yet.
    public let target: String
    /// Whether the chosen drive is plugged in.
    public let mounted: Bool
    /// Free bytes on the chosen drive; 0 when it is not plugged in.
    public let free: Int64
    /// External drives plugged in now, any of which could be chosen.
    public let drives: [ScanReport.Volume]
    public let items: [LinkFolder]

    public var hasTarget: Bool { !target.isEmpty }
    public var targetName: String { (target as NSString).lastPathComponent }

    public static let empty = LinkReport(target: "", mounted: false, free: 0, drives: [], items: [])
}

/// One folder a tool writes to, and where it is now.
public struct LinkFolder: Decodable, Sendable, Equatable, Identifiable {
    public enum State: String, Decodable, Sendable {
        /// A real folder on this Mac; it can be moved.
        case local
        /// On the drive, reached through a link.
        case linked
        /// A link to the drive whose folder is gone; relinking recreates it.
        case broken
        /// A link to the drive, which is not plugged in.
        case offline
        /// A link made by hand, or to another drive; left alone.
        case elsewhere
    }

    public let id: String
    public let label: String
    /// Path on this Mac, where the tool looks for it.
    public let path: String
    /// Where it lives, or would live, on the drive.
    public let destination: String
    public let state: State
    /// Bytes it holds wherever it is now.
    public let bytes: Int64
    /// The program that writes it is running, so it cannot be moved now.
    public let busy: Bool

    enum CodingKeys: String, CodingKey {
        case id, label, state, busy
        case path = "p"
        case destination = "dest"
        case bytes = "s"
    }
}
