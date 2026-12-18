import XCTest
@testable import DiskManagerCore

final class AppPreferencesMigrationTests: XCTestCase {
    func testMigratesLegacyExecutablePreferences() throws {
        let legacy: [String: Any] = [
            "com.disksweep.license_state_plan": "Pro Family",
            "com.disksweep.license_state_key": "example-key",
            "com.disksweep.license_state_time": 123.0,
            "com.disksweep.license_email": "example@example.com",
            "com.disksweep.bound_fingerprint": "MAC-1234",
            "com.disksweep.free_cleaned_bytes": 42,
            "com.disksweep.hasCompletedOnboarding": true,
            "DiskSweep.FallbackHardwareUUID": "example-uuid",
            "unrelatedSetting": "do not migrate"
        ]
        let result = try XCTUnwrap(AppPreferencesMigration.migratedPreferences(current: [:], legacy: legacy))
        XCTAssertEqual(result["com.disksweep.license_state_key"] as? String, "example-key")
        XCTAssertEqual(result["com.disksweep.license_state_plan"] as? String, "Pro Family")
        XCTAssertEqual(result["com.disksweep.free_cleaned_bytes"] as? Int, 42)
        XCTAssertEqual(result["com.disksweep.hasCompletedOnboarding"] as? Bool, true)
        XCTAssertEqual(result["DiskSweep.FallbackHardwareUUID"] as? String, "example-uuid")
        XCTAssertNil(result["unrelatedSetting"])
        XCTAssertEqual(result[AppPreferencesMigration.marker] as? Bool, true)
    }

    func testPreservesExistingNewPreferencesAndDoesNotMixLicenses() throws {
        let current: [String: Any] = [
            "com.disksweep.license_state_key": "new-key",
            "com.disksweep.free_cleaned_bytes": 99,
            "unrelatedSetting": true
        ]
        let legacy: [String: Any] = [
            "com.disksweep.license_state_key": "old-key",
            "com.disksweep.license_email": "old@example.com",
            "com.disksweep.free_cleaned_bytes": 42,
            "com.disksweep.hasCompletedOnboarding": true
        ]
        let result = try XCTUnwrap(AppPreferencesMigration.migratedPreferences(current: current, legacy: legacy))
        XCTAssertEqual(result["com.disksweep.license_state_key"] as? String, "new-key")
        XCTAssertNil(result["com.disksweep.license_email"])
        XCTAssertEqual(result["com.disksweep.free_cleaned_bytes"] as? Int, 99)
        XCTAssertEqual(result["unrelatedSetting"] as? Bool, true)
        XCTAssertEqual(result["com.disksweep.hasCompletedOnboarding"] as? Bool, true)
    }

    func testDoesNotRestoreDeactivatedLicenseAfterMigration() {
        let current: [String: Any] = [AppPreferencesMigration.marker: true]
        let legacy: [String: Any] = ["com.disksweep.license_state_key": "old-key"]
        XCTAssertNil(AppPreferencesMigration.migratedPreferences(current: current, legacy: legacy))
    }
}
