import Foundation
import Observation

/// A category with the items found in it, largest first.
public struct CategoryGroup: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let items: [ScanReport.Item]

    public var bytes: Int64 { items.reduce(0) { $0 + $1.bytes } }

    public func bytes(at level: CleanupLevel) -> Int64 {
        items.filter { $0.level == level }.reduce(0) { $0 + $1.bytes }
    }
}

/// One disk as the summary draws it: what stays, what is ticked, what is free.
public struct DiskUsage: Identifiable, Sendable, Equatable {
    /// Mount point; empty for the internal disk.
    public let id: String
    public let name: String
    public let total: Int64
    public let free: Int64
    /// Ticked bytes that live on this disk.
    public let selected: Int64

    /// Space in use that the current selection would not free.
    public var kept: Int64 { max(0, total - free - selected) }
    public var freeAfter: Int64 { free + selected }
}

public enum SelectionState: Sendable { case all, some, none }

/// Everything the dashboard shows and does. Views read this and call its
/// methods; they hold no logic of their own.
@MainActor
@Observable
public final class DashboardModel {
    public enum Phase: Equatable {
        case scanning
        case ready
        case cleaning
    }

    public private(set) var phase: Phase = .scanning
    public private(set) var report: ScanReport?
    public private(set) var groups: [CategoryGroup] = []
    /// Absolute paths ticked for deletion.
    public private(set) var selection: Set<String> = []
    /// Bytes freed by the last cleanup, for the confirmation banner.
    public private(set) var lastFreed: Int64?
    /// Set when something fails; the view shows it and clears it.
    public var errorMessage: String?

    private let engine: (any Engine)?

    /// `engine` is nil when the engine could not be located; `startupError` says why.
    public init(engine: (any Engine)?, startupError: String? = nil) {
        self.engine = engine
        self.errorMessage = startupError
        if engine == nil { phase = .ready }
    }

    // MARK: Derived values

    public var items: [ScanReport.Item] { report?.items ?? [] }
    public var selectedItems: [ScanReport.Item] { items.filter { selection.contains($0.path) } }
    public var selectedBytes: Int64 { selectedItems.reduce(0) { $0 + $1.bytes } }
    public var freeBytes: Int64 { report?.disk.free ?? 0 }
    public var totalBytes: Int64 { report?.disk.total ?? 0 }
    /// Free space on the internal disk after the cleanup. Ticked items that
    /// live on an external disk do not count: deleting them frees that disk.
    public var freeAfterBytes: Int64 { freeBytes + selectedBytes(onVolume: "") }
    /// Space in use on the internal disk that the current selection would not free.
    public var keptBytes: Int64 { max(0, totalBytes - freeBytes - selectedBytes(onVolume: "")) }

    /// The internal disk first, then every external disk that is plugged in.
    public var disks: [DiskUsage] {
        guard let report, report.disk.total > 0 else { return [] }
        let internalDisk = DiskUsage(
            id: "", name: "Internal disk", total: report.disk.total, free: report.disk.free,
            selected: selectedBytes(onVolume: "")
        )
        let external = (report.volumes ?? []).filter { $0.total > 0 }.map {
            DiskUsage(id: $0.path, name: $0.name, total: $0.total, free: $0.free, selected: selectedBytes(onVolume: $0.path))
        }
        return [internalDisk] + external
    }

    /// Ticked bytes on one disk; `""` is the internal disk.
    public func selectedBytes(onVolume volume: String) -> Int64 {
        selectedItems.filter { ($0.volume ?? "") == volume }.reduce(0) { $0 + $1.bytes }
    }

    /// Free space across every disk, so a cleanup of an external disk is measured too.
    private var freeOnAllDisks: Int64 { freeBytes + (report?.volumes ?? []).reduce(0) { $0 + $1.free } }
    public var largestGroupBytes: Int64 { groups.map(\.bytes).max() ?? 0 }

    /// The level whose preset matches the selection exactly, if any.
    public var matchingLevel: CleanupLevel? {
        CleanupLevel.presets.first { preset(for: $0) == selection }
    }

    public func state(of group: CategoryGroup) -> SelectionState {
        let chosen = group.items.filter { selection.contains($0.path) }.count
        if chosen == 0 { return .none }
        return chosen == group.items.count ? .all : .some
    }

    public func selectedBytes(in group: CategoryGroup) -> Int64 {
        group.items.filter { selection.contains($0.path) }.reduce(0) { $0 + $1.bytes }
    }

    // MARK: Selection

    public func isSelected(_ item: ScanReport.Item) -> Bool { selection.contains(item.path) }

    public func toggle(_ item: ScanReport.Item) {
        if selection.contains(item.path) { selection.remove(item.path) } else { selection.insert(item.path) }
    }

    /// Ticks the whole category, or clears it when it is already fully ticked.
    public func toggle(_ group: CategoryGroup) {
        let paths = group.items.map(\.path)
        if state(of: group) == .all { selection.subtract(paths) } else { selection.formUnion(paths) }
    }

    public func select(level: CleanupLevel) { selection = preset(for: level) }
    public func clearSelection() { selection = [] }

    private func preset(for level: CleanupLevel) -> Set<String> {
        Set(items.filter { $0.level <= level }.map(\.path))
    }

    // MARK: Actions

    public func scan() async {
        guard let engine else { return }
        phase = .scanning
        defer { phase = .ready }
        do {
            apply(try await engine.scan())
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Deletes the ticked items, then rescans so the screen shows what is true now.
    public func cleanSelected() async {
        guard let engine, !selection.isEmpty else { return }
        let paths = selectedItems.map(\.path)
        let freeBefore = freeOnAllDisks
        phase = .cleaning
        defer { phase = .ready }
        do {
            _ = try await engine.delete(paths: paths)
            apply(try await engine.scan())
            // Measured from the disk, not summed from the request: an app that
            // was still open may have rewritten its cache while we deleted it.
            lastFreed = max(0, freeOnAllDisks - freeBefore)
        } catch {
            errorMessage = error.localizedDescription
            // Something may have been deleted before the failure: show the real state.
            if let fresh = try? await engine.scan() { apply(fresh) }
        }
    }

    public func dismissFreedNotice() { lastFreed = nil }

    private func apply(_ fresh: ScanReport) {
        let firstScan = report == nil
        report = fresh
        groups = fresh.categories.compactMap { category in
            let found = fresh.items.filter { $0.category == category.id }.sorted { $0.bytes > $1.bytes }
            return found.isEmpty ? nil : CategoryGroup(id: category.id, label: category.label, items: found)
        }.sorted { $0.bytes > $1.bytes }
        if firstScan {
            // Same starting point as --pick: the safe tiers ticked, bulky ones opt-in.
            selection = preset(for: .safe)
        } else {
            selection.formIntersection(fresh.items.map(\.path))
        }
    }
}
