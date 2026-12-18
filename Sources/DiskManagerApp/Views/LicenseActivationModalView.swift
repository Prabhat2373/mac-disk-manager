import SwiftUI
import DiskManagerCore
import AppKit

public struct LicenseActivationModalView: View {
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var emailInput: String = ""
    @State private var licenseKeyInput: String = ""
    @State private var isActivating: Bool = false
    @State private var activationError: String?
    @State private var activationSuccess: Bool = false
    @State private var successPlan: LicensePlan?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case email, licenseKey
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header with Apple Gradient Badge
            VStack(spacing: 12) {
                HStack {
                    Spacer()
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundColor(.secondary.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
                .padding([.top, .trailing], 16)

                OtenceArcLogoView(size: 58)

                Text("Activate Otence Arc License")
                    .font(.system(size: 20, weight: .bold))

                Text("Enter your license key to activate Pro on this Mac.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            .padding(.bottom, 20)

            Divider()

            // Input Form
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Account Email (Optional)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)

                    TextField("your.email@example.com", text: $emailInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13))
                        .focused($focusedField, equals: .email)
                        .accessibilityLabel("Account Email (Optional)")
                        .onSubmit { focusedField = .licenseKey }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("License Key")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.secondary)

                    TextField("SWP-PRO1-XXXX-XXXX-XXXX", text: $licenseKeyInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .focused($focusedField, equals: .licenseKey)
                        .accessibilityLabel("License Key")
                }

                // Machine fingerprint badge
                HStack(spacing: 8) {
                    Image(systemName: "laptopcomputer")
                        .foregroundColor(.secondary)
                    Text("Machine Binding:")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    Text(HardwareIdentifier.machineFingerprint)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.secondary.opacity(0.08))
                .cornerRadius(6)

                if let error = activationError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                    }
                    .padding(.top, 2)
                }

                if activationSuccess, let plan = successPlan {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("Successfully activated \(plan.rawValue) on this Mac!")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.green)
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 20)

            Divider()

            // Footer
            HStack(spacing: 12) {
                Spacer()

                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)

                Button(action: {
                    performActivation()
                }) {
                    if isActivating {
                        ProgressView()
                            .scaleEffect(0.6)
                            .frame(minWidth: 100)
                    } else {
                        Text("Activate Mac")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(minWidth: 100)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(licenseKeyInput.trimmingCharacters(in: .whitespaces).isEmpty || isActivating)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .frame(width: 480)
        .background(Color(NSColor.windowBackgroundColor))
        .defaultFocus($focusedField, .email)
    }

    private func performActivation() {
        activationError = nil
        isActivating = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            let result = appState.activateLicense(
                key: licenseKeyInput,
                email: emailInput.isEmpty ? nil : emailInput
            )
            isActivating = false

            if result.success {
                activationSuccess = true
                successPlan = appState.licenseStatus.plan
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    dismiss()
                }
            } else {
                activationError = result.message
            }
        }
    }
}
