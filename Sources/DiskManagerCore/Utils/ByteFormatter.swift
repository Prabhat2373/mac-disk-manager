import Foundation

public struct ByteFormatter: Sendable {
    public static func format(_ bytes: Int64) -> String {
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    public static func formatWithDetails(_ bytes: Int64) -> String {
        let formatted = format(bytes)
        let numberFormatter = NumberFormatter()
        numberFormatter.numberStyle = .decimal
        let exact = numberFormatter.string(from: NSNumber(value: bytes)) ?? "\(bytes)"
        return "\(formatted) (\(exact) bytes)"
    }
}
