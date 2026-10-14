import SwiftUI
import DiskManagerCore

public struct AppUninstallerView: View {
    @ObservedObject var appState: AppState
    @State private var searchText = ""
    @State private var showingUninstallConfirm = false
    @State private var appToUninstall: InstalledApp?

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
                        HStack {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(.secondary)
                            TextField("Search applications...", text: $searchText)
                                .textFieldStyle(.plain)
                        }
                        .padding(10)
                        .background(Color(NSColor.controlBackgroundColor))

                        Divider()

                        List(filteredApps, selection: $appState.selectedAppForDetail) { app in
                            HStack(spacing: 12) {
                                Image(systemName: "app.dashed")
                                    .font(.title2)
                                    .foregroundColor(.accentColor)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.name)
                                        .font(.system(size: 13, weight: .medium))
                                    Text(app.bundleIdentifier ?? "No Bundle ID")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(app.formattedTotalSize)
                                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    if !app.residualFiles.isEmpty {
                                        Text("+\(app.formattedResidualSize) data")
                                            .font(.caption2)
                                            .foregroundColor(.orange)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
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
        .confirmationDialog(
            "Uninstall \(appToUninstall?.name ?? "Application")?",
            isPresented: $showingUninstallConfirm,
            titleVisibility: .visible
        ) {
            if let target = appToUninstall {
                Button("Move App & Residuals to Trash (\(target.formattedTotalSize))", role: .destructive) {
                    Task {
                        await appState.uninstallApp(target)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will move the application and all its configuration, caches, and Application Support files into your macOS Trash.")
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("App Uninstaller & Residual Hunter")
                    .font(.title2.bold())
                Text("Delete apps completely without leaving hidden plists or gigabytes of caches.")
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
        .padding(20)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func appDetailView(app: InstalledApp) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Header Info Card
            HStack(spacing: 16) {
                Image(systemName: "app.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(app.name)
                            .font(.title3.bold())
                        if let ver = app.version {
                            Text("v\(ver)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    Text(app.appURL.path)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button(action: {
                    appToUninstall = app
                    showingUninstallConfirm = true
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
            .padding(20)
            .background(Color(NSColor.controlBackgroundColor).opacity(0.6))

            Divider()

            // Residual breakdown list
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Found Storage Locations")
                        .font(.headline)
                        .padding(.top, 16)

                    // Binary item
                    HStack {
                        Image(systemName: "app.dashed")
                            .foregroundColor(.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Application Bundle (.app)")
                                .font(.system(size: 13, weight: .medium))
                            Text(app.appURL.path)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(ByteFormatter.format(app.binarySize))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.08)))

                    if app.residualFiles.isEmpty {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("No residual clutter found for this app.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 8)
                    } else {
                        ForEach(app.residualFiles) { residual in
                            HStack {
                                Image(systemName: "folder")
                                    .foregroundColor(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack {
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
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.08)))
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    private var emptyAppsView: some View {
        VStack(spacing: 16) {
            Image(systemName: "trash.circle")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            Text("Find Apps & Hidden Leftovers")
                .font(.title3.bold())
            Text("Scan your Mac's /Applications to see exact footprints and residual files.")
                .font(.subheadline)
                .foregroundColor(.secondary)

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
