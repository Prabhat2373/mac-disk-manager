import Foundation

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
        "/Library/Keychains"
    ]

    /// Suffixes and sensitive configuration names that are strictly protected
    private static let sensitiveNamePatterns: [String] = [
        ".ssh",
        ".gnupg",
        ".aws",
        ".password-store",
        "keychain-db",
        "login.keychain",
        "login.keychain-db"
    ]

    /// Evaluates whether a file or directory is strictly protected by system safeguards
    public static func isProtected(url: URL) -> Bool {
        let path = url.standardizedFileURL.path

        // Check if root or essential mount point
        if path == "/" || path == "/Users" || path == "/Applications" || path == "/Library" {
            return true
        }

        // Check user home root
        let homePath = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        if path == homePath {
            return true
        }

        // Check critical macOS OS system paths
        for prefix in systemCriticalPrefixes {
            if path == prefix || path.hasPrefix(prefix + "/") {
                return true
            }
        }

        // Check Apple system preference files
        if path.contains("/Library/Preferences/com.apple.") {
            return true
        }

        // Check user keychains and secrets
        if path.contains("/Library/Keychains") {
            return true
        }

        // Check sensitive security credentials
        let lastComponent = url.lastPathComponent.lowercased()
        for pattern in sensitiveNamePatterns {
            if lastComponent == pattern || path.contains("/" + pattern + "/") {
                return true
            }
        }

        return false
    }

    /// Provides human-readable reason why a file cannot be deleted
    public static func protectionReason(for url: URL) -> String? {
        guard isProtected(url: url) else { return nil }

        let path = url.path.lowercased()
        if path.hasPrefix("/system") || path.hasPrefix("/usr") || path.hasPrefix("/bin") {
            return "Critical macOS operating system file protected by System Integrity Protection (SIP)."
        }
        if path.contains("keychain") {
            return "Protected security keychain containing stored passwords and certificates."
        }
        if path.contains(".ssh") || path.contains(".aws") || path.contains(".gnupg") {
            return "Protected security credentials folder."
        }
        if path.contains("com.apple.") {
            return "Apple system preference configuration."
        }
        return "Protected system folder essential for macOS stability."
    }
}
