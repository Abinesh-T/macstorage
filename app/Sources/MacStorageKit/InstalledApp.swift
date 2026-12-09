import Foundation

/// An app that can be uninstalled, as listed by `macstorage --apps --json`.
public struct InstalledApp: Decodable, Sendable, Equatable, Identifiable {
    public let name: String
    public let path: String
    public let bundleID: String
    /// Size of the app bundle alone; its left-behind files are in the plan.
    public let bytes: Int64
    public let running: Bool

    public var id: String { path }

    enum CodingKeys: String, CodingKey {
        case name, path, bundleID = "id", bytes, running
    }
}

struct InstalledAppList: Decodable {
    let apps: [InstalledApp]
}

/// What uninstalling one app would move to the Trash, from
/// `macstorage --uninstall <app> --json`. Computed by the engine, never here.
public struct UninstallPlan: Decodable, Sendable, Equatable {
    public struct Item: Decodable, Sendable, Equatable, Identifiable {
        public enum Kind: String, Decodable, Sendable {
            /// The bundle, a file or folder it left behind, or a command that links into it.
            case app, data, link
        }

        public let path: String
        public let displayPath: String
        public let bytes: Int64
        public let kind: Kind
        /// `safe` regenerates on next launch; `deep` is settings, logins and
        /// saved data. Nil for the app bundle, which has no tier.
        public let level: CleanupLevel?

        public var id: String { path }

        enum CodingKeys: String, CodingKey {
            case path = "a", displayPath = "p", bytes = "s", kind, level = "l"
        }

        public init(from decoder: any Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            path = try box.decode(String.self, forKey: .path)
            displayPath = try box.decode(String.self, forKey: .displayPath)
            bytes = try box.decode(Int64.self, forKey: .bytes)
            kind = try box.decode(Kind.self, forKey: .kind)
            // The engine sends 0 for the bundle, which is not a tier.
            level = CleanupLevel(rawValue: try box.decodeIfPresent(Int.self, forKey: .level) ?? 0)
        }
    }

    public let name: String
    public let path: String
    public let running: Bool
    public let items: [Item]
    public let total: Int64
    /// Another installed copy of the same app. When set, the engine keeps the
    /// files in ~/Library, because that copy still uses them.
    public let twin: String?

    public var otherCopy: String? { twin.flatMap { $0.isEmpty ? nil : $0 } }

    /// Everything linked to the app, without the bundle itself. These can be
    /// removed one by one while the app stays installed.
    public var leftovers: [Item] { items.filter { $0.kind != .app } }

    /// What a full uninstall moves: the bundle, plus the linked files unless
    /// another installed copy still uses them.
    public var uninstallItems: [Item] { otherCopy == nil ? items : items.filter { $0.kind == .app } }
}
