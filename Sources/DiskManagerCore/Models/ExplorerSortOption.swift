import Foundation

public enum ExplorerSortOption: String, CaseIterable, Identifiable, Sendable {
    case sizeDescending = "Size: Big to Small"
    case sizeAscending = "Size: Small to Big"
    case nameAscending = "Name: A to Z"
    case nameDescending = "Name: Z to A"
    case dateModifiedDescending = "Date: Newest First"
    case dateModifiedAscending = "Date: Oldest First"

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .sizeDescending: return "Size ↓"
        case .sizeAscending: return "Size ↑"
        case .nameAscending: return "Name A-Z"
        case .nameDescending: return "Name Z-A"
        case .dateModifiedDescending: return "Date ↓"
        case .dateModifiedAscending: return "Date ↑"
        }
    }

    public var iconName: String {
        switch self {
        case .sizeDescending: return "arrow.down"
        case .sizeAscending: return "arrow.up"
        case .nameAscending: return "textformat.abc"
        case .nameDescending: return "textformat.abc"
        case .dateModifiedDescending: return "clock.arrow.down"
        case .dateModifiedAscending: return "clock.arrow.up"
        }
    }
}
