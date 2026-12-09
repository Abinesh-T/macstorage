import MacStorageKit
import SwiftUI

/// One expandable row per category: a tick box, a bar split by tier, and the
/// items behind it.
struct CategoryListView: View {
    let model: DashboardModel
    @State private var expanded: Set<String> = []

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Text("Reclaimable by category").font(.headline).padding(.bottom, 8)
                ForEach(model.groups) { group in
                    if group.id != model.groups.first?.id { Divider() }
                    DisclosureGroup(isExpanded: binding(for: group.id)) {
                        VStack(spacing: 0) {
                            ForEach(group.items) { item in
                                ItemRow(item: item, isSelected: model.isSelected(item)) { model.toggle(item) }
                            }
                        }
                        .padding(.leading, 28)
                    } label: {
                        CategoryHeader(model: model, group: group)
                    }
                    .padding(.vertical, 6)
                }
                HStack(spacing: 20) {
                    ForEach(CleanupLevel.allCases) { level in
                        LegendEntry(color: .level(level), text: level.name)
                    }
                    LegendEntry(color: .segmentOff, text: "Not selected")
                }
                .padding(.top, 12)
            }
        }
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(id) },
            set: { if $0 { expanded.insert(id) } else { expanded.remove(id) } }
        )
    }
}

private struct CategoryHeader: View {
    let model: DashboardModel
    let group: CategoryGroup

    var body: some View {
        HStack(spacing: 10) {
            CheckBox(state: model.state(of: group), label: group.label) { model.toggle(group) }
            Text(group.label).frame(width: 210, alignment: .leading).lineLimit(1)
            TierBar(model: model, group: group)
            Text(ByteFormat.string(model.selectedBytes(in: group)))
                .monospacedDigit()
                .frame(width: 84, alignment: .trailing)
                .help("Selected, of \(ByteFormat.string(group.bytes)) found")
        }
    }
}

/// The category's size as a bar, on a scale shared by every category, split
/// into one segment per tier. A segment is greyed when none of it is selected.
private struct TierBar: View {
    let model: DashboardModel
    let group: CategoryGroup

    var body: some View {
        GeometryReader { proxy in
            let scale = model.largestGroupBytes > 0 ? CGFloat(group.bytes) / CGFloat(model.largestGroupBytes) : 0
            let width = max(4, proxy.size.width * scale)
            let levels = CleanupLevel.allCases.filter { group.bytes(at: $0) > 0 }
            let gaps = CGFloat(max(levels.count - 1, 0)) * 2
            HStack(spacing: 2) {
                ForEach(levels) { level in
                    Rectangle()
                        .fill(isSelected(level) ? Color.level(level) : Color.segmentOff)
                        .frame(width: max(2, (width - gaps) * CGFloat(group.bytes(at: level)) / CGFloat(group.bytes)))
                        .help("\(group.label) · \(level.name) · \(ByteFormat.string(group.bytes(at: level)))")
                }
            }
            .clipShape(UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4))
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 14)
    }

    private func isSelected(_ level: CleanupLevel) -> Bool {
        group.items.contains { $0.level == level && model.isSelected($0) }
    }
}

private struct ItemRow: View {
    let item: ScanReport.Item
    let isSelected: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            CheckBox(state: isSelected ? .all : .none, label: item.displayPath, action: toggle)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayPath)
                    .font(.system(.callout, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item.displayPath)
                if !item.why.isEmpty {
                    Text(item.why).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            Text(item.level.name).font(.caption).foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
            Text(ByteFormat.string(item.bytes)).monospacedDigit().frame(width: 84, alignment: .trailing)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
    }
}

/// A three-state tick box (all / some / none), which SwiftUI's Toggle lacks.
private struct CheckBox: View {
    let state: SelectionState
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(state == .none ? Color.secondary : Color.accentColor)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(.isToggle)
    }

    private var symbol: String {
        switch state {
        case .all: "checkmark.square.fill"
        case .some: "minus.square.fill"
        case .none: "square"
        }
    }

    private var accessibilityValue: String {
        switch state {
        case .all: "selected"
        case .some: "partly selected"
        case .none: "not selected"
        }
    }
}
