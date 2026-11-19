import SwiftUI
import DiskManagerCore

public struct AppUninstallerView: View {
    @ObservedObject var appState: AppState
    @State private var searchText = ""

    public var filteredApps: [InstalledApp] {
        if searchText.isEmpty {
            return appState.installedApps
        } else {
            return appState.installedApps.filter {
                $0.name.localizedCaseInsensitiveContains(searchText) ||
                ($0.bundleIdentifier?.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()

            if appState.isScanningApps {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.3)
                    Text("Scanning Applications & Residual Data...")
                        .font(.headline)
                    Text("Locating linked caches, preferences, and Application Support folders.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.installedApps.isEmpty {
                emptyAppsView
            } else {
                HSplitView {
                    // Left: Applications List
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                                .font(.system(size: 12))
                            TextField("Search applications...", text: $searchText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 13))
                            if !searchText.isEmpty {
                                Button(action: { searchText = "" }) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.secondary)
                                        .font(.system(size: 12))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.gray.opacity(0.1)))
                        .padding(10)
                        .background(Color(NSColor.controlBackgroundColor))

                        Divider()

                        List(filteredApps, selection: $appState.selectedAppForDetail) { app in
                            HStack(spacing: 11) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(LinearGradient(colors: [Color.blue.opacity(0.2), Color.purple.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 32, height: 32)
                                    Image(systemName: "app.fill")
                                        .font(.system(size: 16))
                                        .foregroundColor(.accentColor)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.name)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(.primary)
                                    Text(app.bundleIdentifier ?? "No Bundle ID")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(app.formattedTotalSize)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                    if !app.residualFiles.isEmpty {
                                        Text("+\(app.formattedResidualSize) data")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundColor(.orange)
                                    }
                                }
                            }
                            .padding(.vertical, 3)
                            .tag(app)
                        }
                        .listStyle(.inset)
                    }
                    .frame(minWidth: 320, maxWidth: 420)

                    // Right: Selected App Residuals & Action
                    if let selected = appState.selectedAppForDetail {
                        appDetailView(app: selected)
                    } else {
                        VStack {
                            Text("Select an application to view residual data")
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 14) {
            AppleSidebarBadge(
                systemName: "trash.fill",
                gradient: [Color(red: 0.95, green: 0.35, blue: 0.35), Color(red: 0.85, green: 0.15, blue: 0.25)],
                size: 32,
                cornerRadius: 8
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("App Uninstaller")
                        .font(.title2.bold())
                }
                Text("Uninstall apps completely along with their hidden caches and leftover files.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button(action: {
                Task {
                    await appState.scanApps()
                }
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                    Text("Scan Apps")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func appDetailView(app: InstalledApp) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Header Info Card
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [Color.blue.opacity(0.15), Color.purple.opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 54, height: 54)
                    Image(systemName: "app.fill")
                        .font(.system(size: 28))
                        .foregroundColor(.accentColor)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(app.name)
                            .font(.title3.bold())
                        if let ver = app.version {
                            Text("v\(ver)")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.gray.opacity(0.12)))
                        }
                    }
                    Text(app.appURL.path)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button(action: {
                    appState.requestAppUninstallConfirmation(app)
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                        Text("Uninstall Completely")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
            }
            .padding(18)
            .appleCardStyle(cornerRadius: 12)
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            // Residual breakdown list
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Storage Locations & Hidden Residuals")
                            .font(.headline)
                        Spacer()
                        Text("Total: \(app.formattedTotalSize)")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 14)

                    // Binary item
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.blue.opacity(0.12))
                                .frame(width: 32, height: 32)
                            Image(systemName: "app.dashed")
                                .foregroundColor(.blue)
                                .font(.system(size: 15))
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Application Bundle (.app)")
                                .font(.system(size: 13, weight: .semibold))
                            Text(app.appURL.path)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(ByteFormatter.format(app.binarySize))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .padding(12)
                    .appleCardStyle(cornerRadius: 10)

                    if app.residualFiles.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("No residual clutter found for this app.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 8)
                    } else {
                        ForEach(app.residualFiles) { residual in
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.orange.opacity(0.12))
                                        .frame(width: 32, height: 32)
                                    Image(systemName: "folder.fill")
                                        .foregroundColor(.orange)
                                        .font(.system(size: 14))
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(residual.locationDescription)
                                            .font(.system(size: 13, weight: .medium))
                                        Text("(\(residual.name))")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Text(residual.path)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text(residual.formattedSize)
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                            }
                            .padding(12)
                            .appleCardStyle(cornerRadius: 10)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    private var emptyAppsView: some View {
        VStack(spacing: 18) {
            AppleSidebarBadge(
                systemName: "trash.circle.fill",
                gradient: [Color(red: 0.95, green: 0.35, blue: 0.35), Color(red: 0.85, green: 0.15, blue: 0.25)],
                size: 56,
                cornerRadius: 14
            )

            Text("Find Apps & Hidden Leftovers")
                .font(.title2.bold())

            Text("Scan your Mac's /Applications to inspect exact footprints, caches, preferences, and residual files.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)

            Button("Scan Installed Apps") {
                Task {
                    await appState.scanApps()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
