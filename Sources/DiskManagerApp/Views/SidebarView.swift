import SwiftUI
import DiskManagerCore

public struct SidebarView: View {
    @ObservedObject var appState: AppState

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Branding Header
            HStack(spacing: 10) {
                Image(systemName: "internaldrive.fill")
                    .font(.title2)
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 1) {
                    Text("DiskSweep")
                        .font(.headline.bold())
                    Text("Storage Manager")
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
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.sidebar)

            Spacer()

            Divider()

            // Safe Trash Reversible Protection Footer
            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundColor(.green)
                    .font(.caption)
                Text("Trash-Safe Reversible Mode")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .padding(14)
        }
    }

    private var diskUsageCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(appState.diskOverview.volumeName)
                    .font(.caption.bold())
                Spacer()
                Text("\(Int(appState.diskOverview.usedPercentage * 100))% used")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            // Usage Progress Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 6)
                    Capsule()
                        .fill(appState.diskOverview.usedPercentage > 0.85 ? Color.red : Color.accentColor)
                        .frame(width: max(6, geo.size.width * CGFloat(appState.diskOverview.usedPercentage)), height: 6)
                }
            }
            .frame(height: 6)

            HStack {
                Text("\(appState.diskOverview.formattedAvailable) free")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Text(appState.diskOverview.formattedTotal)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.08)))
    }
}
