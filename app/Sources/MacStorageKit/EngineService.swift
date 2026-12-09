import Foundation

/// What the dashboard needs from the cleanup engine. Views and the dashboard
/// model depend on this, never on `Process` directly.
public protocol Engine: Sendable {
    func scan() async throws -> ScanReport
    /// Deletes exactly these manifest paths and returns the engine's output.
    func delete(paths: [String]) async throws -> String
    func installedApps() async throws -> [InstalledApp]
    /// What uninstalling the app would remove. Changes nothing.
    func uninstallPlan(appPath: String) async throws -> UninstallPlan
    /// Moves the app and its left-behind files to the Trash.
    func uninstall(appPath: String) async throws -> String
    /// Moves only these linked files of the app to the Trash; the app stays.
    func removeLinked(appPath: String, paths: [String]) async throws -> String
    /// Root-owned system files that could be removed. Changes nothing.
    func systemTasks() async throws -> [SystemTask]
    /// Runs these system tasks as an administrator; macOS asks for the password.
    func cleanSystem(taskIDs: [String]) async throws -> String
    /// Folders that can live on an external drive and where each is now. Changes nothing.
    func links() async throws -> LinkReport
    /// External drives plugged in now. Quick: sizes no folders. Changes nothing.
    func drives() async throws -> [ScanReport.Volume]
    /// Moves the folder to the drive and links it back; the drive is remembered.
    func moveToDrive(path: String, drive: String) async throws -> String
    /// Copies the folder back to this Mac and removes the drive's copy.
    func moveBack(path: String) async throws -> String
    /// Recreates the drive folder a link points to.
    func relink(path: String) async throws -> String
    /// Virtual and conda environments. Changes nothing.
    func pythonEnvs() async throws -> [PythonEnv]
    /// Recreates a venv with the same Python version and packages (downloads them).
    func rebuildEnv(path: String) async throws -> String
    /// Moves an environment to the Trash.
    func removeEnv(path: String) async throws -> String
    /// Programming tools by language: runtimes, SDKs, emulators, caches. Changes nothing.
    func devTools() async throws -> DevReport
    /// What macstorage changed, newest first. Scans are not in it. Changes nothing.
    func activityLog() async throws -> ActivityLog
}

public enum EngineError: LocalizedError, Equatable {
    case engineNotFound
    case failed(status: Int32, output: String)
    case unreadableScan(String)

    public var errorDescription: String? {
        switch self {
        case .engineNotFound:
            "The macstorage engine is missing from the app. Rebuild it with: make app"
        case let .failed(status, output):
            "macstorage stopped with an error (exit \(status)).\n\n\(output)"
        case let .unreadableScan(reason):
            "The result from macstorage could not be read: \(reason)"
        }
    }
}

/// Runs the bash engine. It is the only code in the app that deletes anything,
/// and it does so through the engine's manifest check (`--only`).
public struct EngineService: Engine {
    private let script: URL

    public init(script: URL) {
        self.script = script
    }

    /// The engine bundled inside the app, or `MACSTORAGE_BIN` when developing.
    public static func bundled(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> EngineService {
        if let override = environment["MACSTORAGE_BIN"], FileManager.default.isReadableFile(atPath: override) {
            return EngineService(script: URL(fileURLWithPath: override))
        }
        guard let url = bundle.url(forResource: "macstorage", withExtension: nil) else {
            throw EngineError.engineNotFound
        }
        return EngineService(script: url)
    }

    public func scan() async throws -> ScanReport {
        try decode(ScanReport.self, from: try await run(["--json"]))
    }

    public func installedApps() async throws -> [InstalledApp] {
        try decode(InstalledAppList.self, from: try await run(["--apps", "--json"])).apps
    }

    public func uninstallPlan(appPath: String) async throws -> UninstallPlan {
        try decode(UninstallPlan.self, from: try await run(["--uninstall", appPath, "--json"]))
    }

    public func uninstall(appPath: String) async throws -> String {
        try await run(["--uninstall", appPath, "--apply"])
    }

    public func removeLinked(appPath: String, paths: [String]) async throws -> String {
        // Guard: with no --only the engine would uninstall the whole app.
        guard !paths.isEmpty else { return "" }
        return try await run(["--uninstall", appPath, "--apply"] + paths.flatMap { ["--only", $0] })
    }

    public func systemTasks() async throws -> [SystemTask] {
        try decode(SystemTaskList.self, from: try await run(["--system", "--json"])).tasks
    }

    public func cleanSystem(taskIDs: [String]) async throws -> String {
        // Guard: with no --only the engine would run every system task.
        guard !taskIDs.isEmpty else { return "" }
        return try await run(["--system", "--apply"] + taskIDs.flatMap { ["--only", $0] })
    }

    public func links() async throws -> LinkReport {
        try decode(LinkReport.self, from: try await run(["--links", "--json"]))
    }

    public func drives() async throws -> [ScanReport.Volume] {
        try decode(DriveList.self, from: try await run(["--drives", "--json"])).drives
    }

    // Each passes --only: without it the engine would act on every folder,
    // and --link would run a full cleanup first.
    public func moveToDrive(path: String, drive: String) async throws -> String {
        try await run(["--link", drive, "--only", path, "--apply"])
    }

    public func moveBack(path: String) async throws -> String {
        try await run(["--unlink", "--only", path, "--apply"])
    }

    public func relink(path: String) async throws -> String {
        try await run(["--doctor", "--only", path, "--apply"])
    }

    public func pythonEnvs() async throws -> [PythonEnv] {
        try decode(PythonEnvList.self, from: try await run(["--venvs", "--json"])).items
    }

    public func rebuildEnv(path: String) async throws -> String {
        try await run(["--venvs", "--rebuild", "--only", path, "--apply"])
    }

    public func removeEnv(path: String) async throws -> String {
        try await run(["--venvs", "--remove", "--only", path, "--apply"])
    }

    public func devTools() async throws -> DevReport {
        try decode(DevReport.self, from: try await run(["--dev", "--json"]))
    }

    public func activityLog() async throws -> ActivityLog {
        try decode(ActivityLog.self, from: try await run(["--log", "--json"]))
    }

    private func decode<T: Decodable>(_ type: T.Type, from output: String) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: Data(output.utf8))
        } catch {
            throw EngineError.unreadableScan(error.localizedDescription)
        }
    }

    public func delete(paths: [String]) async throws -> String {
        // Guard: with no --only the engine would run a full tiered cleanup.
        guard !paths.isEmpty else { return "" }
        return try await run(["--apply"] + paths.flatMap { ["--only", $0] })
    }

    private func run(_ arguments: [String]) async throws -> String {
        let script = script
        return try await Task.detached(priority: .userInitiated) {
            let process = Process()
            // The stock bash, as the engine is written for it.
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [script.path] + arguments
            // Marks the engine's log entries as coming from the app, not the terminal.
            var environment = ProcessInfo.processInfo.environment
            environment["MACSTORAGE_CALLER"] = "app"
            process.environment = environment
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = FileHandle.nullDevice
            try process.run()
            // Read to the end before waiting, or a full pipe would stall the engine.
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let output = String(decoding: data, as: UTF8.self)
            guard process.terminationStatus == 0 else {
                throw EngineError.failed(status: process.terminationStatus, output: output)
            }
            return output
        }.value
    }
}
