import SwiftUI
import DiskManagerCore
import QuickLook

public struct MainContentView: View {
    @StateObject private var appState = AppState()

    public var body: some View {
        NavigationSplitView {
            SidebarView(appState: appState)
                .frame(minWidth: 200, idealWidth: 230, maxWidth: 280)
        } detail: {
            Group {
                switch appState.currentTab {
                case .explorer:
                    SunburstCanvasView(appState: appState)
                case .cleaner:
                    SmartCleanerView(appState: appState)
                case .uninstaller:
                    AppUninstallerView(appState: appState)
                case .developer:
                    DeveloperToolsView(appState: appState)
                case .duplicates:
                    DuplicateFinderView(appState: appState)
                case .recovery:
                    RecoveryVaultView(appState: appState)
                case .settings:
                    SettingsLicensingView(appState: appState)
                }
            }
            .frame(minWidth: 540, minHeight: 460)
        }
        // Pre-Delete Confirmation Modal Sheet
        .sheet(item: $appState.activeConfirmation) { context in
            PreDeleteConfirmationSheet(
                title: context.title,
                subtitle: context.subtitle,
                candidates: context.candidates,
                onConfirm: {
                    let action = context.onConfirmAction
                    appState.activeConfirmation = nil
                    Task {
                        await action()
                    }
                },
                onCancel: {
                    appState.activeConfirmation = nil
                }
            )
        }
        // Success Modal Sheet
        .sheet(isPresented: $appState.showCleanSuccessModal) {
            cleanSuccessModal
        }
        // Upgrade Quota Sheet
        .sheet(isPresented: $appState.showUpgradeModal) {
            upgradeQuotaSheet
        }
        // Hidden Space & APFS Snapshot Inspector Sheet
        .sheet(isPresented: $appState.showHiddenSpaceSheet) {
            HiddenSpaceInspectorSheet(appState: appState)
        }
        // Apple-style Onboarding & Activation Sheet
        .sheet(isPresented: $appState.showOnboarding) {
            OnboardingView(appState: appState)
        }
        // Dedicated License Key Activation Modal
        .sheet(isPresented: $appState.showLicenseActivationModal) {
            LicenseActivationModalView(appState: appState)
        }
        // Safety Stopper Alert Dialog
        .alert("Safety Stopper Active", isPresented: $appState.showSafetyAlert) {
            Button("Understood", role: .cancel) {
                appState.showSafetyAlert = false
            }
        } message: {
            Text(appState.safetyAlertMessage ?? "This item is protected by system integrity safeguards.")
        }
        // Native macOS QuickLook Preview (Space key file preview)
        .quickLookPreview($appState.quickLookURL)
        .task {
            await appState.scanSmartClean()
        }
    }

    private var cleanSuccessModal: some View {
        VStack(spacing: 20) {
            AppleSidebarBadge(
                systemName: "checkmark",
                gradient: [Color(red: 0.2, green: 0.82, blue: 0.48), Color(red: 0.1, green: 0.65, blue: 0.35)],
                size: 54,
                cornerRadius: 14
            )

            Text("Cleanup Results")
                .font(.title2.bold())

            if let result = appState.lastCleanResult {
                VStack(spacing: 10) {
                    Text("Moved to Trash · \(result.formattedBytesFreed)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.accentColor)

                    Text("Moved \(result.successfulCount) items safely to macOS Trash.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    if result.protectedSkippedCount > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "shield.fill")
                                .foregroundColor(.blue)
                                .font(.system(size: 12))
                            Text("Safeguarded \(result.protectedSkippedCount) system files from modification.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(16)
                .appleCardStyle(cornerRadius: 12)
            }

            HStack(spacing: 12) {
                Button("View in Recovery Vault") {
                    appState.showCleanSuccessModal = false
                    appState.currentTab = .recovery
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button("Done") {
                    appState.showCleanSuccessModal = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(.top, 8)
        }
        .padding(32)
        .frame(width: 440)
    }

    private var upgradeQuotaSheet: some View {
        VStack(spacing: 20) {
            AppleSidebarBadge(
                systemName: "sparkles",
                gradient: [Color.purple, Color.indigo],
                size: 54,
                cornerRadius: 14
            )

            Text("Free Cleanup Limit Reached")
                .font(.title2.bold())

            Text(appState.quotaExceededMessage ?? "Your free cleanup allowance is used up. Storage scanning and Trash recovery remain available.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)

            Label("Activate a Pro license to remove the cleanup allowance.", systemImage: "key")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button("Not Now") {
                    appState.showUpgradeModal = false
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button("View Licensing") {
                    appState.showUpgradeModal = false
                    appState.currentTab = .settings
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding(32)
        .frame(width: 440)
    }
}
