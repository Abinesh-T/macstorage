import MacStorageKit
import SwiftUI

/// Root-owned system files. Each row shows the exact command that would run;
/// nothing is ticked by default, and macOS asks for the password itself.
struct SystemView: View {
    @Bindable var model: SystemModel
    @Environment(\.showLog) private var showLog
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            if let text = model.notice { notice(text) }
            content
            Divider()
            footer
        }
        .task { if model.tasks.isEmpty { await model.load() } }
        .confirmationDialog(
            "Run \(model.tickedTasks.count) system tasks as an administrator?",
            isPresented: $confirming
        ) {
            Button("Continue", role: .destructive) { Task { await model.cleanTicked() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("macOS will ask for an administrator password. These files are deleted, not moved to the Trash.")
        }
        .alert("Something went wrong", isPresented: errorIsPresented) {
            Button("OK") { model.errorMessage = nil }
            Button("Show Log") { model.errorMessage = nil; showLog() }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }

    @ViewBuilder private var content: some View {
        if model.phase == .loading && model.tasks.isEmpty {
            ProgressView("Measuring system files…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.tasks.isEmpty {
            ContentUnavailableView("Nothing to clean", systemImage: "checkmark.seal",
                                   description: Text("No system logs, crash reports or update leftovers worth removing were found."))
        } else {
            List(model.tasks) { task in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Button { model.toggle(task) } label: {
                        Image(systemName: model.isTicked(task) ? "checkmark.square.fill" : "square")
                            .font(.system(size: 15))
                            .foregroundStyle(model.isTicked(task) ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(task.label)
                    .accessibilityValue(model.isTicked(task) ? "ticked" : "not ticked")
                    .accessibilityAddTraits(.isToggle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.label)
                        Text(task.command)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(task.command)
                    }
                    Spacer(minLength: 12)
                    Text(task.hasKnownSize ? ByteFormat.string(task.bytes) : "no size")
                        .help(task.hasKnownSize ? "" : "macOS reports no size for this; removing it may still free space")
                        .monospacedDigit()
                        .foregroundStyle(task.hasKnownSize ? .primary : .secondary)
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .onTapGesture { model.toggle(task) }
            }
            .listStyle(.inset)
        }
    }

    private var footer: some View {
        HStack {
            Text("These files belong to macOS. Removing them needs an administrator password and cannot be undone.")
                .font(.callout).foregroundStyle(.secondary)
            Spacer()
            if model.phase == .cleaning { ProgressView().controlSize(.small) }
            Button("Clean \(ByteFormat.string(model.tickedBytes))…") { confirming = true }
                .disabled(model.phase != .ready || model.tickedTasks.isEmpty)
        }
        .padding(12)
    }

    private func notice(_ text: String) -> some View {
        HStack {
            Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            Spacer()
            Button("Dismiss") { model.dismissNotice() }.buttonStyle(.link)
        }
        .padding(12)
        .background(.green.opacity(0.12))
    }
}
