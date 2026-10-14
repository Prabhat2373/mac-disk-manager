import SwiftUI
import DiskManagerCore

public struct MainContentView: View {
    @StateObject private var appState = AppState()

    public var body: some View {
        NavigationSplitView {
            SidebarView(appState: appState)
                .frame(minWidth: 240, idealWidth: 260, maxWidth: 300)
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
            .frame(minWidth: 680, minHeight: 560)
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
        .task {
            await appState.scanSmartClean()
        }
    }

    private var cleanSuccessModal: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54))
                .foregroundColor(.green)

            Text("Cleanup Successfully Finished!")
                .font(.title2.bold())

            if let result = appState.lastCleanResult {
                VStack(spacing: 8) {
                    Text("Reclaimed \(result.formattedBytesFreed)")
                        .font(.title3.bold())
                        .foregroundColor(.accentColor)

                    Text("Moved \(result.successfulCount) items safely to macOS Trash.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    if result.protectedSkippedCount > 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "shield.fill")
                                .foregroundColor(.blue)
                            Text("Safeguarded \(result.protectedSkippedCount) system files from modification.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.top, 4)
                    }
                }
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
        .frame(width: 400)
    }
}
