import MacStorageKit
import SwiftUI

/// The three headline numbers and one bar per disk.
struct SummaryView: View {
    let model: DashboardModel

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                tile("Free now · internal disk", model.freeBytes)
                tile("Selected to delete", model.selectedBytes)
                tile("Free after · internal disk", model.freeAfterBytes)
            }
            ForEach(model.disks) { disk in diskCard(disk) }
        }
    }

    private func tile(_ title: String, _ bytes: Int64) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout).foregroundStyle(.secondary)
                Text(ByteFormat.string(bytes))
                    .font(.system(size: 28, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
    }

    private func diskCard(_ disk: DiskUsage) -> some View {
        let parts: [(name: String, bytes: Int64, color: Color)] = [
            ("In use, stays", disk.kept, .diskKept),
            ("Selected", disk.selected, .level(.safe)),
            ("Free now", disk.free, .diskFree),
        ]
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(disk.id.isEmpty ? disk.name : "External disk \(disk.name)") · \(ByteFormat.string(disk.total))").font(.headline)
                GeometryReader { proxy in
                    let visible = parts.filter { $0.bytes > 0 }
                    let gaps = CGFloat(max(visible.count - 1, 0)) * 2
                    HStack(spacing: 2) {
                        ForEach(visible, id: \.name) { part in
                            Rectangle()
                                .fill(part.color)
                                .frame(width: max(2, (proxy.size.width - gaps) * CGFloat(part.bytes) / CGFloat(disk.total)))
                                .help("\(part.name) · \(ByteFormat.string(part.bytes))")
                        }
                    }
                    .frame(width: proxy.size.width, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .frame(height: 20)
                .animation(.easeOut(duration: 0.2), value: disk.selected)
                HStack(spacing: 20) {
                    ForEach(parts, id: \.name) { part in
                        LegendEntry(color: part.color, text: "\(part.name) \(ByteFormat.string(part.bytes))")
                    }
                }
            }
        }
    }
}
