import Foundation

/// Sizes formatted exactly as the engine prints them (1024-based, one decimal),
/// so a number in the app matches the same number in the terminal.
public enum ByteFormat {
    private static let units = ["B", "KB", "MB", "GB", "TB"]

    public static func string(_ bytes: Int64) -> String {
        var value = Double(max(bytes, 0))
        var unit = 0
        while value >= 1024, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        let number = unit == 0 ? String(Int(value)) : String(format: "%.1f", value)
        return "\(number) \(units[unit])"
    }
}
