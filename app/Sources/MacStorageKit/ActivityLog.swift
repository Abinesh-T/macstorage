import Foundation

/// What macstorage changed, as read by `macstorage --log --json`. Scans and
/// dry runs are never in it; every delete, move, rebuild and uninstall is,
/// whether it came from this app or the terminal.
public struct ActivityLog: Decodable, Sendable, Equatable {
    /// The log file on disk, for Reveal in Finder and Console.
    public let path: String
    /// Newest first.
    public let entries: [LogEntry]

    public static let empty = ActivityLog(path: "", entries: [])

    public init(path: String, entries: [LogEntry]) {
        self.path = path
        self.entries = entries
    }

    enum CodingKeys: String, CodingKey { case path, entries }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        path = try container.decode(String.self, forKey: .path)
        let raw = try container.decode([LogEntry.Raw].self, forKey: .entries)
        // Numbered from the oldest, so an entry keeps its id when newer ones
        // arrive on a reload and the selection stays put.
        entries = raw.enumerated().map { index, entry in LogEntry(id: raw.count - index, raw: entry) }
    }
}

/// One run that changed something.
public struct LogEntry: Sendable, Equatable, Identifiable {
    public let id: Int
    /// Local time the run ended, as `2026-12-09 12:30:01`.
    public let time: String
    /// `app` or `terminal`.
    public let caller: String
    public let exitStatus: Int
    public let seconds: Int
    /// The command line, e.g. `macstorage --link /Volumes/SSD --only ~/.gradle --apply`.
    public let command: String
    public let output: String

    public var succeeded: Bool { exitStatus == 0 }
    public var byApp: Bool { caller == "app" }

    public init(id: Int, time: String, caller: String, exitStatus: Int, seconds: Int, command: String, output: String) {
        self.id = id
        self.time = time
        self.caller = caller
        self.exitStatus = exitStatus
        self.seconds = seconds
        self.command = command
        self.output = output
    }

    init(id: Int, raw: Raw) {
        self.init(id: id, time: raw.time, caller: raw.by, exitStatus: raw.exit, seconds: raw.secs,
                  command: raw.command, output: raw.output)
    }

    struct Raw: Decodable {
        let time: String
        let by: String
        let exit: Int
        let secs: Int
        let command: String
        let output: String
    }

    /// What the run did, in words, from its flags. The first match wins, so
    /// the more specific flags come first (`--uninstall … --only` before `--uninstall`).
    public var title: String {
        let words = Self.words(command)
        let has: (String) -> Bool = { words.contains($0) }
        for (flags, label) in Self.titles where flags.allSatisfy(has) { return label }
        return "Clean up"
    }

    /// The folder, app or task it acted on: the last `--only`, else the app.
    public var subject: String? {
        let words = Self.words(command)
        for flag in ["--only", "--uninstall"] {
            if let at = words.lastIndex(of: flag), at + 1 < words.count { return words[at + 1] }
        }
        return nil
    }

    private static let titles: [([String], String)] = [
        (["--venvs", "--rebuild"], "Rebuild environment"),
        (["--venvs", "--remove"], "Remove environment"),
        (["--uninstall", "--only"], "Remove app files"),
        (["--uninstall"], "Uninstall app"),
        (["--unlink"], "Move back to this Mac"),
        (["--doctor"], "Relink"),
        (["--link"], "Move to drive"),
        (["--system"], "Clean system files"),
        (["--pick"], "Delete picked items"),
        (["--install"], "Add the macstorage command"),
        // Last: every row above may carry --only too.
        (["--only"], "Delete selected items"),
    ]

    /// The command split into words, undoing the shell quoting the engine
    /// writes (`printf %q`): a backslash keeps the next character.
    static func words(_ command: String) -> [String] {
        var words: [String] = []
        var current = ""
        var escaped = false
        for character in command {
            if escaped {
                current.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == " " {
                if !current.isEmpty { words.append(current) }
                current = ""
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { words.append(current) }
        return words
    }
}
