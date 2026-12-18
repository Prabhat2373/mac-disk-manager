import SwiftUI
import DiskManagerCore
import AppKit

/// An account-first overview. This view has no web navigation or purchasing side effects.
struct LicensingOverview: View {
    let status: LicenseStatus
    let deactivated: Bool
    let onActivate: () -> Void
    let onDeactivate: () -> Void
    let onWelcome: () -> Void
    let onPrivacySettings: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private let panelRadius: CGFloat = 12
    private var inkAccent: Color { colorScheme == .dark ? Color(red: 0.42, green: 0.84, blue: 0.68) : Color(red: 0.05, green: 0.43, blue: 0.30) }
    private var isPro: Bool { status.plan.isPro }

    private var planName: String {
        switch status.plan {
        case .free: "Free"
        case .proSingle: "Pro"
        case .proFamily: "Pro Family"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            header
            licensePanel
            comparison
            privacy
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Licensing")
                    .font(.system(size: 25, weight: .semibold))
                    .tracking(-0.6)
                    .accessibilityAddTraits(.isHeader)
                Text("Manage your license on this Mac.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(action: onWelcome) {
                Label("Welcome Guide", systemImage: "book")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private var licensePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Current plan")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(planName)
                            .font(.system(size: 32, weight: .semibold))
                            .tracking(-1)
                            .accessibilityAddTraits(.isHeader)
                        Text(isPro ? "Unlimited cleanup on this Mac" : "Storage scanning and recovery, with a cleanup allowance")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    OtenceArcLogoView(size: 56)
                        .accessibilityHidden(true)
                }

                if isPro {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                        Text("Active on this Mac")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(inkAccent)
                } else {
                    quota
                    if deactivated {
                        Label("License deactivated. Free plan is active.", systemImage: "checkmark.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(inkAccent.opacity(colorScheme == .dark ? 0.045 : 0.035))

            Divider()

            if isPro {
                VStack(spacing: 0) {
                    if let key = status.key, !key.isEmpty {
                        detailRow("License key", maskedKey(key), monospaced: true)
                        Divider().padding(.leading, 20)
                    }
                    if let email = status.email, !email.isEmpty {
                        detailRow("Account email", email)
                        Divider().padding(.leading, 20)
                    }
                    detailRow("This Mac", status.machineFingerprint, monospaced: true)
                    Divider().padding(.leading, 20)
                    detailRow("Devices allowed", status.maxAllowedDevices == 1 ? "1 Mac" : "Up to \(status.maxAllowedDevices) Macs")
                    if let date = status.activationDate {
                        Divider().padding(.leading, 20)
                        detailRow("Activated", date.formatted(date: .abbreviated, time: .omitted))
                    }
                    Divider()
                    HStack(alignment: .center, spacing: 12) {
                        Text("Deactivate to return this Mac to the Free plan.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button("Deactivate this Mac…", action: onDeactivate)
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                    }
                    .padding(16)
                    .padding(.horizontal, 4)
                }
            } else {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Have a license key?")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Enter your key to unlock Pro on this Mac.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Button(action: onActivate) {
                        Label("Enter License Key", systemImage: "key")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .padding(20)
            }
        }
        .background(Color.appCardBackground, in: RoundedRectangle(cornerRadius: panelRadius))
        .clipShape(RoundedRectangle(cornerRadius: panelRadius))
        .overlay(RoundedRectangle(cornerRadius: panelRadius).strokeBorder(Color.appHairlineSeparator, lineWidth: 1))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: status.plan)
    }

    private var quota: some View {
        let limit = max(1, status.maxFreeBytes)
        let used = min(limit, max(0, status.freeCleanedBytes))
        let remaining = max(0, status.remainingFreeBytes)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(ByteFormatter.format(remaining)) remaining")
                    .font(.system(size: 17, weight: .semibold))
                    .monospacedDigit()
                Spacer(minLength: 8)
                Text("\(ByteFormatter.format(used)) of \(ByteFormatter.format(limit)) used")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.10))
                    Capsule()
                        .fill(status.isQuotaExceeded ? Color.orange : inkAccent)
                        .frame(width: geometry.size.width * CGFloat(Double(used) / Double(limit)))
                }
            }
            .frame(height: 6)
            .accessibilityLabel("Free cleanup allowance used")
            .accessibilityValue("\(ByteFormatter.format(used)) of \(ByteFormatter.format(limit))")
            if status.isQuotaExceeded {
                Text("Your cleanup allowance is used up. Storage scanning and recovery remain available.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func detailRow(_ label: String, _ value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 120, alignment: .leading)
            Text(value)
                .font(.system(size: 13, weight: .medium, design: monospaced ? .monospaced : .default))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Compare plans")
                .font(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    Text("Included features")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    planHeading(.free, "Free")
                    planHeading(.proSingle, "Pro")
                    planHeading(.proFamily, "Family")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                Divider()
                featureRow("Cleanup allowance¹", values: [ByteFormatter.format(status.maxFreeBytes), "Unlimited", "Unlimited"])
                Divider().padding(.horizontal, 14)
                featureRow("Licensed Macs", values: ["—", "1 Mac", "3 Macs"])
            }
            .background(Color.appCardBackground, in: RoundedRectangle(cornerRadius: panelRadius))
            .overlay(RoundedRectangle(cornerRadius: panelRadius).strokeBorder(Color.appHairlineSeparator, lineWidth: 1))

            Text("¹ Applies to Smart Cleaner and Storage Explorer cleanup. All plans include storage scanning, Trash recovery, duplicate finding, app uninstalling and developer tools.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 2)
        }
    }

    private let columnWidth: CGFloat = 82

    private func planHeading(_ plan: LicensePlan, _ title: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            if plan == status.plan {
                Text("Current")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(inkAccent)
            } else {
                Color.clear.frame(height: 13).accessibilityHidden(true)
            }
        }
        .frame(width: columnWidth)
        .accessibilityElement(children: .combine)
    }

