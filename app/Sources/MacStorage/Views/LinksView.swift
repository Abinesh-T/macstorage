import MacStorageKit
import SwiftUI

/// Developer folders that can live on an external drive. Each moves on its
/// own; the tool keeps finding it through a link left in its place.
struct LinksView: View {
    @Bindable var model: LinkModel
    @Environment(\.showLog) private var showLog

    var body: some View {
        VStack(spacing: 0) {
            if let text = model.notice { notice(text) }
            header
            Divider()
            content
            Divider()
            footer
        }
        .task { if model.folders.isEmpty { await model.load() } }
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

    private var header: some View {
        HStack(spacing: 16) {
            driveControl
            Spacer()
            stat("On the drive", model.bytesOnDrive)
            stat("Could move", model.bytesMovable)
        }
        .padding(12)
    }

    @ViewBuilder private var driveControl: some View {
        let report = model.report
        if report.hasTarget && !report.mounted && !model.canChooseDrive {
            Label("\(report.targetName) is not plugged in", systemImage: "externaldrive.badge.exclamationmark")
                .foregroundStyle(.orange)
        } else if model.canChooseDrive && !report.drives.isEmpty {
            Picker("Drive", selection: $model.drive) {
                ForEach(report.drives) { drive in
                    Text("\(drive.name) — \(ByteFormat.string(drive.free)) free").tag(Optional(drive.path))
                }
            }
            .fixedSize()
        } else if let drive = model.drive {
            Label("\((drive as NSString).lastPathComponent) — \(ByteFormat.string(model.driveFree ?? 0)) free",
                  systemImage: "externaldrive.fill")
        } else {
            Label("Plug in an external drive", systemImage: "externaldrive")
                .foregroundStyle(.secondary)
        }
    }

    private func stat(_ title: String, _ bytes: Int64) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(ByteFormat.string(bytes)).font(.title3.weight(.semibold)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var content: some View {
        if model.phase == .loading && model.folders.isEmpty {
            ProgressView("Measuring folders…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.folders.isEmpty {
            ContentUnavailableView("Nothing to move", systemImage: "externaldrive",
                                   description: Text("None of the developer tools whose folders can move are set up on this Mac."))
        } else {
            List(model.folders) { folder in
                FolderRow(folder: folder, action: model.action(for: folder),
                          working: model.isWorking(on: folder), enabled: model.phase == .ready) { action in
                    Task { await model.perform(action, on: folder) }
                }
            }
            .listStyle(.inset)
        }
    }

    private var footer: some View {
        Text("A moved folder is reached through a link, so its tool works as before. If the drive is unplugged the tool downloads what it needs again; plug it back in and choose Relink if a folder shows as broken.")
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

private struct FolderRow: View {
    let folder: LinkFolder
    let action: LinkModel.Action
    let working: Bool
    let enabled: Bool
    let perform: (LinkModel.Action) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .frame(width: 18)
                .accessibilityLabel(status)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(folder.label)
                    Text(status).font(.caption).foregroundStyle(tint)
                }
                Text(location)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(location)
            }
            Spacer(minLength: 12)
            Text(folder.bytes > 0 ? ByteFormat.string(folder.bytes) : "—").monospacedDigit()
            button.frame(minWidth: 110, alignment: .trailing)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var button: some View {
        if working {
            ProgressView().controlSize(.small)
        } else {
            switch action {
            case .move: Button("Move to Drive") { perform(action) }.disabled(!enabled)
            case .moveBack: Button("Move Back") { perform(action) }.disabled(!enabled)
            case .relink: Button("Relink") { perform(action) }.disabled(!enabled)
            case let .unavailable(reason):
                Image(systemName: "info.circle").foregroundStyle(.secondary).help(reason)
                    .accessibilityLabel(reason)
            }
        }
    }

    private var location: String {
        let home = NSHomeDirectory()
        let path = folder.path.hasPrefix(home) ? "~" + folder.path.dropFirst(home.count) : folder.path
        return folder.state == .local ? path : "\(path) → \(folder.destination)"
    }

    private var status: String {
        switch folder.state {
        case .local: folder.busy ? "on this Mac · in use" : "on this Mac"
        case .linked: "on the drive"
        case .broken: "link broken"
        case .offline: "drive unplugged"
        case .elsewhere: "linked by hand"
        }
    }

    private var icon: String {
        switch folder.state {
        case .local: "internaldrive"
        case .linked: "externaldrive.fill"
        case .broken: "exclamationmark.triangle.fill"
        case .offline: "externaldrive.badge.xmark"
        case .elsewhere: "link"
        }
    }

    private var tint: Color {
        switch folder.state {
        case .local, .elsewhere: .secondary
        case .linked: .accentColor
        case .broken: .orange
        case .offline: .secondary
        }
    }
}
