import SwiftUI
import DiskManagerCore
import AppKit

public struct SettingsLicensingView: View {
    @ObservedObject var appState: AppState
    @State private var inputKey = ""
    @State private var activationMessage: String?
    @State private var isSuccess = false
    @State private var isActivating = false
    @State private var showDeactivateConfirm = false

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Header
                headerView

                Divider()

                // Free Quota Banner or Pro Activated Banner
                if !appState.isProLicensed {
                    freeQuotaBanner
                } else {
                    proActivatedBanner
                }

                // Pricing Plans (3 Cards: Free, Pro Single, Pro Family)
                plansSection

                // License Key Activation / Management Card
                licenseManagementCard

                // Privacy & System Access Section
                privacySettingsCard
            }
            .padding(28)
        }
        .alert("Deactivate License?", isPresented: $showDeactivateConfirm) {
            Button("Deactivate", role: .destructive) {
                appState.deactivateLicense()
                activationMessage = "License deactivated. App returned to Free Tier."
                isSuccess = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deactivating will return this Mac to the Free Tier. You can reuse your license key on another Mac anytime.")
        }
    }

    // MARK: - Header
    private var headerView: some View {
        HStack(spacing: 16) {
            OtenceArcLogoView(size: 52, cornerRadius: 12)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Otence Arc Plans & Licensing")
                        .font(.title2.bold())

                    Text(appState.licenseStatus.plan.badgeLabel)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(appState.isProLicensed ? Color.green.opacity(0.18) : Color.gray.opacity(0.18))
                        )
                        .foregroundColor(appState.isProLicensed ? .green : .secondary)
                }

                Text("Fast, transparent Mac storage manager. Buy once, own forever.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            HStack(spacing: 10) {
                if !appState.isProLicensed {
                    Button(action: {
                        appState.showLicenseActivationModal = true
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "key.fill")
                            Text("Enter License Key")
                        }
                        .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                } else {
                    Button(action: {
                        openManagePlansWebsite()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "globe")
                            Text("Manage Plan Online")
                        }
                        .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }

                Button(action: {
                    appState.showOnboarding = true
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text("Welcome Guide")
                    }
                    .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
    }

    // MARK: - Free Quota Banner
    private var freeQuotaBanner: some View {
        let cleaned = appState.licenseStatus.freeCleanedBytes
        let maxQuota = appState.licenseStatus.maxFreeBytes
        let progress = min(1.0, Double(cleaned) / Double(maxQuota))
        let remaining = appState.licenseStatus.remainingFreeBytes

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(.accentColor)
                Text("Free Plan: 10 GB Free Cleanup Quota")
                    .font(.subheadline.bold())

                Spacer()

                Text("\(ByteFormatter.format(cleaned)) of \(ByteFormatter.format(maxQuota)) used (\(ByteFormatter.format(remaining)) left)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 8)
                    Capsule()
                        .fill(progress > 0.85 ? Color.orange : Color.accentColor)
                        .frame(width: max(8, geo.size.width * CGFloat(progress)), height: 8)
                }
            }
            .frame(height: 8)

            Text("Visual disk exploration and 1-click Trash Recovery are 100% free with no time limits. Upgrade to Pro for unlimited cleaning.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - Pro Activated Banner
    private var proActivatedBanner: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 24))
                    .foregroundColor(.green)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(appState.licenseStatus.plan.rawValue)
                        .font(.headline.bold())
                        .foregroundColor(.primary)

                    Text("VERIFIED")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.green.opacity(0.2)))
                        .foregroundColor(.green)
                }

                if let date = appState.licenseStatus.activationDate {
                    let formatted = DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .none)
                    Text("Activated on \(formatted) • Unlimited cleaning unlocked for \(appState.licenseStatus.plan.maxDevices) Mac(s)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text("Unlimited cleaning unlocked • Lifetime updates included")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            HStack(spacing: 10) {
                Button("Manage on Website...") {
                    openManagePlansWebsite()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Deactivate...") {
                    showDeactivateConfirm = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.green.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.green.opacity(0.25), lineWidth: 1)
        )
    }

    // MARK: - 3 Plan Cards
    private var plansSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose Your Plan")
                .font(.headline)

            HStack(alignment: .top, spacing: 16) {
                // Plan 1: Free (Forever)
                freePlanCard

                // Plan 2: Pro (Lifetime Single Mac)
                proSingleCard

                // Plan 3: Pro Family / Multi-Mac
                proFamilyCard
            }
        }
    }

    // MARK: - Plan 1: Free (Forever)
    private var freePlanCard: some View {
        let isCurrent = appState.licenseStatus.plan == .free

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Free (Forever)")
                    .font(.headline)
                    .foregroundColor(.primary)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("$0")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("free forever")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 9) {
                featureBullet(text: "Unlimited visual disk scanning", available: true)
                featureBullet(text: "10 GB free trash-safe cleanup", available: true)
                featureBullet(text: "Full Trash Recovery Vault", available: true)
                featureBullet(text: "Reversible 1-click restore", available: true)
                featureBullet(text: "Duplicate finder", available: false)
                featureBullet(text: "Developer cache cleaning", available: false)
            }

            Spacer(minLength: 12)

            HStack {
                Spacer()
                if isCurrent {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                        Text("Current Plan")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)
                    .padding(.vertical, 6)
                } else {
                    Text("Included")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.vertical, 6)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.12)))
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 330)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(NSColor.cardBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isCurrent ? Color.accentColor.opacity(0.4) : Color.gray.opacity(0.15), lineWidth: isCurrent ? 2 : 1)
        )
    }

    // MARK: - Plan 2: Pro (Lifetime Single Mac)
    private var proSingleCard: some View {
        let currentPlan = appState.licenseStatus.plan
        let isCurrent = currentPlan == .proSingle

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Pro (Single Mac)")
                    .font(.headline)
                    .foregroundColor(.primary)
                Spacer()
                Text("LAUNCH SPECIAL")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("$9.99")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(.accentColor)
                    Text("$14.99")
                        .font(.system(size: 14, weight: .regular, design: .rounded))
                        .strikethrough()
                        .foregroundColor(.secondary)
                    Text("one-time")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text("Lifetime license • Pay once, own forever")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 9) {
                featureBullet(text: "Unlimited trash-safe cleaning", available: true, highlight: true)
                featureBullet(text: "Duplicate finder & bulk remover", available: true)
                featureBullet(text: "App uninstaller & leftover sweep", available: true)
                featureBullet(text: "Developer caches (Xcode/Docker)", available: true)
                featureBullet(text: "Single Mac lifetime license", available: true)
                featureBullet(text: "Free lifetime updates", available: true)
            }

            Spacer(minLength: 12)

            if isCurrent {
                HStack {
                    Spacer()
                    Image(systemName: "checkmark")
                    Text("Active on this Mac")
                    Spacer()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.green)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.green.opacity(0.12)))
            } else if currentPlan == .proFamily {
                // Already has a higher tier
                HStack {
                    Spacer()
                    Text("Included in Family Plan")
                    Spacer()
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.1)))
            } else {
                // Free tier user wanting to buy Pro Single Mac
                Button(action: {
                    openStripeCheckout(plan: "proSingle")
                }) {
                    Text("Buy Pro ($9.99)")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 330)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.accentColor.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.accentColor.opacity(isCurrent ? 0.8 : 0.4), lineWidth: isCurrent ? 2.5 : 1.5)
        )
    }

    // MARK: - Plan 3: Pro Family / Multi-Mac (3 Macs)
    private var proFamilyCard: some View {
        let currentPlan = appState.licenseStatus.plan
        let isCurrent = currentPlan == .proFamily

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Pro Family (3 Macs)")
                    .font(.headline)
                    .foregroundColor(.primary)
                Spacer()
                Text("BEST VALUE")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.purple))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("$19.99")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(.purple)
                    Text("$24.99")
                        .font(.system(size: 14, weight: .regular, design: .rounded))
                        .strikethrough()
                        .foregroundColor(.secondary)
                    Text("one-time")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text("Up to 3 Macs • Share with family")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 9) {
                featureBullet(text: "Everything in Pro included", available: true, highlight: true)
                featureBullet(text: "Up to 3 Macs licensed", available: true, highlight: true)
                featureBullet(text: "Unlimited cleaning across all Macs", available: true)
                featureBullet(text: "Priority developer email support", available: true)
                featureBullet(text: "1-click transfer between Macs", available: true)
                featureBullet(text: "Free lifetime updates", available: true)
            }

            Spacer(minLength: 12)

            if isCurrent {
                HStack {
                    Spacer()
                    Image(systemName: "checkmark")
                    Text("Active (Family 3 Macs)")
                    Spacer()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.purple)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.purple.opacity(0.12)))
            } else if currentPlan == .proSingle {
                // User has Pro Single -> Provide Upgrade button!
                Button(action: {
                    openUpgradeToFamilyWebsite()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.circle.fill")
                        Text("Upgrade to Family ($10.00)")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.regular)
            } else {
                // Free user -> Buy Family
                Button(action: {
                    openStripeCheckout(plan: "proFamily")
                }) {
                    Text("Buy Family ($19.99)")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 330)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.purple.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.purple.opacity(isCurrent ? 0.8 : 0.4), lineWidth: isCurrent ? 2.5 : 1.5)
        )
    }

    // MARK: - License Management Card
    private var licenseManagementCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("License Key Activation")
                .font(.headline)

            if appState.isProLicensed {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Active License Key")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            if let key = appState.licenseStatus.key {
                                Text(maskedLicenseKey(key))
                                    .font(.system(.body, design: .monospaced).bold())
                            }
                        }

                        Spacer()

                        Button("Deactivate Mac...") {
                            showDeactivateConfirm = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Divider()

                    HStack(spacing: 16) {
                        HStack(spacing: 6) {
                            Image(systemName: "laptopcomputer")
                                .foregroundColor(.secondary)
                            Text("Machine:")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(HardwareIdentifier.machineFingerprint)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                        }

                        if let email = appState.licenseStatus.email {
                            HStack(spacing: 6) {
                                Image(systemName: "envelope.fill")
                                    .foregroundColor(.secondary)
                                Text(email)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }

                        Spacer()

                        Text("Device 1 of \(appState.licenseStatus.maxAllowedDevices) Active")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.accentColor)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.controlBackgroundColor)))
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Already purchased a license?")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Enter the license key received in your email receipt to activate on this Mac.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Button(action: {
                            appState.showLicenseActivationModal = true
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "key.fill")
                                Text("Enter License Key...")
                            }
                            .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                    }

                    Divider()

                    HStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundColor(.secondary)
                        Text("License keys are cryptographically signed and bound to your Mac's hardware fingerprint.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(NSColor.controlBackgroundColor)))
            }

            if let msg = activationMessage {
                HStack(spacing: 6) {
                    Image(systemName: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    Text(msg)
                }
                .font(.caption)
                .foregroundColor(isSuccess ? .green : .red)
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(NSColor.cardBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - Privacy & Safety Specifications Card (Industry Standard)
    private var privacySettingsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Safety Architecture & Privacy Guarantee")
                    .font(.headline)
                Spacer()
                Text("INDUSTRY STANDARD SAFE")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.green.opacity(0.16)))
                    .foregroundColor(.green)
            }

            VStack(alignment: .leading, spacing: 12) {
                // Safety Stopper
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "lock.shield.fill")
                        .font(.title3)
                        .foregroundColor(.blue)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("System File Protection")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Critical macOS files, running applications, keychains, and SSH keys are automatically protected.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Divider()

                // Privacy Guarantee
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "hand.raised.fill")
                        .font(.title3)
                        .foregroundColor(.green)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("On-Device Privacy")
                            .font(.system(size: 13, weight: .semibold))
                        Text("All scans run entirely on your Mac. No personal data or file contents ever leave your device.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Divider()

                // Recovery Vault
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .font(.title3)
                        .foregroundColor(.orange)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Trash Recovery & Rollback")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Files are sent to your Mac's Trash before removal so you can restore them anytime.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Divider()

                // Full Disk Access
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "internaldrive.fill")
                        .font(.title3)
                        .foregroundColor(.accentColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("macOS Full Disk Access")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Allows inspecting deep system caches and hidden APFS space across all connected drives.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button("Open Privacy Settings...") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(NSColor.cardBackgroundColor)))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - Helpers & URL Launchers
    private func featureBullet(text: String, available: Bool, highlight: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: available ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundColor(available ? (highlight ? .accentColor : .green) : .secondary.opacity(0.4))
                .font(.system(size: 12))

            Text(text)
                .font(.system(size: 12, weight: highlight ? .semibold : .regular))
                .foregroundColor(available ? .primary : .secondary.opacity(0.6))

            Spacer()
        }
    }

    private func maskedLicenseKey(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count >= 4 else { return key }
        return "\(parts[0])-\(parts[1])-••••-••••-\(parts.last!)"
    }

    private func openStripeCheckout(plan: String) {
        let url = AppEndpoints.checkoutUrl(plan: plan, machine: HardwareIdentifier.machineFingerprint)
        NSWorkspace.shared.open(url)
    }

    private func openUpgradeToFamilyWebsite() {
        let key = appState.licenseStatus.key ?? ""
        let url = AppEndpoints.upgradeUrl(from: "proSingle", key: key)
        NSWorkspace.shared.open(url)
    }

    private func openManagePlansWebsite() {
        let key = appState.licenseStatus.key ?? ""
        let email = appState.licenseStatus.email ?? ""
        let url = AppEndpoints.manageUrl(email: email, key: key)
        NSWorkspace.shared.open(url)
    }
}
