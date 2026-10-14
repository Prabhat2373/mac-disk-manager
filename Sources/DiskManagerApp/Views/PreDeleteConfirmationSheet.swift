import SwiftUI
import DiskManagerCore

public struct PreDeleteCandidate: Identifiable, Sendable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let path: String
    public let size: Int64
    public let category: StorageCategory

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        size: Int64,
        category: StorageCategory = .other
    ) {
        self.id = id
        self.url = url
        self.name = name ?? url.lastPathComponent
        self.path = url.path
        self.size = size
        self.category = category
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }
}

public struct PreDeleteConfirmationSheet: View {
    public let title: String
    public let subtitle: String
    public let candidates: [PreDeleteCandidate]
    public let onConfirm: () -> Void
    public let onCancel: () -> Void

    public var totalSize: Int64 {
        candidates.reduce(0) { $0 + $1.size }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header with Alert & Reassurance
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 32))
                        .foregroundColor(.accentColor)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.title3.bold())
                        Text(subtitle)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Reclaimable")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(ByteFormatter.format(totalSize))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundColor(.accentColor)
                    }
                }

                // Safety Assurance Callout Card
                HStack(spacing: 10) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .foregroundColor(.green)
                        .font(.title3)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Safe, Reversible & Recoverable")
                            .font(.caption.bold())
                            .foregroundColor(.green)
                        Text("Items are recycled to macOS Trash and indexed in the Recovery Vault. You can restore any file in 1-click if needed.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.green.opacity(0.1)))
            }
            .padding(20)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            // Scrollable Item Preview List
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Items Selected for Removal (\(candidates.count))")
                        .font(.caption.bold())
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                List(candidates) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.category.iconName)
                            .foregroundColor(.secondary)
                            .font(.caption)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            Text(item.path)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Text(item.formattedSize)
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
            }
            .frame(height: 240)

            Divider()

            // Action Buttons
            HStack(spacing: 12) {
                Button("Cancel", role: .cancel) {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)
                .buttonStyle(.bordered)
                .controlSize(.large)

                Spacer()

                Button(action: onConfirm) {
                    HStack(spacing: 6) {
                        Image(systemName: "trash.fill")
                        Text("Move to Trash (\(ByteFormatter.format(totalSize)))")
                            .fontWeight(.semibold)
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
            }
            .padding(16)
            .background(Color(NSColor.controlBackgroundColor))
        }
        .frame(width: 580, height: 480)
    }
}
