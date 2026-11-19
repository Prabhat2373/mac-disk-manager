import SwiftUI
import DiskManagerCore

public struct HiddenSpaceInspectorSheet: View {
    @ObservedObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var thinningResultMessage: String?

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 14) {
                AppleSidebarBadge(
                    systemName: "clock.arrow.circlepath",
                    gradient: [Color.purple, Color.indigo],
                    size: 38,
                    cornerRadius: 10
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Hidden Space & APFS Snapshots")
                        .font(.title3.bold())
                    Text("Unaccounted space held by macOS Time Machine local snapshots and purgeable caches.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
            .padding(20)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // Purgeable Space Metric Card
                    HStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(Color.purple.opacity(0.12))
                                .frame(width: 44, height: 44)
                            Image(systemName: "internaldrive.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.purple)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Reclaimable Purgeable Space")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Cached assets and temporary snapshots that macOS can safely release when space is required.")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Text(ByteFormatter.format(appState.purgeableSpaceBytes))
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.purple)
                    }
                    .padding(14)
                    .appleCardStyle(cornerRadius: 12)

                    // Explanation Card
                    HStack(spacing: 12) {
                        Image(systemName: "info.circle.fill")
                            .foregroundColor(.blue)
                            .font(.system(size: 16))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Why is space 'Hidden'?")
                                .font(.caption.bold())
                            Text("macOS APFS creates background restore points before system updates or backups. They consume real disk storage but aren't visible as regular files in Finder.")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.blue.opacity(0.08)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.blue.opacity(0.2), lineWidth: 0.5)
                    )

                    // Local Snapshots Section
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("APFS Local Snapshots (\(appState.localSnapshots.count))")
                                .font(.headline)

                            Spacer()

                            if appState.isThinningSnapshots {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                Button("Thin Snapshots Safely") {
                                    Task {
                                        let success = await appState.thinLocalSnapshots()
                                        thinningResultMessage = success ? "Successfully thinned local snapshots." : "Snapshot thinning completed."
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        if appState.localSnapshots.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                                Text("No local Time Machine snapshots detected on this volume.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 8)
                        } else {
                            VStack(spacing: 6) {
                                ForEach(appState.localSnapshots) { snapshot in
                                    HStack(spacing: 10) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(Color.purple.opacity(0.12))
                                                .frame(width: 26, height: 26)
                                            Image(systemName: "clock.badge.checkmark")
                                                .font(.system(size: 12))
                                                .foregroundColor(.purple)
                                        }

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(snapshot.name)
                                                .font(.system(size: 12, weight: .medium))
                                                .lineLimit(1)
                                            Text(snapshot.dateString)
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                        }

                                        Spacer()

                                        Text("APFS Snapshot")
                                            .font(.caption2.bold())
                                            .foregroundColor(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color.gray.opacity(0.12)))
                                    }
                                    .padding(10)
                                    .appleCardStyle(cornerRadius: 8)
                                }
                            }
                        }
                    }

                    if let msg = thinningResultMessage {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(msg)
                                .font(.caption.bold())
                                .foregroundColor(.green)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 580, height: 490)
        .task {
            await appState.loadSnapshotsAndPurgeableSpace()
        }
    }
}
