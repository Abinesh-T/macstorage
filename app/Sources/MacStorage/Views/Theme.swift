import AppKit
import MacStorageKit
import SwiftUI

extension Color {
    /// A colour with separately chosen light and dark values.
    init(light: NSColor, dark: NSColor) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    private static func hex(_ value: UInt32) -> NSColor {
        NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    /// Space in use that the selection would not free.
    static let diskKept = Color(light: hex(0xBDBDBD), dark: hex(0x5C5C5C))
    static let diskFree = Color(light: hex(0xECECEC), dark: hex(0x2A2A2A))
    /// A bar segment that is not part of the current selection.
    static let segmentOff = Color(light: hex(0xDCDCDC), dark: hex(0x3A3A3A))

    /// One hue, light to dark with the tier, stepped separately for the dark background.
    static func level(_ level: CleanupLevel) -> Color {
        switch level {
        case .junk: Color(light: hex(0x84B9F3), dark: hex(0x9DC8F7))
        case .safe: Color(light: hex(0x257DE0), dark: hex(0x338CED))
        case .deep: Color(light: hex(0x0F4A96), dark: hex(0x1757AC))
        // Not a step on the ramp: these are outside the tiers, so they read as neutral.
        case .review: Color(light: hex(0x8A8A8A), dark: hex(0x8F8F8F))
        }
    }
}

/// A rounded panel, matching the grouped look of System Settings.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Coloured square + caption, for chart legends.
struct LegendEntry: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(text).font(.caption).foregroundStyle(.secondary)
        }
    }
}
