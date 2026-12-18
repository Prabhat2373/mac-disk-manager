import SwiftUI
import DiskManagerCore
import AppKit

public struct SettingsLicensingView: View {
    @ObservedObject var appState: AppState
    @State private var showDeactivateConfirm = false
    @State private var deactivated = false

    public var body: some View {
        ScrollView {
            LicensingOverview(
                status: appState.licenseStatus,
                deactivated: deactivated,
                onActivate: { appState.showLicenseActivationModal = true },
                onDeactivate: { showDeactivateConfirm = true },
                onWelcome: { appState.showOnboarding = true },
                onPrivacySettings: openPrivacySettings
            )
            .padding(24)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .background(Color.appWindowBackground)
        .onChange(of: appState.isProLicensed) { isPro in
            if isPro { deactivated = false }
        }
        .alert("Deactivate this Mac?", isPresented: $showDeactivateConfirm) {
            Button("Deactivate", role: .destructive) {
                appState.deactivateLicense()
                deactivated = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This Mac will return to the Free plan. Keep your license key if you want to activate it again.")
        }
    }

    private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
