import SwiftUI
import DiskManagerCore

public struct SmartCleanerView: View {
    @ObservedObject var appState: AppState

    public var totalReclaimable: Int64 {
        appState.junkItems.reduce(0) { $0 + $1.selectedSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Apple Style Header Action Banner
            headerBanner

            Divider()

            if appState.isScanningCleaner {
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Scanning for Files to Clean...")
                        .font(.headline)
                    Text("Checking caches, system logs, and trash.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.junkItems.isEmpty {
                emptyCleanerView
            } else {
                // List of Cleanable Junk Groups
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach($appState.junkItems) { $item in
                            junkItemCard(item: $item)
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    // MARK: - Header Banner
    private var headerBanner: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Color.orange, Color.red.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 38, height: 38)
                    .shadow(color: Color.orange.opacity(0.25), radius: 3, y: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Smart Cleaner")
                    .font(.title3.bold())
                HStack(spacing: 6) {
                    if let drive = appState.selectedDrive {
                        HStack(spacing: 4) {
                            Image(systemName: "internaldrive.fill")
                                .font(.system(size: 11))
                            Text(drive.formattedAvailable)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Text("available")
                                .font(.system(size: 11))
                        }
                        .foregroundColor(.primary)

                        Text("•")
                            .foregroundColor(.secondary)
                    }

                    Text("Clean unnecessary caches, old logs, and trash to reclaim space")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            if !appState.junkItems.isEmpty {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Selected to Free")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(ByteFormatter.format(totalReclaimable))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(ByteFormatter.format(totalReclaimable)) selected to free")
                .padding(.trailing, 12)

                Button(action: {
                    appState.requestSmartCleanConfirmation()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                        Text("Clean Selected")
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(totalReclaimable == 0 || appState.isCleaning)
                .accessibilityHint("Moves selected cleanable junk to macOS Trash safely")
            }

            Button(action: {
                Task {
                    await appState.scanSmartClean()
                }
            }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .disabled(appState.isScanningCleaner || appState.isCleaning)
            .accessibilityLabel("Rescan safe cleanable junk")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color(NSColor.windowBackgroundColor))
    }

    // MARK: - Card Component
    private func junkItemCard(item: Binding<JunkItem>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Toggle("", isOn: item.isSelected)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .onChange(of: item.wrappedValue.isSelected) { newValue in
                        for idx in item.wrappedValue.files.indices {
                            item.wrappedValue.files[idx].isSelected = newValue
                        }
                    }
                    .accessibilityLabel("Select \(item.wrappedValue.title)")

                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: item.wrappedValue.category.iconName)
                        .font(.system(size: 15))
                        .foregroundColor(.accentColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(item.wrappedValue.title)
                            .font(.system(size: 14, weight: .semibold))

                        // Safety badge with high-contrast colors
                        Text(item.wrappedValue.safetyLevel.rawValue)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(item.wrappedValue.safetyLevel == .safe ? Color.green.opacity(0.18) : Color.orange.opacity(0.18))
                            )
                            .foregroundColor(item.wrappedValue.safetyLevel == .safe ? Color(red: 0.12, green: 0.65, blue: 0.28) : Color(red: 0.92, green: 0.45, blue: 0.05))
                    }

                    Text(item.wrappedValue.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.wrappedValue.formattedTotalSize)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                    Text("\(item.wrappedValue.fileCount) items")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            // Expandable files disclosure
            DisclosureGroup("View \(item.wrappedValue.fileCount) Cleanable Items") {
                VStack(spacing: 6) {
                    ForEach(item.files) { $file in
                        HStack {
                            Toggle("", isOn: $file.isSelected)
                                .toggleStyle(.checkbox)
                                .labelsHidden()

                            Image(systemName: "doc")
                                .font(.caption2)
                                .foregroundColor(.secondary)

                            Text(file.name)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer()

                            Text(file.formattedSize)
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(.top, 6)
                .padding(.horizontal, 4)
            }
            .font(.caption)
            .accentColor(.secondary)
        }
        .padding(14)
        .appleCardStyle(cornerRadius: 12)
    }

    private var emptyCleanerView: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "sparkles")
                    .font(.system(size: 34))
                    .foregroundColor(.orange)
            }

            Text("Scan for Files to Clean")
                .font(.title3.bold())
            Text("Find temporary caches, old logs, and trash you can safely remove.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button("Scan Now") {
                Task {
                    await appState.scanSmartClean()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
