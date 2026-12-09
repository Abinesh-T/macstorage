import AppKit
import MacStorageKit
import SwiftUI

/// Pick an app; review what would go to the Trash; confirm.
struct UninstallView: View {
    @Bindable var model: UninstallModel
    @Environment(\.showLog) private var showLog

    var body: some View {
        VStack(spacing: 0) {
            if let text = model.notice { notice(text) }
            list
        }
        .searchable(text: $model.searchText, prompt: "Search apps")
        .task { if model.apps.isEmpty { await model.load() } }
        .sheet(item: planBinding) { plan in
            UninstallPlanSheet(plan: plan, cancel: model.cancelPlan) {
                Task { await model.confirmUninstall() }
            }
        }
        .alert("Something went wrong", isPresented: errorIsPresented) {
            Button("OK") { model.errorMessage = nil }
            Button("Show Log") { model.errorMessage = nil; showLog() }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var planBinding: Binding<UninstallPlan?> {
        Binding(get: { model.plan }, set: { if $0 == nil { model.cancelPlan() } })
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }

    @ViewBuilder private var list: some View {
        if model.phase == .loading && model.apps.isEmpty {
            ProgressView("Finding apps…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.visibleApps.isEmpty {
            ContentUnavailableView("No apps found", systemImage: "app.dashed",
                                   description: Text("Apple's own apps are managed by macOS and are not listed."))
        } else {
            List(model.visibleApps) { app in
                AppRow(app: app, model: model)
            }
            .listStyle(.inset)
            .overlay(alignment: .bottom) {
                if model.phase == .planning || model.phase == .uninstalling || model.phase == .cleaning {
                    Label(model.phase == .planning ? "Looking for linked files…" : "Moving to the Trash…",
                          systemImage: "hourglass")
                        .padding(10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 12)
                }
            }
        }
    }

    private func notice(_ text: String) -> some View {
        HStack {
            Label(text, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text("Drag back out of the Trash to undo.").foregroundStyle(.secondary)
            Spacer()
            Button("Dismiss") { model.dismissNotice() }.buttonStyle(.link)
        }
        .padding(12)
        .background(.green.opacity(0.12))
    }
}

/// One app: its headline row, and when opened, the files linked to it. Linked
/// files can be ticked and removed on their own; the app has no tick box and
/// only goes through "Uninstall…", which takes everything with it.
private struct AppRow: View {
    let app: InstalledApp
    let model: UninstallModel
    @State private var confirmingClean = false

    private var busy: Bool { model.phase != .ready }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button { Task { await model.toggleExpanded(app) } } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(model.isExpanded(app) ? 90 : 0))
                        .frame(width: 16, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.isExpanded(app) ? "Hide linked files of \(app.name)" : "Show linked files of \(app.name)")
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                    .resizable()
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name)
                    Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if app.running {
                    Text("Running").font(.caption).foregroundStyle(.secondary)
                }
                Text(ByteFormat.string(app.bytes)).monospacedDigit().frame(width: 84, alignment: .trailing)
                Button("Uninstall…") { Task { await model.prepare(app) } }
                    .disabled(busy || app.running)
                    .help(app.running ? "Quit \(app.name) first" : "Remove the app and everything linked to it")
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .onTapGesture { Task { await model.toggleExpanded(app) } }

            if model.isExpanded(app) { linked }
        }
        .confirmationDialog(
            "Move \(model.tickedItems(of: app).count) linked items (\(ByteFormat.string(model.tickedBytes(of: app)))) to the Trash?",
            isPresented: $confirmingClean
        ) {
            Button("Move to Trash", role: .destructive) { Task { await model.removeTicked(of: app) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(app.name) stays installed. Items marked Deep hold its settings, logins or saved data.")
        }
    }

    @ViewBuilder private var linked: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let items = model.linkedItems(of: app) {
                if items.isEmpty {
                    Text("No linked files were found for this app.")
                        .font(.callout).foregroundStyle(.secondary).padding(.vertical, 6)
                } else {
                    ForEach(items) { item in
                        LinkedRow(item: item, isTicked: model.isTicked(item, of: app), locked: app.running) {
                            model.toggle(item, of: app)
                        }
                    }
                    footer(items)
                }
            } else {
                ProgressView().controlSize(.small).padding(.vertical, 8)
            }
        }
        .padding(.leading, 60)
        .padding(.bottom, 6)
    }

