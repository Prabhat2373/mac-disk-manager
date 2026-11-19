import Foundation
import IOKit
import CryptoKit

/// Extracts and manages stable, anonymized hardware identifiers for Mac license binding.
public enum HardwareIdentifier {
    
    /// Returns the stable `IOPlatformUUID` of this Mac.
    /// Used by Apple and professional macOS software for machine identity.
    public static var rawPlatformUUID: String {
        let platformExpert = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("IOPlatformExpertDevice")
        )
        guard platformExpert != 0 else {
            return fallbackUUID
        }
        defer { IOObjectRelease(platformExpert) }
        
        if let property = IORegistryEntryCreateCFProperty(
            platformExpert,
            kIOPlatformUUIDKey as CFString,
            kCFAllocatorDefault,
            0
        ) {
            let uuid = property.takeRetainedValue() as? String
            return uuid ?? fallbackUUID
        }
        return fallbackUUID
    }
    
    /// User-friendly computer name (e.g. "Prabhat's MacBook Pro")
    public static var computerName: String {
        return Host.current().localizedName ?? "My Mac"
    }
    
    /// Generates a hashed, privacy-preserving machine fingerprint string.
    /// Format: `MAC-[SHORT_HASH]` (e.g., `MAC-A7B2-C93F-E104`)
    /// Stable across restarts and OS upgrades, preventing multi-Mac spoofing.
    public static var machineFingerprint: String {
        let raw = rawPlatformUUID
        let input = "DiskSweep:v1:\(raw)"
        let digest = SHA256.hash(data: Data(input.utf8))
        let hex = digest.map { String(format: "%02X", $0) }.joined()
        
        let chunk1 = hex.prefix(4)
        let chunk2 = hex.dropFirst(4).prefix(4)
        let chunk3 = hex.dropFirst(8).prefix(4)
        return "MAC-\(chunk1)-\(chunk2)-\(chunk3)"
    }
    
    private static var fallbackUUID: String {
        let key = "DiskSweep.FallbackHardwareUUID"
        if let saved = UserDefaults.standard.string(forKey: key) {
            return saved
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }
}
