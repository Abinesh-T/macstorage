import Foundation

/// One scan of the manifest, as printed by `macstorage --json`.
public struct ScanReport: Decodable, Sendable, Equatable {
    public struct Disk: Decodable, Sendable, Equatable {
        public let total: Int64
        public let free: Int64
    }

    /// An external disk that is plugged in.
    public struct Volume: Decodable, Sendable, Equatable, Identifiable {
        public let name: String
        /// Mount point, e.g. `/Volumes/Work`.
        public let path: String
        public let total: Int64
        public let free: Int64

        public var id: String { path }
    }

    public struct Category: Decodable, Sendable, Equatable, Identifiable {
        public let id: String
        public let label: String
    }

    /// A manifest path that exists and has a size.
    public struct Item: Decodable, Sendable, Equatable, Identifiable {
        public let category: String
        /// Path as shown to the user, with the home directory as `~`.
        public let displayPath: String
        /// Absolute path: the item's identity, and what the engine is given to delete.
        public let path: String
        public let bytes: Int64
        public let level: CleanupLevel
        public let why: String
        /// Mount point of the external disk the bytes are on; nil or empty for
        /// the internal disk. A cache relocated with `--link` has a path under
        /// the home folder but lives, and frees space, on the external disk.
        public let volume: String?

        public var id: String { path }
        public var isOnInternalDisk: Bool { (volume ?? "").isEmpty }

        enum CodingKeys: String, CodingKey {
            case category = "c", displayPath = "p", path = "a", bytes = "s", level = "l", why = "w", volume = "v"
        }
    }

    public let version: String
    public let generated: String
    public let disk: Disk
    public let volumes: [Volume]?
    public let categories: [Category]
    public let items: [Item]
}

/// The engine's risk tiers. `review` items are never part of a preset: they
/// may be a person's own files, so each one has to be ticked by hand.
public enum CleanupLevel: Int, Decodable, Sendable, CaseIterable, Comparable, Identifiable {
    case junk = 1, safe = 2, deep = 3, review = 4

    /// The tiers offered as one-click presets.
    public static let presets: [CleanupLevel] = [.junk, .safe, .deep]

    public var id: Int { rawValue }

    public var name: String {
        switch self {
        case .junk: "Junk"
        case .safe: "Safe"
        case .deep: "Deep"
        case .review: "Review"
        }
    }

    public var summary: String {
        switch self {
        case .junk: "Pure garbage. Nothing notices it is gone."
        case .safe: "Junk plus rebuildable caches. They re-download or rebuild on next use."
        case .deep: "Safe plus bulky re-downloadables. Restoring is automatic but slow."
        case .review: "May be your own files. Never ticked for you; tick each one yourself."
        }
    }

    public static func < (lhs: CleanupLevel, rhs: CleanupLevel) -> Bool { lhs.rawValue < rhs.rawValue }
}
