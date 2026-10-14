import SwiftUI
import DiskManagerCore

public struct MainContentView: View {
    @StateObject private var appState = AppState()

    public var body: some View {
        NavigationSplitView {
            SidebarView(appState: appState)
                .frame(minWidth: 230, idealWidth: 250, maxWidth: 300)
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
                case .settings:
                    SettingsLicensingView(appState: appState)
                }
            }
            .frame(minWidth: 650, minHeight: 550)
        }
        .sheet(isPresented: $appState.showCleanSuccessModal) {
            cleanSuccessModal
        }
        .task {
            // Run initial quick background scan for Smart Cleaner on launch
            await appState.scanSmartClean()
        }
    }

    private var cleanSuccessModal: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 52))
                .foregroundColor(.green)

            Text("Cleanup Complete!")
                .font(.title2.bold())

            if let result = appState.lastCleanResult {
                VStack(spacing: 6) {
                    Text("Reclaimed \(result.formattedBytesFreed)")
                        .font(.headline)
                        .foregroundColor(.accentColor)
                    Text("Moved \(result.successfulCount) items safely to your macOS Trash.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }

            Button("Done") {
                appState.showCleanSuccessModal = false
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
        .frame(width: 360)
    }
}
