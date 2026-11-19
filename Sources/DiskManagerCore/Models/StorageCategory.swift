import Foundation

public enum StorageCategory: String, Codable, Sendable, CaseIterable {
    case system = "System"
    case userCache = "User Caches"
    case systemCache = "System Caches"
    case logs = "Logs & Diagnostics"
    case trash = "Trash"
    case developer = "Developer Tools"
    case applications = "Applications"
    case appResiduals = "App Leftovers"
    case downloads = "Downloads"
    case media = "Audio & Video"
    case documents = "Documents & Archives"
    case duplicates = "Duplicates"
    case other = "Other Files"

    public var iconName: String {
        switch self {
        case .system: return "internaldrive"
        case .userCache: return "cylinder.split.1x2"
        case .systemCache: return "cpu"
        case .logs: return "doc.text.magnifyingglass"
        case .trash: return "trash"
        case .developer: return "hammer"
        case .applications: return "app.badge"
        case .appResiduals: return "archivebox"
        case .downloads: return "arrow.down.circle"
        case .media: return "play.tv"
        case .documents: return "folder"
        case .duplicates: return "square.on.square"
        case .other: return "questionmark.folder"
        }
    }

    public var defaultSafetyLevel: SafetyLevel {
        switch self {
        case .userCache, .systemCache, .logs, .trash:
            return .safe
        case .developer, .appResiduals, .downloads, .duplicates:
            return .reviewRecommended
        case .system, .applications, .documents, .media, .other:
            return .caution
        }
    }
}

public enum SafetyLevel: String, Codable, Sendable {
    case safe = "Safe to clean"
    case reviewRecommended = "Review recommended"
    case caution = "Review before cleaning"
    case blocked = "System protected"

    public var badgeColorHex: String {
        switch self {
        case .safe: return "#34C759" // Apple Green
        case .reviewRecommended: return "#FF9500" // Apple Orange
        case .caution: return "#FF9500" // Apple Orange
        case .blocked: return "#FF3B30" // Apple Red
        }
    }
}
