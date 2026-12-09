import Foundation
import AppKit

public struct SafetyAssessment: Sendable {
    public let level: SafetyLevel
    public let isBlocked: Bool
    public let reason: String?

    public init(level: SafetyLevel, isBlocked: Bool, reason: String? = nil) {
        self.level = level
        self.isBlocked = isBlocked
        self.reason = reason
    }
}

public struct SystemSafeguards: Sendable {
    /// Whitelist of system critical directory prefixes that can NEVER be deleted or modified
    private static let systemCriticalPrefixes: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/etc",
        "/var/db",
        "/private/etc",
        "/private/var/db",
        "/Library/Apple",
        "/Library/SystemExtensions",
        "/Library/Security",
        "/Library/Keychains",
        "/Library/KernelExtensions",
        "/Library/CoreMediaIO"
    ]

    /// Suffixes and sensitive configuration names that are strictly protected
    private static let sensitiveNamePatterns: [String] = [
        ".ssh",
        ".gnupg",
        ".aws",
        ".azure",
        ".kube",
        ".docker",
        ".password-store",
        "keychain-db",
        "login.keychain",
        "login.keychain-db"
    ]

    /// Vital user data containers and libraries that require strict caution or protection
    private static let userVitalFolderNames: Set<String> = [
        "Desktop",
        "Documents",
        "Pictures",
        "Music",
        "Movies",
        "Downloads"
    ]

    /// Evaluates whether a file or directory is strictly protected by safety stoppers
    public static func isProtected(url: URL) -> Bool {
        assess(url: url).isBlocked
    }

    /// Full safety assessment classifying items into Safe, Caution, or Blocked
    public static func assess(url: URL) -> SafetyAssessment {
        let standardized = url.standardizedFileURL
        let originalAssessment = assessPath(standardized)
        guard !originalAssessment.isBlocked, standardized.path != "/" else { return originalAssessment }

        // Resolve ancestors while preserving the final entry, which may itself be a link.
        let resolved = standardized.deletingLastPathComponent().resolvingSymlinksInPath()
            .appendingPathComponent(standardized.lastPathComponent)
        return resolved.path == standardized.path ? originalAssessment : assessPath(resolved)
    }

    private static func assessPath(_ url: URL) -> SafetyAssessment {
        let path = url.path

        // 1. Root / Mount point protection
        if path == "/" || path == "/Users" || path == "/Applications" || path == "/Library" || path == "/Volumes" {
            return SafetyAssessment(level: .blocked, isBlocked: true, reason: "Root operating system mount point.")
        }

        // 2. User home root protection
        let homePath = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        if path == homePath {
            return SafetyAssessment(level: .blocked, isBlocked: true, reason: "Current user home directory root.")
        }

        // 3. User top-level vital personal folders (e.g. ~/Documents itself, not individual files inside)
        for folder in userVitalFolderNames {
            let vitalPath = (homePath as NSString).appendingPathComponent(folder)
            if path == vitalPath {
                return SafetyAssessment(level: .blocked, isBlocked: true, reason: "Primary macOS '\(folder)' user folder cannot be deleted.")
            }
        }

        // 4. Critical macOS System Integrity Protection (SIP) paths
        for prefix in systemCriticalPrefixes {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return SafetyAssessment(level: .blocked, isBlocked: true, reason: "System component required by macOS.")
            }
        }

        // 5. Active Running Applications check (prevents corrupting active software)
        let runningApps = NSWorkspace.shared.runningApplications
        for app in runningApps {
            if let bundleURL = app.bundleURL {
                let bundlePath = bundleURL.standardizedFileURL.path
                if path == bundlePath || path.hasPrefix(bundlePath + "/") {
                    let appName = app.localizedName ?? "Application"
                    return SafetyAssessment(level: .blocked, isBlocked: true, reason: "'\(appName)' is currently running. Quit the app before attempting to modify it.")
                }
            }
        }

        // 6. Security credentials, keychains, SSH keys
        let lastComponent = url.lastPathComponent.lowercased()
        for pattern in sensitiveNamePatterns {
            if lastComponent == pattern || path.contains("/" + pattern + "/") || path.hasSuffix("/" + pattern) {
                return SafetyAssessment(level: .blocked, isBlocked: true, reason: "Protected security credentials, keychains, or encryption keys.")
            }
        }

        // 7. Apple system preferences & Mail/Messages databases
        if path.contains("/Library/Preferences/com.apple.") {
            return SafetyAssessment(level: .blocked, isBlocked: true, reason: "Protected macOS system preference configuration.")
        }
        if path.contains("/Library/Mail") || path.contains("/Library/Messages") {
            return SafetyAssessment(level: .blocked, isBlocked: true, reason: "macOS Mail and Messages database.")
        }
        if path.contains("/Library/Mobile Documents") && (path.hasSuffix("/Mobile Documents") || path.hasSuffix("/com~apple~CloudDocs")) {
            return SafetyAssessment(level: .blocked, isBlocked: true, reason: "iCloud Drive root storage container.")
        }

        // 8. Time Machine backups
        if path.hasSuffix(".backupbundle") || path.hasSuffix(".sparsebundle") || path.contains("Backups.backupdb") {
            return SafetyAssessment(level: .blocked, isBlocked: true, reason: "Time Machine backup volume.")
        }

        // 9. Git version control history (.git)
        if url.pathComponents.contains(where: { $0.lowercased() == ".git" }) {
            return SafetyAssessment(level: .blocked, isBlocked: true, reason: "Git version control repository history.")
        }

        // 10. Photo / Media Libraries (Caution)
        if lastComponent.hasSuffix(".photoslibrary") || lastComponent.hasSuffix(".musiclibrary") {
            return SafetyAssessment(level: .caution, isBlocked: false, reason: "Primary media library bundle.")
        }

        // 11. Caution for active Documents or Projects
        if path.hasPrefix(homePath + "/Documents") || path.hasPrefix(homePath + "/Desktop") {
            return SafetyAssessment(level: .caution, isBlocked: false, reason: "User document or workspace file.")
        }

        // 12. Safe to clean (Caches, Logs, Trash, DerivedData, temp downloads)
        return SafetyAssessment(level: .safe, isBlocked: false, reason: "Safe cleanable temporary data.")
    }

    /// Provides human-readable reason why a file cannot be deleted
    public static func protectionReason(for url: URL) -> String? {
        assess(url: url).reason
    }
}
