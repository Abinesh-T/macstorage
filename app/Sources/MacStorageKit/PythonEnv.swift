import Foundation

/// A Python environment, as listed by `macstorage --venvs --json`.
public struct PythonEnv: Decodable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Decodable, Sendable {
        /// A project virtual environment (a folder with pyvenv.cfg).
        case venv
        case conda
    }

    public enum State: String, Decodable, Sendable {
        case ok
        /// The Python it was made with is gone, so it cannot run.
        case broken
    }

    public let path: String
    /// The project folder's name for a venv; the environment's name for conda.
    public let name: String
    public let kind: Kind
    /// Python version the venv was made with; empty for conda.
    public let version: String
    public let state: State
    public let bytes: Int64
    /// Days since its project last changed (for conda, since its last install).
    public let idleDays: Int
    /// A program is running from it, so it cannot be changed now.
    public let busy: Bool

    public var id: String { path }

    enum CodingKeys: String, CodingKey {
        case name, kind, state, busy
        case path = "p"
        case version = "py"
        case bytes = "s"
        case idleDays = "idle"
    }
}

struct PythonEnvList: Decodable {
    let items: [PythonEnv]
}
