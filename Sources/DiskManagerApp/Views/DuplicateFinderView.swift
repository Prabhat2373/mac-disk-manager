import SwiftUI
import DiskManagerCore

public struct DuplicateFinderView: View {
    @ObservedObject var appState: AppState

    public var totalReclaimable: Int64 {
        appState.duplicateGroups.reduce(0) { $0 + $1.reclaimableSize }
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()

            if appState.isScanningDuplicates {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.2)
                    Text("Scanning for Duplicates...")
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
                    LazyVStack(spacing: 14) {
                        ForEach($appState.duplicateGroups) { $group in
                            duplicateGroupCard(group: $group)
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Color.teal, Color(red: 0.15, green: 0.65, blue: 0.75)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 38, height: 38)
                    .shadow(color: Color.teal.opacity(0.25), radius: 3, y: 1)
                Image(systemName: "square.on.square.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Duplicate Finder")
                    .font(.title3.bold())
                Text("Find identical files on your Mac and safely remove duplicate copies.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            if !appState.duplicateGroups.isEmpty {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Reclaimable")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(ByteFormatter.format(totalReclaimable))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.accentColor)
                }
                .padding(.trailing, 12)

                Button(action: {
                    appState.requestDuplicateRemovalConfirmation()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                        Text("Remove Marked Copies")
                            .fontWeight(.semibold)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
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
            .controlSize(.regular)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func duplicateGroupCard(group: Binding<DuplicateGroup>) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.teal.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: "doc.on.doc.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.teal)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.wrappedValue.fileName)
                        .font(.system(size: 14, weight: .semibold))
                    Text("\(group.wrappedValue.count) copies • \(group.wrappedValue.formattedSingleFileSize) each")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Reclaim \(group.wrappedValue.formattedReclaimableSize)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.teal)
                }
            }

            Divider()

            VStack(spacing: 6) {
                ForEach(group.files) { $file in
                    HStack {
                        if !file.isOriginal {
                            Toggle("", isOn: $file.isMarkedForDeletion)
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                        } else {
                            Image(systemName: "checkmark.shield.fill")
                                .foregroundColor(.green)
                                .frame(width: 16)
                        }

                        Text(file.path)
                            .font(.caption)
                            .foregroundColor(file.isOriginal ? .primary : .secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer()

                        if file.isOriginal {
                            Text("ORIGINAL")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.green.opacity(0.15)))
                                .foregroundColor(.green)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(14)
        .appleCardStyle(cornerRadius: 12)
    }

    private var emptyDuplicatesView: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.teal.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "square.on.square")
                    .font(.system(size: 34))
                    .foregroundColor(.teal)
            }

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
                .controlSize(.regular)

                Button("Scan Documents") {
                    let docs = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents")
                    Task {
                        await appState.scanDuplicates(in: docs)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
