import AppKit
import MacStorageKit
import SwiftUI

/// Opens the Activity Log window with fresh entries. Any screen can call it
/// (`@Environment(\.showLog)`), e.g. from an error alert's "Show Log" button.
struct ShowLogAction: Sendable {
    let run: @MainActor @Sendable () -> Void
    @MainActor func callAsFunction() { run() }
}

private struct ShowLogKey: EnvironmentKey {
    static let defaultValue = ShowLogAction {}
}

extension EnvironmentValues {
    var showLog: ShowLogAction {
        get { self[ShowLogKey.self] }
        set { self[ShowLogKey.self] = newValue }
    }
}

/// Gives the views inside it a working `showLog`, which needs `openWindow`.
struct ProvidesShowLog: ViewModifier {
    let log: LogModel
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.environment(\.showLog, ShowLogAction { [openWindow, log] in
            openWindow(id: LogView.windowID)
            // Reload even when the window is already open: the run that just
            // failed is newer than what it shows.
            Task { await log.load() }
        })
    }
}

/// The menu item and toolbar button share this, so both reload the log.
struct ShowLogButton: View {
    @Environment(\.showLog) private var showLog

    var body: some View {
        Button { showLog() } label: { Label("Activity Log", systemImage: "list.bullet.rectangle") }
            .help("What macstorage changed (⌘L)")
    }
}

/// Every run that deleted, moved, rebuilt or uninstalled something — from
/// this app or the terminal — with what it printed. Scans are not listed.
struct LogView: View {
    static let windowID = "log"

    @Bindable var model: LogModel

    var body: some View {
        VStack(spacing: 0) {
            if model.log.entries.isEmpty {
                empty
            } else {
                HStack(spacing: 0) {
                    list.frame(width: 300)
                    Divider()
                    detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Divider()
            footer
        }
        .frame(minWidth: 760, minHeight: 460)
        .task { await model.load() }
        .alert("Something went wrong", isPresented: errorIsPresented) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }

    @ViewBuilder private var empty: some View {
        if model.isLoading {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView(
                "Nothing changed yet",
                systemImage: "list.bullet.rectangle",
                description: Text("Each delete, move, rebuild and uninstall is recorded here, with what macstorage printed. Scans are not.")
            )
        }
    }

    private var list: some View {
        List(model.log.entries, selection: $model.selectedID) { entry in
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: entry.succeeded ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .foregroundStyle(entry.succeeded ? Color.green : Color.red)
                    .accessibilityLabel(entry.succeeded ? "Done" : "Failed")
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title).fontWeight(.medium)
                    if let subject = entry.subject {
                        Text((subject as NSString).abbreviatingWithTildeInPath).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                    Text("\(entry.time) · \(entry.byApp ? "app" : "terminal")")
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 2)
            .tag(entry.id)
        }
    }

    @ViewBuilder private var detail: some View {
        if let entry = model.selected {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(entry.title).font(.headline)
                    Text(entry.succeeded ? "done" : "failed (exit \(entry.exitStatus))")
                        .font(.caption).foregroundStyle(entry.succeeded ? Color.secondary : Color.red)
                    Spacer()
                    Text("\(entry.time) · \(entry.seconds)s").font(.caption).foregroundStyle(.secondary)
                }
                Text(entry.command)
                    .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    .textSelection(.enabled)
                ScrollView {
                    Text(entry.output.isEmpty ? "(no output)" : entry.output)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
            }
            .padding(12)
        } else {
            Text("Choose an entry").foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(model.log.path.isEmpty ? "" : model.log.path)
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                .textSelection(.enabled)
            Spacer()
            Button("Refresh") { Task { await model.load() } }
                .disabled(model.isLoading)
            Button("Reveal in Finder") { reveal() }
                .disabled(model.log.entries.isEmpty)
            Button("Open in Console") { openInConsole() }
                .disabled(model.log.entries.isEmpty)
        }
        .padding(12)
    }

    private func reveal() {
        guard let file = model.logFile else { return }
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }

    private func openInConsole() {
        guard let file = model.logFile else { return }
        guard let console = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Console") else {
            model.errorMessage = "Console is not installed. The log is at \(file.path)."
            return
        }
        NSWorkspace.shared.open([file], withApplicationAt: console, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            guard let error else { return }
            Task { @MainActor in model.errorMessage = "Console could not open the log: \(error.localizedDescription)" }
        }
    }
}
