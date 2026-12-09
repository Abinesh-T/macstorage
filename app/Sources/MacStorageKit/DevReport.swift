import Foundation

/// The programming tools on this Mac, by language, as `macstorage --dev --json`
/// reports them. A language with nothing installed is not in the list.
public struct DevReport: Decodable, Sendable, Equatable {
    public let tools: [DevTool]

    public static let empty = DevReport(tools: [])

    public init(tools: [DevTool]) {
        self.tools = tools
    }
}

public struct DevTool: Decodable, Sendable, Equatable, Identifiable {
    /// `python`, `node`, `java`, `android`, `flutter`, `xcode`, `ruby`, `go`, `rust`, `php`.
    public let id: String
    public let label: String
    public let items: [DevItem]

    public init(id: String, label: String, items: [DevItem]) {
        self.id = id
        self.label = label
        self.items = items
    }

    /// Each byte once: an item inside another listed one (npm's cache inside
    /// the npm folder) is already counted by it.
    public var totalBytes: Int64 {
        items.filter { item in !items.contains { $0.path != item.path && item.path.hasPrefix($0.path + "/") } }
            .reduce(0) { $0 + $1.bytes }
    }

    public func items(of kind: DevItem.Kind) -> [DevItem] { items.filter { $0.kind == kind } }
}

public struct DevItem: Decodable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Decodable, Sendable, CaseIterable {
        /// An installed version: nvm's v22, pyenv's 3.12, a JDK, Homebrew's python@3.13.
        case runtime
        /// Part of an SDK: Flutter, Android system images, the NDK.
        case sdk
        /// An emulator.
        case device
        /// A cache or package store.
        case cache
    }

    public let kind: Kind
    public let name: String
    public let path: String
    public let bytes: Int64
    /// Who installed it and whether it is the default, e.g. `nvm · default`,
    /// and where a moved folder now lives.
    public let note: String
    /// What deleting it frees. Zero when it is not in the cleanup manifest,
    /// which means it cannot be deleted from here.
    public let freeable: Int64

    public var id: String { path }
    public var canDelete: Bool { freeable > 0 }

    public init(kind: Kind, name: String, path: String, bytes: Int64, note: String, freeable: Int64) {
        self.kind = kind
        self.name = name
        self.path = path
        self.bytes = bytes
        self.note = note
        self.freeable = freeable
    }

    enum CodingKeys: String, CodingKey {
        case note
        case kind = "k"
        case name = "n"
        case path = "p"
        case bytes = "s"
        case freeable = "free"
    }
}
