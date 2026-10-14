import SwiftUI
import DiskManagerCore

public struct SettingsLicensingView: View {
    @ObservedObject var appState: AppState
    @State private var inputKey = ""
    @State private var activationMessage: String?
    @State private var isSuccess = false

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                HStack(spacing: 16) {
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.accentColor)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("DiskSweep Pro")
                            .font(.title.bold())
                        Text("Lightweight, fast, and transparent Mac storage manager.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    if appState.isProLicensed {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundColor(.green)
                            Text("PRO ACTIVATED")
                                .font(.caption.bold())
                                .foregroundColor(.green)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.green.opacity(0.15)))
                    }
                }

                Divider()

                // Pricing & Value Proposition Comparison Card
                VStack(alignment: .leading, spacing: 14) {
                    Text("Why DiskSweep? (The Anti-Subscription Model)")
                        .font(.headline)

                    HStack(spacing: 16) {
                        // Competitor Card
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Typical Cleaners (CleanMyMac)")
                                .font(.subheadline.bold())
                                .foregroundColor(.secondary)
                            Text("$39.95 / year")
                                .font(.title3.bold())
                                .foregroundColor(.red.opacity(0.8))
                            Text("• Expensive recurring subscription\n• 250MB+ app bloat\n• Background daemons consuming RAM\n• Unwanted antivirus upsells")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.08)))

                        // DiskSweep Card
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("DiskSweep Pro")
                                    .font(.subheadline.bold())
                                    .foregroundColor(.accentColor)
                                Spacer()
                                Text("POPULAR")
                                    .font(.system(size: 9, weight: .bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor))
                                    .foregroundColor(.white)
                            }
                            Text("$14.99 one-time")
                                .font(.title3.bold())
                                .foregroundColor(.green)
                            Text("• Buy once, own forever\n• Native Swift 6 (< 20MB)\n• Reversible Trash deletion\n• Zero background battery drain")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(Color.accentColor.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.accentColor.opacity(0.3), lineWidth: 1.5)
                        )
                    }
                }

                // License Key Activation Section
                VStack(alignment: .leading, spacing: 12) {
                    Text("License Activation")
                        .font(.headline)

                    HStack {
                        TextField("Enter license key (e.g. DSK-XXXX-XXXX)", text: $inputKey)
                            .textFieldStyle(.roundedBorder)

                        Button("Activate Pro") {
                            activateLicense()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(inputKey.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if let msg = activationMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundColor(isSuccess ? .green : .red)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(NSColor.cardBackgroundColor)))

                // System Permissions Status
                VStack(alignment: .leading, spacing: 12) {
                    Text("Privacy & Disk Access")
                        .font(.headline)

                    HStack {
                        Image(systemName: "lock.shield")
                            .font(.title2)
                            .foregroundColor(.blue)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Full Disk Access")
                                .font(.subheadline.bold())
                            Text("Allows DiskSweep to scan system caches and application leftovers outside your user home folder.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Button("Open Privacy Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(NSColor.cardBackgroundColor)))
            }
            .padding(24)
        }
    }

    private func activateLicense() {
        let trimmed = inputKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 8 {
            appState.isProLicensed = true
            appState.licenseKey = trimmed
            isSuccess = true
            activationMessage = "✓ Pro license successfully activated! Thank you for supporting indie software."
        } else {
            isSuccess = false
            activationMessage = "Please enter a valid license key."
        }
    }
}
