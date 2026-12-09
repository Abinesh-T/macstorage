import Foundation
import Observation

/// State for the External Drive screen: which folders could move to the
/// drive, which already live there, and one move at a time.
@MainActor
@Observable
public final class LinkModel {
    public enum Phase: Equatable {
        case loading
        case ready
        /// Moving this folder; moves are one at a time, as each may copy gigabytes.
        case working(id: String)
    }

    /// What a folder's button does, or why it has none.
    public enum Action: Equatable {
        case move
        case moveBack
        case relink
        case unavailable(reason: String)
    }

    public private(set) var phase: Phase = .loading
    public private(set) var report: LinkReport = .empty
    /// The drive folders move to. Fixed to the remembered drive while anything
    /// lives on it, so no folder is left pointing at a drive no longer chosen.
    public var drive: String?
    public private(set) var notice: String?
    public var errorMessage: String?

    private let engine: (any Engine)?

    public init(engine: (any Engine)?) {
        self.engine = engine
        if engine == nil { phase = .ready }
    }

    public var folders: [LinkFolder] { report.items }

    /// An external drive is plugged in. Without one nothing on this screen can
    /// be done — moving, moving back and relinking all need the drive — so the
    /// app hides the screen.
    public var hasDrive: Bool { !plugged.isEmpty }

    /// Drives plugged in, from the quick `--drives` check or the last full load.
    public private(set) var plugged: [ScanReport.Volume] = []

    /// Looks for drives without sizing any folder, so the app can show or
    /// hide this screen at launch and on every mount or eject.
    public func refreshDrives() async {
        guard let engine else { return }
        do {
            plugged = try await engine.drives()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The drive can only be changed while nothing lives on the current one.
    public var canChooseDrive: Bool {
        !folders.contains { [.linked, .broken, .offline].contains($0.state) }
    }

    /// Free bytes on the drive folders would move to.
    public var driveFree: Int64? {
        guard let drive else { return nil }
        if drive == report.target, report.mounted { return report.free }
        return report.drives.first { $0.path == drive }?.free
    }

    public var bytesOnDrive: Int64 { folders.filter { $0.state == .linked }.reduce(0) { $0 + $1.bytes } }
    public var bytesMovable: Int64 { folders.filter { $0.state == .local }.reduce(0) { $0 + $1.bytes } }

    public func isWorking(on folder: LinkFolder) -> Bool { phase == .working(id: folder.id) }

    public func action(for folder: LinkFolder) -> Action {
        switch folder.state {
        case .local:
            if folder.busy { return .unavailable(reason: "In use — quit the program using it first") }
            guard let free = driveFree else { return .unavailable(reason: "Plug in an external drive") }
            if folder.bytes >= free { return .unavailable(reason: "Not enough free space on the drive") }
            return .move
        case .linked:
            return folder.busy ? .unavailable(reason: "In use — quit the program using it first") : .moveBack
        case .broken:
            return .relink
        case .offline:
            return .unavailable(reason: "Plug in \(report.targetName) to use it")
        case .elsewhere:
            return .unavailable(reason: "Linked by hand to \(folder.destination) — left alone")
        }
    }

    public func load() async {
        guard let engine else { return }
        phase = .loading
        defer { phase = .ready }
        do {
            report = try await engine.links()
            plugged = report.drives
            chooseDefaultDrive()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func perform(_ action: Action, on folder: LinkFolder) async {
        guard let engine, phase == .ready else { return }
        phase = .working(id: folder.id)
        defer { phase = .ready }
        do {
            switch action {
            case .move:
                guard let drive else { return }
                _ = try await engine.moveToDrive(path: folder.path, drive: drive)
                notice = "\(folder.label) moved to \((drive as NSString).lastPathComponent)"
            case .moveBack:
                _ = try await engine.moveBack(path: folder.path)
                notice = "\(folder.label) is back on this Mac"
            case .relink:
                _ = try await engine.relink(path: folder.path)
                notice = "\(folder.label) relinked"
            case .unavailable:
                return
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        // Reload either way, so the list shows what is true now.
        if let fresh = try? await engine.links() {
            report = fresh
            chooseDefaultDrive()
        }
    }

    public func dismissNotice() { notice = nil }

    /// The remembered drive while folders live on it; otherwise keep the
    /// user's choice if still plugged in, else the remembered or first drive.
    private func chooseDefaultDrive() {
        if !canChooseDrive, report.hasTarget { drive = report.target; return }
        let plugged = report.drives.map(\.path)
        if let drive, plugged.contains(drive) { return }
        drive = plugged.contains(report.target) ? report.target : plugged.first
    }
}