    private func featureRow(_ title: String, values: [String]) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(values.indices, id: \.self) { index in
                Text(values[index])
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(values[index] == "—" ? .secondary : .primary)
                    .frame(width: columnWidth)
            }
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). Free: \(values[0] == "—" ? "Not applicable" : values[0]). Pro: \(values[1]). Family: \(values[2]).")
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Privacy & safety")
                .font(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                privacyRow("System file protection", description: "Protected system files and sensitive folders are excluded from cleanup.", icon: "lock.shield")
                Divider().padding(.leading, 52)
                privacyRow("On-device scanning", description: "Storage scans and file analysis run locally on your Mac.", icon: "internaldrive")
                Divider().padding(.leading, 52)
                privacyRow("Trash recovery", description: "Eligible cleaned files go to Trash so you can restore them.", icon: "arrow.uturn.backward")
                Divider().padding(.leading, 52)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        privacyRowContent("Full Disk Access", description: "Allows Otence Arc to inspect restricted storage locations.", icon: "folder.badge.gearshape")
                        Spacer(minLength: 4)
                        privacyButton
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        privacyRowContent("Full Disk Access", description: "Allows Otence Arc to inspect restricted storage locations.", icon: "folder.badge.gearshape")
                        privacyButton.padding(.leading, 36)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .background(Color.appCardBackground, in: RoundedRectangle(cornerRadius: panelRadius))
            .overlay(RoundedRectangle(cornerRadius: panelRadius).strokeBorder(Color.appHairlineSeparator, lineWidth: 1))
        }
    }

    private var privacyButton: some View {
        Button("Open Privacy Settings…", action: onPrivacySettings)
            .buttonStyle(.bordered)
            .controlSize(.regular)
    }

    private func privacyRow(_ title: String, description: String, icon: String) -> some View {
        privacyRowContent(title, description: description, icon: icon)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func privacyRowContent(_ title: String, description: String, icon: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(description)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func maskedKey(_ key: String) -> String {
        let parts = key.split(separator: "-")
        guard parts.count == 5, let last = parts.last else { return "••••••••" }
        return "\(parts[0])-\(parts[1])-••••-••••-\(last)"
    }
}
