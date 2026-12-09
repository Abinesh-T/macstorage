import MacStorageKit
import SwiftUI

struct DashboardView: View {
    @Bindable var model: DashboardModel
    @Environment(\.showLog) private var showLog
    @State private var confirmingClean = false

    var body: some View {
        VStack(spacing: 0) {
            content
            Divider()
            footer
        }
        .toolbar {
            ToolbarItem {
                Button { Task { await model.scan() } } label: {
                    Label("Rescan", systemImage: "arrow.clockwise")
                }
                .disabled(model.phase != .ready)
                .help("Scan again")
            }
        }
        .task { await model.scan() }
        .alert("Something went wrong", isPresented: errorIsPresented) {
            Button("OK") { model.errorMessage = nil }
            Button("Show Log") { model.errorMessage = nil; showLog() }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .confirmationDialog(
            "Delete \(model.selectedItems.count) items (\(ByteFormat.string(model.selectedBytes)))?",
            isPresented: $confirmingClean
        ) {
            Button("Delete", role: .destructive) { Task { await model.cleanSelected() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("These are caches and leftovers from the macstorage manifest. Quit the apps you are cleaning first — an open app rewrites its cache.")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }

    @ViewBuilder private var content: some View {
        if model.report == nil {
            if model.phase == .scanning {
                ProgressView("Scanning…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("No scan yet", systemImage: "internaldrive",
                                       description: Text("Press Rescan to try again."))
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let freed = model.lastFreed { freedNotice(freed) }
                    SummaryView(model: model)
                    levelPicker
                    if model.groups.isEmpty {
                        ContentUnavailableView("Nothing to reclaim", systemImage: "sparkles",
                                               description: Text("Everything in the manifest is already gone."))
                    } else {
                        CategoryListView(model: model)
                    }
                }
                .padding(20)
            }
        }
    }

    private func freedNotice(_ freed: Int64) -> some View {
        HStack {
            Label("Freed \(ByteFormat.string(freed))", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Spacer()
            Button("Dismiss") { model.dismissFreedNotice() }.buttonStyle(.link)
        }
        .padding(12)
        .background(.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    private var levelPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("Select", selection: levelBinding) {
                    ForEach(CleanupLevel.presets) { level in
                        Text(level.name).tag(Optional(level))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Button("Select none") { model.clearSelection() }
                    .disabled(model.selection.isEmpty)
            }
            Text(model.matchingLevel?.summary ?? "Custom selection. Tick exactly what you want to delete.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var levelBinding: Binding<CleanupLevel?> {
        Binding(get: { model.matchingLevel }, set: { if let level = $0 { model.select(level: level) } })
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if model.phase != .ready {
                ProgressView().controlSize(.small)
                Text(model.phase == .cleaning ? "Deleting…" : "Scanning…").foregroundStyle(.secondary)
            } else {
                Text("Selected \(ByteFormat.string(model.selectedBytes)) in \(model.selectedItems.count) items")
                    .monospacedDigit()
            }
            Spacer()
            Button("Clean…") { confirmingClean = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(model.selection.isEmpty || model.phase != .ready)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}
