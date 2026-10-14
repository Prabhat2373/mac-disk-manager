import SwiftUI
import DiskManagerCore

public struct SmartCleanerView: View {
    @ObservedObject var appState: AppState
    @State private var showingConfirmation = false

    public var totalReclaimable: Int64 {
        appState.junkItems.reduce(0) { $0 + $1.selectedSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header Action Banner
            headerBanner

            Divider()

            if appState.isScanningCleaner {
                VStack(spacing: 16) {
                    ProgressView()
                        .scaleEffect(1.3)
                    Text("Scanning for Safe Cleanable Junk...")
                        .font(.headline)
                    Text("Checking user caches, system logs, trash bins, and broken downloads.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.junkItems.isEmpty {
                emptyCleanerView
            } else {
                // List of Cleanable Junk Groups
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach($appState.junkItems) { $item in
                            junkItemCard(item: $item)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .confirmationDialog(
            "Move Selected Files to Trash?",
            isPresented: $showingConfirmation,
            titleVisibility: .visible
        ) {
            Button("Move to Trash (\(ByteFormatter.format(totalReclaimable)))", role: .destructive) {
                Task {
                    await appState.executeSmartClean()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All items will be moved safely to your macOS Trash. You can review or restore them at any time.")
        }
    }

    // MARK: - Header Banner
    private var headerBanner: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Smart Safe Cleanup")
                    .font(.title2.bold())
                Text("Zero risk: Clears temporary application caches, logs, and trash.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !appState.junkItems.isEmpty {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Selected to Free")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(ByteFormatter.format(totalReclaimable))
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(.accentColor)
                }
                .padding(.trailing, 16)

                Button(action: {
                    showingConfirmation = true
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                        Text("Clean Selected")
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(totalReclaimable == 0 || appState.isCleaning)
            }

            Button(action: {
                Task {
                    await appState.scanSmartClean()
                }
            }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(appState.isScanningCleaner || appState.isCleaning)
        }
        .padding(20)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Card Component
    private func junkItemCard(item: Binding<JunkItem>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Toggle("", isOn: item.isSelected)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .onChange(of: item.wrappedValue.isSelected) { newValue in
                        for idx in item.wrappedValue.files.indices {
                            item.wrappedValue.files[idx].isSelected = newValue
                        }
                    }

                Image(systemName: item.wrappedValue.category.iconName)
                    .font(.title2)
                    .foregroundColor(.accentColor)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(item.wrappedValue.title)
                            .font(.system(size: 15, weight: .semibold))

                        // Safety badge
                        Text(item.wrappedValue.safetyLevel.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(item.wrappedValue.safetyLevel == .safe ? Color.green.opacity(0.18) : Color.orange.opacity(0.18))
                            )
                            .foregroundColor(item.wrappedValue.safetyLevel == .safe ? .green : .orange)
                    }

                    Text(item.wrappedValue.description)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.wrappedValue.formattedTotalSize)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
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
                                .font(.caption)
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
            }
            .font(.caption)
            .accentColor(.secondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor.cardBackgroundColor))
                .shadow(color: .black.opacity(0.04), radius: 3, x: 0, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.12), lineWidth: 1)
        )
    }

    private var emptyCleanerView: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            Text("Ready to Scan Storage Junk")
                .font(.title3.bold())
            Text("Click Scan to inspect caches, crash logs, and junk safely.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button("Scan Cleanable Junk") {
                Task {
                    await appState.scanSmartClean()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension NSColor {
    static var cardBackgroundColor: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ?
            NSColor(white: 0.15, alpha: 1.0) : NSColor.white
        }
    }
}
