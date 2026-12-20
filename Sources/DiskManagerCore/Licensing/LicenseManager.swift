import Foundation
import CryptoKit

public enum LicensePlan: String, Codable, CaseIterable, Sendable {
    case free = "Free (Forever)"
    case proSingle = "Pro (Lifetime Single Mac)"
    case proFamily = "Pro Family / Multi-Mac (3 Macs)"

    public var isPro: Bool {
        self == .proSingle || self == .proFamily
    }

    public var badgeLabel: String {
        switch self {
        case .free: return "FREE TIER"
        case .proSingle: return "PRO (1 MAC)"
        case .proFamily: return "FAMILY (3 MACS)"
        }
    }

    public var maxDevices: Int {
        switch self {
        case .free: return 1
        case .proSingle: return 1
        case .proFamily: return 3
        }
    }
}

public struct LicenseStatus: Codable, Sendable {
    public let plan: LicensePlan
    public let key: String?
    public let email: String?
    public let machineFingerprint: String
    public let activationDate: Date?
    public let freeCleanedBytes: Int64
    public let maxFreeBytes: Int64
    public let activeDeviceSlots: Int
    public let maxAllowedDevices: Int

    public var remainingFreeBytes: Int64 {
        max(0, maxFreeBytes - freeCleanedBytes)
    }

    public var isQuotaExceeded: Bool {
        plan == .free && freeCleanedBytes >= maxFreeBytes
    }
}

public final class LicenseManager: @unchecked Sendable {
    public static let shared = LicenseManager()

    public static let defaultMaxFreeBytes: Int64 = 10 * 1024 * 1024 * 1024 // 10 GB Free Quota
    private let secretLock = NSLock()
    private let runtimeSecret: Data

    private let userDefaultsKey = "com.disksweep.license_state"
    private let cleanedBytesKey = "com.disksweep.free_cleaned_bytes"
    private let emailKey = "com.disksweep.license_email"
    private let boundFingerprintKey = "com.disksweep.bound_fingerprint"
    private let localSigningSecretKey = "com.disksweep.local_signing_secret"

    public struct SignedEntitlement: Codable, Sendable {
        public let version: Int
        public let licenseKey: String
        public let plan: String
        public let machineFingerprint: String
        public let expiresAt: TimeInterval
    }

    private init() {
        if let envSalt = ProcessInfo.processInfo.environment["LICENSE_SIGNING_SALT"], !envSalt.isEmpty {
            self.runtimeSecret = Data(envSalt.utf8)
        } else if let plistSalt = Bundle.main.object(forInfoDictionaryKey: "LicenseSigningSalt") as? String, !plistSalt.isEmpty {
            self.runtimeSecret = Data(plistSalt.utf8)
        } else if let stored = UserDefaults.standard.data(forKey: localSigningSecretKey), !stored.isEmpty {
            self.runtimeSecret = stored
        } else {
            var bytes = [UInt8](repeating: 0, count: 32)
            _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
            let generated = Data(bytes)
            UserDefaults.standard.set(generated, forKey: localSigningSecretKey)
            self.runtimeSecret = generated
        }
    }

    // MARK: - Validation Result
    public enum ValidationResult: Equatable {
        case valid(plan: LicensePlan)
        case invalid(reason: String)
    }

    // MARK: - Public State
    public func currentStatus() -> LicenseStatus {
        let plan = activePlan()
        let key = activeKey()
        let email = activeEmail()
        let cleaned = UserDefaults.standard.integer(forKey: cleanedBytesKey)
        let activationTime = UserDefaults.standard.double(forKey: "\(userDefaultsKey)_time")
        let fingerprint = HardwareIdentifier.machineFingerprint

        return LicenseStatus(
            plan: plan,
            key: key,
            email: email,
            machineFingerprint: fingerprint,
            activationDate: activationTime > 0 ? Date(timeIntervalSince1970: activationTime) : nil,
            freeCleanedBytes: Int64(cleaned),
            maxFreeBytes: Self.defaultMaxFreeBytes,
            activeDeviceSlots: plan == .free ? 0 : 1,
            maxAllowedDevices: plan.maxDevices
        )
    }

    public func activePlan() -> LicensePlan {
        if let saved = UserDefaults.standard.string(forKey: "\(userDefaultsKey)_plan"),
           let plan = LicensePlan(rawValue: saved) {
            return plan
        }
        return .free
    }

    public func activeKey() -> String? {
        UserDefaults.standard.string(forKey: "\(userDefaultsKey)_key")
    }

    public func activeEmail() -> String? {
        UserDefaults.standard.string(forKey: emailKey)
    }

    public var isPro: Bool {
        activePlan().isPro
    }

