import SwiftUI
import DiskManagerCore

public struct OnboardingView: View {
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var currentStep: Int = 0
    @State private var licenseKeyInput: String = ""
    @State private var emailInput: String = ""
    @State private var activationError: String?
    @State private var isActivating: Bool = false
    @State private var activationSuccess: Bool = false

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        ZStack {
            // Elegant Apple macOS blurred background
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Top Progress indicator
                HStack(spacing: 6) {
                    Circle()
                        .fill(currentStep == 0 ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                    Circle()
                        .fill(currentStep == 1 ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
                .padding(.top, 24)

                if currentStep == 0 {
                    welcomeStepView
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                } else {
                    activationStepView
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
        }
        .frame(width: 600, height: 560)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: currentStep)
    }

    // MARK: - Step 1: Welcome & Features
    private var welcomeStepView: some View {
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                OtenceArcLogoView(size: 84)
                    .padding(.top, 8)

                Text("Welcome to Otence Arc")
                    .font(.system(size: 26, weight: .bold, design: .rounded))

                Text("The ultra-fast, professional disk space analyzer, safe cleaner & data rescue studio built exclusively for macOS.")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            // Highlights
            VStack(spacing: 16) {
                featureRow(
                    icon: "chart.pie.fill",
                    color: .blue,
                    title: "Visual Storage Map",
                    description: "See what's taking up space on your Mac with an interactive, drill-down visual chart."
                )

                featureRow(
                    icon: "sparkles",
                    color: .orange,
                    title: "Smart Cleanup & Uninstaller",
                    description: "Free up gigabytes by clearing unnecessary caches, duplicate files, and leftover app data."
                )

                featureRow(
                    icon: "wrench.and.screwdriver.fill",
                    color: .teal,
                    title: "File Rescue & Repair",
                    description: "Fix unplayable videos and broken photos, or recover lost files from previous restore points."
                )
            }
            .padding(.horizontal, 36)

            Spacer()

            // Footer Actions
            HStack(spacing: 14) {
                Button(action: {
                    markCompleted()
                    dismiss()
                }) {
                    Text("Get Started (Free Tier)")
                        .font(.system(size: 13, weight: .medium))
                        .frame(minWidth: 150)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                .keyboardShortcut(.cancelAction)

                Button(action: {
                    withAnimation {
                        currentStep = 1
                    }
                }) {
                    HStack(spacing: 6) {
                        Text("I Have a License Key")
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(minWidth: 170)
                    .padding(.vertical, 8)
                    .background(Color.accentColor)
                    .cornerRadius(8)
                    .shadow(color: Color.accentColor.opacity(0.3), radius: 4, y: 2)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.bottom, 28)
        }
    }

    // MARK: - Step 2: License Activation & Machine Binding
    private var activationStepView: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.system(size: 34))
                    .foregroundColor(.accentColor)
                    .padding(.top, 10)

                Text("Activate Otence Arc Pro")
                    .font(.system(size: 22, weight: .bold))

                Text("Enter the license key sent to your email after completing checkout.")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Account Email (Optional)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)

                    TextField("your.email@example.com", text: $emailInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("License Key")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)

                    TextField("SWP-PRO1-XXXX-XXXX-XXXX", text: $licenseKeyInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                }

                // Machine fingerprint badge
                HStack(spacing: 8) {
                    Image(systemName: "laptopcomputer")
                        .foregroundColor(.secondary)
                    Text("This Mac:")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    Text(HardwareIdentifier.machineFingerprint)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)
                    Spacer()
                    Text("Single or 3-Mac Family")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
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

                if activationSuccess {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("License successfully activated & bound to this Mac!")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.green)
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxWidth: 420)

            // Purchase Plans Callout
            VStack(spacing: 4) {
                Text("Don't have a license key yet?")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)

                HStack(spacing: 12) {
                    Link(destination: AppEndpoints.pricingUrl) {
                        Text("Buy Pro Single Mac ($9.99)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.accentColor)
                    }

                    Text("•")
                        .foregroundColor(.secondary.opacity(0.5))

                    Link(destination: AppEndpoints.pricingUrl) {
                        Text("Buy Pro Family 3 Macs ($19.99)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.accentColor)
                    }
                }
            }
            .padding(.top, 4)

            Spacer()

            // Footer
            HStack(spacing: 14) {
                Button(action: {
                    withAnimation {
                        currentStep = 0
                    }
                }) {
                    Text("Back")
                        .font(.system(size: 13))
                        .frame(minWidth: 80)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)

                Spacer()

                Button(action: {
                    performActivation()
                }) {
                    if isActivating {
                        ProgressView()
                            .scaleEffect(0.7)
                            .frame(minWidth: 140)
                    } else {
                        Text("Activate Mac")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(minWidth: 140)
                            .padding(.vertical, 8)
                            .background(Color.accentColor)
                            .cornerRadius(8)
                    }
                }
                .buttonStyle(.plain)
                .disabled(licenseKeyInput.trimmingCharacters(in: .whitespaces).isEmpty || isActivating)
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 28)
        }
    }

    private func featureRow(icon: String, color: Color, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(color.opacity(0.12))
                    .frame(width: 36, height: 36)

                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(color)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Text(description)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineSpacing(1.5)
            }
            Spacer()
        }
    }

    private func performActivation() {
        activationError = nil
        isActivating = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let result = appState.activateLicense(
                key: licenseKeyInput,
                email: emailInput.isEmpty ? nil : emailInput
            )
            isActivating = false

            if result.success {
                activationSuccess = true
                markCompleted()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    dismiss()
                }
            } else {
                activationError = result.message
            }
        }
    }

    private func markCompleted() {
        UserDefaults.standard.set(true, forKey: "com.disksweep.hasCompletedOnboarding")
    }
}
