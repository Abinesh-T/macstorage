import AppKit
import MacStorageKit
import SwiftUI

/// Programming tools by language: a sidebar of the languages found on this
/// Mac and, for the one chosen, its runtime versions, SDKs, emulators and
/// caches. Python also shows its virtual and conda environments.
struct ProgrammingView: View {
    @Bindable var model: ProgrammingModel
    @Bindable var python: PythonModel
    @Environment(\.showLog) private var showLog

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 210)
            Divider()
            detail.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Two tasks, so the environment search does not wait for the tool scan.
        .task { if model.report.tools.isEmpty { await model.load() } }
        .task { if python.envs.isEmpty { await python.load() } }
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

    private var tools: [DevTool] { model.tools(hasPythonEnvs: !python.envs.isEmpty) }

    @ViewBuilder private var sidebar: some View {
        if model.phase == .loading && model.report.tools.isEmpty {
            ProgressView("Looking for tools…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(tools, selection: $model.selectedToolID) { tool in
                HStack(spacing: 8) {
                    Image(systemName: Self.icon(tool.id)).frame(width: 18).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(tool.label)
                    Spacer()
                    Text(ByteFormat.string(sidebarBytes(tool))).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
                .tag(tool.id)
            }
            .listStyle(.sidebar)
        }
    }

    /// Python's figure includes its environments, which `--dev` does not list.
    private func sidebarBytes(_ tool: DevTool) -> Int64 {
        tool.id == "python" ? tool.totalBytes + python.totalBytes : tool.totalBytes
    }

    @ViewBuilder private var detail: some View {
        if let id = model.selectedToolID, let tool = tools.first(where: { $0.id == id }) {
            if tool.id == "python" {
                PythonDetail(tool: tool, model: model, python: python)
            } else {
                ToolDetail(tool: tool, model: model)
            }
        } else if !model.report.tools.isEmpty || !python.envs.isEmpty {
            Text("Choose a language").foregroundStyle(.secondary)
        } else if model.phase == .ready {
            ContentUnavailableView("No programming tools found", systemImage: "chevron.left.forwardslash.chevron.right",
                                   description: Text("No runtimes, SDKs or caches for the languages macstorage knows were found."))
        }
    }

    /// One symbol per language; a new language falls back to a generic one.
    private static let icons: [String: String] = [
        "python": "p.circle", "node": "n.circle", "java": "cup.and.saucer", "android": "iphone.gen3",
        "flutter": "f.circle", "xcode": "hammer", "ruby": "diamond", "go": "g.circle", "rust": "r.circle",
        "php": "p.square",
    ]
    static func icon(_ id: String) -> String { icons[id] ?? "chevron.left.forwardslash.chevron.right" }
}

/// Python: its environments, or its versions and caches.
private struct PythonDetail: View {
    enum Part: Hashable { case environments, versions }

    let tool: DevTool
    @Bindable var model: ProgrammingModel
    @Bindable var python: PythonModel
    @State private var part: Part = .environments

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $part) {
                Text("Environments (\(python.envs.count))").tag(Part.environments)
                Text("Versions & caches (\(tool.items.count))").tag(Part.versions)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(12)
            Divider()
            switch part {
            case .environments: PythonView(model: python)
            case .versions: ToolDetail(tool: tool, model: model)
            }
        }
    }
}

/// A language's items, grouped by kind, each with Reveal in Finder and — for
/// a cache in the cleanup manifest — Delete.
private struct ToolDetail: View {
    let tool: DevTool
    @Bindable var model: ProgrammingModel
    @State private var deleting: DevItem?

    var body: some View {
        VStack(spacing: 0) {
            if let text = model.notice { notice(text) }
            HStack {
                Label(tool.label, systemImage: ProgrammingView.icon(tool.id)).font(.title3.weight(.semibold))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(ByteFormat.string(tool.totalBytes)).font(.title3.weight(.semibold)).monospacedDigit()
                    Text("\(tool.items.count) items").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(12)
            Divider()
            if tool.items.isEmpty {
                ContentUnavailableView("No versions or caches", systemImage: "tray",
                                       description: Text("Nothing besides its environments was found."))
            } else {
                List {
                    ForEach(DevItem.Kind.allCases, id: \.self) { kind in
                        let items = tool.items(of: kind)
                        if !items.isEmpty {
                            Section(Self.title(kind)) {
                                ForEach(items) { item in
                                    DevItemRow(item: item, working: model.isWorking(on: item),
                                               enabled: model.phase == .ready) { deleting = item }
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
            Divider()
            Text("Delete is offered for caches that re-download or rebuild on their own. Runtime versions, SDKs and emulators are listed so you can see what they take; remove them with the tool that installed them (nvm uninstall, pyenv uninstall, brew uninstall, Android Studio).")
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: deletingIsPresented, presenting: deleting) { item in
            Button("Delete \(ByteFormat.string(item.freeable))", role: .destructive) { Task { await model.delete(item) } }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("\(item.path)\n\nIt is downloaded or rebuilt again when needed. Quit the tools that use it first.")
        }
    }

    private var deletingIsPresented: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    static func title(_ kind: DevItem.Kind) -> String {
        switch kind {
        case .runtime: "Installed versions"
        case .sdk: "SDKs"
        case .device: "Emulators"
        case .cache: "Caches and packages"
        }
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

private struct DevItemRow: View {
    let item: DevItem
    let working: Bool
    let enabled: Bool
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                    if !item.note.isEmpty {
                        Text(item.note).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                }
                Text((item.path as NSString).abbreviatingWithTildeInPath)
                    .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                    .help(item.path)
            }
            Spacer(minLength: 12)
            Text(ByteFormat.string(item.bytes)).monospacedDigit()
            HStack(spacing: 6) {
                if working {
                    ProgressView().controlSize(.small)
                } else if item.canDelete {
                    Button("Delete") { delete() }.disabled(!enabled)
                        .help("Frees \(ByteFormat.string(item.freeable))")
                }
                Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)]) } label: {
                    Image(systemName: "magnifyingglass")
                }
                .help("Reveal in Finder")
                .accessibilityLabel("Reveal \(item.name) in Finder")
            }
            .frame(minWidth: 110, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }
}