    // MARK: - Key Generation (Offline/Stripe Webhook helper)
    public func generateKey(for plan: LicensePlan, seed: String? = nil) -> String {
        let tierCode = (plan == .proFamily) ? "FAM3" : "PRO1"
        let randomBlock1 = seed ?? String(format: "%04X", UInt32.random(in: 0x1000...0xFFFF))
        let randomBlock2 = String(format: "%04X", UInt32.random(in: 0x1000...0xFFFF))
        let payload = "SWP-\(tierCode)-\(randomBlock1)-\(randomBlock2)"
        let checksum = computeChecksum(for: payload)
        return "\(payload)-\(checksum)"
    }

    // MARK: - Key Validation
    public func validate(key: String) -> ValidationResult {
        let cleaned = key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        let parts = cleaned.split(separator: "-").map(String.init)
        guard parts.count == 5 else {
            return .invalid(reason: "Invalid key format. Expected SWP-XXXX-XXXX-XXXX-XXXX")
        }

        guard parts[0] == "SWP" else {
            return .invalid(reason: "Invalid license prefix.")
        }

        let tierPart = parts[1]
        let plan: LicensePlan
        if tierPart == "PRO1" {
            plan = .proSingle
        } else if tierPart == "FAM3" {
            plan = .proFamily
        } else {
            return .invalid(reason: "Unrecognized license plan code: \(tierPart)")
        }

        let payload = "\(parts[0])-\(parts[1])-\(parts[2])-\(parts[3])"
        let expectedChecksum = computeChecksum(for: payload)

        if parts[4] == expectedChecksum {
            return .valid(plan: plan)
        } else {
            return .invalid(reason: "License signature verification failed. Please check your key.")
        }
    }

    // MARK: - Activation with Machine Binding
    public func activate(key: String, email: String? = nil) -> (success: Bool, message: String) {
        let result = validate(key: key)
        switch result {
        case .valid(let plan):
            let fingerprint = HardwareIdentifier.machineFingerprint
            
            // Store license info bound to this machine
            UserDefaults.standard.set(plan.rawValue, forKey: "\(userDefaultsKey)_plan")
            UserDefaults.standard.set(key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), forKey: "\(userDefaultsKey)_key")
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "\(userDefaultsKey)_time")
            UserDefaults.standard.set(fingerprint, forKey: boundFingerprintKey)
            
            if let userEmail = email?.trimmingCharacters(in: .whitespacesAndNewlines), !userEmail.isEmpty {
                UserDefaults.standard.set(userEmail, forKey: emailKey)
            }
            
            return (true, "Successfully activated \(plan.rawValue) on this Mac (\(fingerprint))!")
        case .invalid(let reason):
            return (false, reason)
        }
    }

    public func deactivate() {
        UserDefaults.standard.removeObject(forKey: "\(userDefaultsKey)_plan")
        UserDefaults.standard.removeObject(forKey: "\(userDefaultsKey)_key")
        UserDefaults.standard.removeObject(forKey: "\(userDefaultsKey)_time")
        UserDefaults.standard.removeObject(forKey: boundFingerprintKey)
        UserDefaults.standard.removeObject(forKey: emailKey)
    }

    // MARK: - Quota Restrictions
    public func recordCleanedBytes(_ bytes: Int64) {
        guard !isPro else { return }
        let current = UserDefaults.standard.integer(forKey: cleanedBytesKey)
        UserDefaults.standard.set(current + Int(bytes), forKey: cleanedBytesKey)
    }

    public func canClean(bytes: Int64) -> (allowed: Bool, reason: String?) {
        if isPro { return (true, nil) }

        let current = Int64(UserDefaults.standard.integer(forKey: cleanedBytesKey))
        if current + bytes > Self.defaultMaxFreeBytes {
            let remaining = max(0, Self.defaultMaxFreeBytes - current)
            let formattedRemaining = ByteFormatter.format(remaining)
            return (false, "Free plan limit reached (\(formattedRemaining) remaining of 10 GB quota). Upgrade to Pro for unlimited cleaning.")
        }
        return (true, nil)
    }

    // MARK: - Server Ed25519 Entitlement Verification
    public func verifyEntitlement(payloadBase64: String, signatureBase64: String, publicKeyBase64: String) -> SignedEntitlement? {
        guard let payloadData = Data(base64Encoded: payloadBase64),
              let signatureData = Data(base64Encoded: signatureBase64),
              let publicKeyData = Data(base64Encoded: publicKeyBase64),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData),
              publicKey.isValidSignature(signatureData, for: payloadData),
              let entitlement = try? JSONDecoder().decode(SignedEntitlement.self, from: payloadData) else {
            return nil
        }
        guard entitlement.expiresAt > Date().timeIntervalSince1970 else {
            return nil
        }
        return entitlement
    }

    // MARK: - Checksum Computation
    private func computeChecksum(for payload: String) -> String {
        secretLock.lock()
        let key = SymmetricKey(data: runtimeSecret)
        secretLock.unlock()
        let mac = HMAC<SHA256>.authenticationCode(for: Data(payload.utf8), using: key)
        let hex = mac.map { String(format: "%02X", $0) }.joined()
        return String(hex.prefix(4))
    }
}
