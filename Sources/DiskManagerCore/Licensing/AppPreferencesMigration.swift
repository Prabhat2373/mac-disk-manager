import Foundation

/// Preserves the preferences of the old Swift Package executable when its
/// process name changes. The installed app's bundle identifier stays unchanged.
public enum AppPreferencesMigration {
    private static let legacyDomain = "DiskSweepApp"
    private static let currentDomain = "OtenceArc"
    static let marker = "com.otence.arc.legacyExecutablePreferencesMigrated"

    private static let licenseKeys = [
        "com.disksweep.license_state_plan",
        "com.disksweep.license_state_key",
        "com.disksweep.license_state_time",
        "com.disksweep.license_email",
        "com.disksweep.bound_fingerprint"
    ]
    private static let independentKeys = [
        "com.disksweep.free_cleaned_bytes",
        "com.disksweep.hasCompletedOnboarding",
        "DiskSweep.FallbackHardwareUUID"
    ]

    public static func migrateUnbundledAppPreferences(defaults: UserDefaults = .standard) {
        let current = defaults.persistentDomain(forName: currentDomain) ?? [:]
        let legacy = defaults.persistentDomain(forName: legacyDomain) ?? [:]
        guard let migrated = migratedPreferences(current: current, legacy: legacy) else { return }
        defaults.setPersistentDomain(migrated, forName: currentDomain)
    }

    /// A pure transformation so migration behavior can be tested without
    /// accessing or modifying anyone's actual license or user preferences.
    static func migratedPreferences(current: [String: Any], legacy: [String: Any]) -> [String: Any]? {
        guard current[marker] as? Bool != true else { return nil }
        var migrated = current

        // Import the license as a group, never combine two different licenses.
        if !licenseKeys.contains(where: { current[$0] != nil }) {
            for key in licenseKeys {
                if let value = legacy[key] { migrated[key] = value }
            }
        }
        for key in independentKeys where current[key] == nil {
            if let value = legacy[key] { migrated[key] = value }
        }

        // Mark completion even for a fresh install. A later deactivation
        // must not re-import a license from the legacy preferences.
        migrated[marker] = true
        return migrated
    }
}
