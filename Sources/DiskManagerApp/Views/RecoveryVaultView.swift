import SwiftUI
import DiskManagerCore

public struct RecoveryVaultView: View {
    @ObservedObject var appState: AppState
    @State private var restoreAlertMessage: String?
    @State private var showRestoreAlert = false

    public var body: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()

            if appState.recoverySessions.isEmpty {
                emptyRecoveryView
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach(appState.recoverySessions) { session in
                            sessionCard(session: session)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .alert("Restore Status", isPresented: $showRestoreAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(restoreAlertMessage ?? "")
        }
        .onAppear {
            appState.reloadRecoverySessions()
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Recovery Vault & Undo")
                        .font(.title2.bold())
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .foregroundColor(.green)
                }
                Text("Accidentally deleted something? Restore files back to their exact original folder in 1-click.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button(action: {
                RecoveryManager.openSystemTrash()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "trash")
                    Text("Open macOS Trash")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Button(action: {
                appState.reloadRecoverySessions()
            }) {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(20)
        .background(Color(NSColor.controlBackgroundColor))
    }

    private func sessionCard(session: RecoverySession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title3)
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.sessionName)
                        .font(.system(size: 15, weight: .semibold))
                    Text(session.formattedDate)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(session.formattedTotalSize)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    Text("\(session.items.count) files")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                if session.unrestoredCount > 0 {
                    Button("Restore All (\(session.unrestoredCount))") {
                        Task {
                            let count = await appState.restoreSession(session)
                            restoreAlertMessage = "Successfully restored \(count) items back to their original locations!"
                            showRestoreAlert = true
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.regular)
                    .padding(.leading, 8)
                }
            }

            Divider()

            // File items within session
            VStack(spacing: 8) {
                ForEach(session.items) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.isRestored ? "checkmark.circle.fill" : (item.isStillInTrash ? "arrow.uturn.backward.circle" : "xmark.circle"))
                            .foregroundColor(item.isRestored ? .green : (item.isStillInTrash ? .orange : .gray))
                            .font(.caption)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.fileName)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            Text(item.originalPath)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Text(item.formattedSize)
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)

                        if item.isRestored {
                            Text("Restored")
                                .font(.caption2.bold())
                                .foregroundColor(.green)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.green.opacity(0.12)))
                        } else if item.isStillInTrash {
                            Button("Restore") {
                                Task {
                                    do {
                                        try await appState.restoreSingleItem(item)
                                        restoreAlertMessage = "Restored '\(item.fileName)' back to original folder!"
                                        showRestoreAlert = true
                                    } catch {
                                        restoreAlertMessage = error.localizedDescription
                                        showRestoreAlert = true
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        } else {
                            Text("Trash Emptied")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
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

    private var emptyRecoveryView: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.uturn.backward.circle")
                .font(.system(size: 48))
                .foregroundColor(.green)
            Text("Recovery Vault is Clean")
                .font(.title3.bold())
            Text("Whenever you clean items with DiskSweep, an undo session is saved here so you can recover any file with 1 click.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)

            Button("Open macOS Trash") {
                RecoveryManager.openSystemTrash()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
