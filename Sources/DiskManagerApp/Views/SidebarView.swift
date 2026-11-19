import SwiftUI
import DiskManagerCore

public struct SidebarView: View {
    @ObservedObject var appState: AppState

    public var body: some View {
        VStack(spacing: 0) {
            // Mounted Drive Meter Header (Apple Disk Utility Style)
            diskUsageCard
                .padding(.horizontal, 12)
                .padding(.top, 14)
                .padding(.bottom, 10)

            Divider()
                .padding(.horizontal, 14)

            // Apple System Settings Style Navigation List
            List(selection: $appState.currentTab) {
                ForEach(NavigationSection.allCases) { section in
                    Section(header: Text(section.rawValue).font(.system(size: 10, weight: .bold)).foregroundColor(.secondary)) {
                        ForEach(NavigationTab.allCases.filter { $0.section == section }) { tab in
                            NavigationLink(value: tab) {
                                HStack(spacing: 9) {
                                    AppleSidebarBadge(systemName: tab.icon, gradient: tab.badgeColors)

                                    Text(tab.rawValue)
                                        .font(.system(size: 13, weight: appState.currentTab == tab ? .semibold : .regular))
                                        .foregroundColor(appState.currentTab == tab ? .white : .primary)

                                    Spacer()

                                    // Dynamic Badges
                                    badgeForTab(tab)
                                }
                                .padding(.vertical, 3)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)

            Divider()

            // Apple Security & Privacy Footer
            protectionFooter
        }
    }

    // MARK: - Disk Usage Card (Apple Disk Utility aesthetic)
    private var diskUsageCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let drive = appState.selectedDrive {
                // Top Row: Icon, Drive Name, and Used Percentage
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.gray.opacity(0.18))
                            .frame(width: 24, height: 24)
                        Image(systemName: drive.iconName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.primary)
                    }

                    Text(drive.name)
                        .font(.system(size: 12, weight: .bold))
                        .lineLimit(1)

                    Spacer()

                    Text("\(Int(drive.usedPercentage * 100))%")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(drive.usedPercentage > 0.85 ? .orange : .secondary)
                }

                // Apple Segmented / Gradient Gauge
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.gray.opacity(0.18))
                            .frame(height: 5)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: drive.usedPercentage > 0.85
                                        ? [Color.orange, Color.red]
                                        : [Color.accentColor, Color.accentColor.opacity(0.8)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(4, geo.size.width * CGFloat(drive.usedPercentage)), height: 5)
                    }
                }
                .frame(height: 5)

                // Bottom Row: Free space & Total capacity cleanly separated
                HStack {
                    Text("\(drive.formattedAvailable) free")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)

                    Spacer()

                    Text("of \(drive.formattedTotal)")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(0.3), lineWidth: 0.5)
        )
    }

    // MARK: - Badges
    @ViewBuilder
    private func badgeForTab(_ tab: NavigationTab) -> some View {
        let isSelected = appState.currentTab == tab

        if tab == .cleaner && !appState.junkItems.isEmpty {
            let total = appState.junkItems.reduce(0) { $0 + $1.selectedSize }
            if total > 0 {
                Text(ByteFormatter.format(total))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(isSelected ? Color.white.opacity(0.28) : Color.orange.opacity(0.18))
                    )
                    .foregroundColor(isSelected ? .white : Color(red: 0.92, green: 0.45, blue: 0.05))
                    .accessibilityLabel("\(ByteFormatter.format(total)) cleanable junk")
            }
        } else if tab == .recovery && !appState.recoverySessions.isEmpty {
            let count = appState.recoverySessions.reduce(0) { $0 + $1.unrestoredCount }
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(isSelected ? Color.white.opacity(0.28) : Color.green.opacity(0.18))
                    )
                    .foregroundColor(isSelected ? .white : Color(red: 0.12, green: 0.65, blue: 0.28))
                    .accessibilityLabel("\(count) recoverable files")
            }
        } else if tab == .settings {
            Text(appState.isProLicensed ? "PRO" : "FREE")
                .font(.system(size: 9, weight: .bold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(isSelected ? Color.white.opacity(0.28) : (appState.isProLicensed ? Color.green.opacity(0.18) : Color.gray.opacity(0.18)))
                )
                .foregroundColor(isSelected ? .white : (appState.isProLicensed ? Color(red: 0.12, green: 0.65, blue: 0.28) : .secondary))
        }
    }

    // MARK: - Footer
    private var protectionFooter: some View {
        HStack(spacing: 7) {
            Image(systemName: "trash")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            Text("Cleaned files move to Trash first")
                .font(.system(size: 11))
                .foregroundColor(.secondary)

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
