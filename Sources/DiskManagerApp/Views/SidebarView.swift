import SwiftUI
import DiskManagerCore

public struct SidebarView: View {
    @ObservedObject var appState: AppState

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Branding Header
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.accentColor.gradient)
                        .frame(width: 32, height: 32)
                    Image(systemName: "internaldrive.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("DiskSweep")
                        .font(.headline.bold())
                    Text("Storage & Recovery Manager")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)

            // Disk Usage Mini Widget
            diskUsageCard
                .padding(.horizontal, 12)
                .padding(.bottom, 16)

            Divider()
                .padding(.horizontal, 12)

            // Navigation Links
            List(NavigationTab.allCases, id: \.self, selection: $appState.currentTab) { tab in
                NavigationLink(value: tab) {
                    HStack(spacing: 10) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 15))
                            .foregroundColor(appState.currentTab == tab ? .accentColor : .secondary)
                            .frame(width: 20)

                        Text(tab.rawValue)
                            .font(.system(size: 13, weight: appState.currentTab == tab ? .semibold : .regular))

                        Spacer()

                        // Badge count if applicable
                        if tab == .cleaner && !appState.junkItems.isEmpty {
                            let total = appState.junkItems.reduce(0) { $0 + $1.selectedSize }
                            Text(ByteFormatter.format(total))
                                .font(.caption2.bold())
                                .foregroundColor(.accentColor)
                        } else if tab == .recovery && !appState.recoverySessions.isEmpty {
                            let count = appState.recoverySessions.reduce(0) { $0 + $1.unrestoredCount }
                            if count > 0 {
                                Text("\(count)")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.green.opacity(0.18)))
                                    .foregroundColor(.green)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.sidebar)

            Spacer()

            Divider()

            // Safe Trash Reversible Protection Footer
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "shield.lefthalf.filled")
                        .foregroundColor(.green)
                        .font(.caption)
                    Text("Trash-Safe Reversible Mode")
                        .font(.caption2.bold())
                        .foregroundColor(.primary)
                }
                Text("All deleted files are recoverable in 1-click.")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            .padding(14)
        }
    }

    private var diskUsageCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(appState.mountedDrives) { drive in
                Button(action: {
                    appState.currentTab = .explorer
                    Task {
                        await appState.selectAndScanDrive(drive)
                    }
                }) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: drive.iconName)
                                .foregroundColor(appState.selectedDrive?.id == drive.id ? .accentColor : .secondary)
                                .font(.caption)
                            Text(drive.name)
                                .font(.caption.bold())
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Spacer()
                            Text("\(Int(drive.usedPercentage * 100))%")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                        }

                        // Usage Progress Bar
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.gray.opacity(0.2))
                                    .frame(height: 5)
                                Capsule()
                                    .fill(drive.usedPercentage > 0.85 ? Color.red : Color.accentColor)
                                    .frame(width: max(4, geo.size.width * CGFloat(drive.usedPercentage)), height: 5)
                            }
                        }
                        .frame(height: 5)

                        HStack {
                            Text("\(drive.formattedAvailable) free")
                                .font(.system(size: 9))
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(drive.formattedTotal)
                                .font(.system(size: 9))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(appState.selectedDrive?.id == drive.id ? Color.accentColor.opacity(0.12) : Color.gray.opacity(0.06))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}
