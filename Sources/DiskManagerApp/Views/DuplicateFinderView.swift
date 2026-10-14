import SwiftUI
import DiskManagerCore

public struct DuplicateFinderView: View {
    @ObservedObject var appState: AppState
    @State private var showingConfirm = false

    public var totalReclaimable: Int64 {
        appState.duplicateGroups.reduce(0) { $0 + $1.reclaimableSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()

            if appState.isScanningDuplicates {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.3)
                    Text("Scanning for Duplicate Files...")
                        .font(.headline)
                    Text(appState.duplicateScanStatus)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if appState.duplicateGroups.isEmpty {
                emptyDuplicatesView
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach($appState.duplicateGroups) { $group in
                            duplicateGroupCard(group: $group)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .confirmationDialog(
            "Move Duplicate Copies to Trash?",
            isPresented: $showingConfirm,
            titleVisibility: .visible
        ) {
            Button("Trash Duplicates (\(ByteFormatter.format(totalReclaimable)))", role: .destructive) {
                Task {
                    await appState.removeDuplicates()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("One original file from each group will be kept safe. Only duplicate copies marked for deletion will be moved to macOS Trash.")
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Duplicate File Finder")
                    .font(.title2.bold())
                Text("Fast byte & hash analysis to locate exact duplicate copies safely.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !appState.duplicateGroups.isEmpty {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Reclaimable")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(ByteFormatter.format(totalReclaimable))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.accentColor)
                }
                .padding(.trailing, 16)

                Button(action: {
                    showingConfirm = true
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                        Text("Remove Marked Copies")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(totalReclaimable == 0 || appState.isCleaning)
            }

            Button(action: {
                let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                Task {
                    await appState.scanDuplicates(in: downloads)
                }
            }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(20)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func duplicateGroupCard(group: Binding<DuplicateGroup>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "square.on.square")
                    .foregroundColor(.accentColor)
                Text("\(group.wrappedValue.files.count) Identical Copies")
                    .font(.system(size: 14, weight: .semibold))
                Text("(\(group.wrappedValue.formattedSingleSize) each)")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()

                Text("Waste: \(group.wrappedValue.formattedReclaimable)")
                    .font(.caption.bold())
                    .foregroundColor(.orange)
            }

            Divider()

            VStack(spacing: 8) {
                ForEach(group.files) { $file in
                    HStack {
                        Toggle("", isOn: $file.isMarkedForDeletion)
                            .toggleStyle(.checkbox)
                            .labelsHidden()

                        Image(systemName: file.isMarkedForDeletion ? "trash" : "checkmark.circle.fill")
                            .foregroundColor(file.isMarkedForDeletion ? .red : .green)
                            .font(.caption)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.name)
                                .font(.system(size: 12, weight: .medium))
                            Text(file.path)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if !file.isMarkedForDeletion {
                            Text("Original (Keep)")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.green.opacity(0.15)))
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor.cardBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.gray.opacity(0.12), lineWidth: 1)
        )
    }

    private var emptyDuplicatesView: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.on.square")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)
            Text("Find Duplicate Files")
                .font(.title3.bold())
            Text("Scan folders for identical duplicate files using high-speed content hashing.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            HStack(spacing: 12) {
                Button("Scan Downloads") {
                    let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                    Task {
                        await appState.scanDuplicates(in: downloads)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Scan Documents") {
                    let docs = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents")
                    Task {
                        await appState.scanDuplicates(in: docs)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
