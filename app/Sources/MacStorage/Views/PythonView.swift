import MacStorageKit
import SwiftUI

/// Virtual and conda environments: how big, how long idle, and whether each
/// still runs. A broken venv can be rebuilt with the packages it had.
struct PythonView: View {
    @Bindable var model: PythonModel
    @Environment(\.showLog) private var showLog
    @State private var trashing: PythonEnv?

    var body: some View {
        VStack(spacing: 0) {
            if let text = model.notice { notice(text) }
            header
            Divider()
            content
            Divider()
            footer
        }
        .task { if model.envs.isEmpty { await model.load() } }
        .confirmationDialog(
            "Move \(trashing?.name ?? "") to the Trash?",
            isPresented: trashingIsPresented, presenting: trashing
        ) { env in
            Button("Move to Trash", role: .destructive) { Task { await model.perform(.moveToTrash, on: env) } }
            Button("Cancel", role: .cancel) {}
        } message: { env in
            Text("\(env.path)\n\nThe project's own files stay. You can recreate the environment from its requirements.")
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

    private var trashingIsPresented: Binding<Bool> {
        Binding(get: { trashing != nil }, set: { if !$0 { trashing = nil } })
    }

    private var header: some View {
        HStack(spacing: 16) {
            if model.brokenCount > 0 {
                Label("\(model.brokenCount) cannot run — their Python is gone", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            } else if !model.envs.isEmpty {
                Label("Every environment can run", systemImage: "checkmark.circle").foregroundStyle(.secondary)
            }
            Spacer()
            if !model.envs.isEmpty {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(ByteFormat.string(model.totalBytes)).font(.title3.weight(.semibold)).monospacedDigit()
                    Text("\(model.envs.count) environments").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(minHeight: 40)
        .padding(12)
    }

    @ViewBuilder private var content: some View {
        if model.phase == .loading && model.envs.isEmpty {
            ProgressView("Looking for environments…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.envs.isEmpty {
            ContentUnavailableView("No Python environments", systemImage: "shippingbox",
                                   description: Text("No virtual or conda environments were found in your home folder or on external disks."))
        } else {
            List(model.envs) { env in
                EnvRow(env: env, actions: model.actions(for: env), working: model.isWorking(on: env),
                       enabled: model.phase == .ready) { action in
                    switch action {
                    case .rebuild: Task { await model.perform(.rebuild, on: env) }
                    case .moveToTrash: trashing = env
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    private var footer: some View {
        Text("Rebuild makes a new environment with the same Python version and installs the packages the old one had, downloading them. If it fails, the old one is put back.")
            .font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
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

private struct EnvRow: View {
    let env: PythonEnv
    let actions: [PythonModel.Action]
    let working: Bool
    let enabled: Bool
    let perform: (PythonModel.Action) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: env.kind == .conda ? "shippingbox" : "folder")
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(env.name)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                    if env.state == .broken {
                        Text("Python missing").font(.caption).foregroundStyle(.orange)
                    }
                    if env.busy { Text("in use").font(.caption).foregroundStyle(.secondary) }
                }
                Text(displayPath)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(env.path)
            }
            Spacer(minLength: 12)
            Text(ByteFormat.string(env.bytes)).monospacedDigit()
            buttons.frame(minWidth: 170, alignment: .trailing)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var buttons: some View {
        if working {
            ProgressView().controlSize(.small)
        } else {
            HStack(spacing: 6) {
                ForEach(actions, id: \.self) { action in
                    switch action {
                    case .rebuild: Button("Rebuild") { perform(action) }.disabled(!enabled)
                    case .moveToTrash:
                        Button { perform(action) } label: { Image(systemName: "trash") }
                            .help("Move to Trash")
                            .accessibilityLabel("Move \(env.name) to Trash")
                            .disabled(!enabled)
                    }
                }
            }
        }
    }

    private var detail: String {
        let kind = env.kind == .conda ? "conda" : "Python \(env.version)"
        return env.idleDays > 30 ? "\(kind) · idle \(env.idleDays) days" : kind
    }

    private var displayPath: String {
        let home = NSHomeDirectory()
        return env.path.hasPrefix(home) ? "~" + env.path.dropFirst(home.count) : env.path
    }
}