    private func footer(_ items: [UninstallPlan.Item]) -> some View {
        HStack(spacing: 12) {
            if app.running {
                Label("Quit \(app.name) to remove its files.", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
            } else {
                if items.contains(where: { $0.level == .safe }) {
                    Button("Tick caches") { model.tick(level: .safe, of: app) }
                        .buttonStyle(.link)
                        .help("Tick everything marked Safe: it rebuilds on next launch")
                }
                Text("Safe rebuilds itself. Deep is settings, logins and saved data.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Move \(ByteFormat.string(model.tickedBytes(of: app))) to Trash") { confirmingClean = true }
                .disabled(busy || app.running || model.tickedItems(of: app).isEmpty)
                .help("Remove only the ticked files. \(app.name) stays installed.")
        }
        .padding(.top, 8)
    }
}

/// A file linked to an app, with a tick box and its tier.
private struct LinkedRow: View {
    let item: UninstallPlan.Item
    let isTicked: Bool
    let locked: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: toggle) {
                Image(systemName: isTicked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 15))
                    .foregroundStyle(isTicked ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .disabled(locked)
            .accessibilityLabel(item.displayPath)
            .accessibilityValue(isTicked ? "ticked" : "not ticked")
            .accessibilityAddTraits(.isToggle)
            Image(systemName: item.kind == .link ? "terminal" : "folder.fill")
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Text(item.displayPath)
                .font(.system(.callout, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .help(item.kind == .link ? "\(item.displayPath) — a command that points into the app" : item.displayPath)
            Spacer(minLength: 12)
            if let level = item.level {
                Text(level.name).font(.caption).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
            }
            Text(ByteFormat.string(item.bytes)).monospacedDigit().frame(width: 84, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { if !locked { toggle() } }
    }
}

extension UninstallPlan: Identifiable {
    public var id: String { path }
}

/// The confirmation: every path that would move, with sizes, before anything does.
private struct UninstallPlanSheet: View {
    let plan: UninstallPlan
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: plan.path))
                    .resizable()
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading) {
                    Text("Uninstall \(plan.name)?").font(.title2.weight(.semibold))
                    Text("\(ByteFormat.string(plan.total)) will be moved to the Trash")
                        .foregroundStyle(.secondary)
                }
            }

            Text("Everything listed here will be moved. Nothing has been removed yet.")
                .font(.callout.weight(.medium))

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(plan.uninstallItems) { item in
                        HStack {
                            // The real icon: an outlined symbol here read as an empty tick box.
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                                .resizable()
                                .frame(width: 18, height: 18)
                            Text(item.displayPath)
                                .font(.system(.callout, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(item.displayPath)
                            Spacer()
                            Text(ByteFormat.string(item.bytes)).monospacedDigit()
                        }
                        .padding(.vertical, 5)
                        Divider()
                    }
                }
            }
            .frame(minHeight: 120, maxHeight: 260)

            Text(plan.otherCopy.map { "Another copy of this app is installed at \($0), so its settings and data in ~/Library are kept." }
                 ?? (plan.leftovers.isEmpty
                 ? "No linked files were found for this app."
                 : "The items above include this app's settings, logins and saved data. Nothing is deleted outright — it all goes to the Trash, so you can put it back until you empty it."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if plan.running {
                Label("\(plan.name) is running. Quit it first.", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel).keyboardShortcut(.cancelAction)
                Button("Move to Trash", role: .destructive, action: confirm)
                    .disabled(plan.running)
            }
        }
        .padding(20)
        .frame(width: 560)
    }
}
