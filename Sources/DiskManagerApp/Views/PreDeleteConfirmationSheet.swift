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

    public var safetyAssessment: SafetyAssessment {
        SystemSafeguards.assess(url: url)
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

    public var hasBlockedItems: Bool {
        candidates.contains { $0.safetyAssessment.isBlocked }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header with Alert & Reassurance
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    AppleSidebarBadge(
                        systemName: "trash.fill",
                        gradient: [.red, .orange],
                        size: 38,
                        cornerRadius: 10
                    )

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
                            .monospacedDigit()
                            .foregroundColor(.accentColor)
                    }
                }

                // Apple Safety Assurance Callout Card
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Color.green.opacity(0.18))
                            .frame(width: 28, height: 28)
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .foregroundColor(.green)
                            .font(.system(size: 16))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Items move to Trash first")
                            .font(.caption.bold())
                            .foregroundColor(.primary)
                        Text("You can restore any file from your Mac's Trash or the Recently Cleaned tab.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.green.opacity(0.08)))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.green.opacity(0.2), lineWidth: 0.5)
                )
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
                    Text("Safety Stopper Active")
                        .font(.caption2.bold())
                        .foregroundColor(.green)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                List(candidates) { item in
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.gray.opacity(0.12))
                                .frame(width: 24, height: 24)
                            Image(systemName: item.category.iconName)
                                .foregroundColor(.secondary)
                                .font(.system(size: 11))
                        }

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

                        // Safety Classification Badge
                        let assessment = item.safetyAssessment
                        HStack(spacing: 3) {
                            Image(systemName: assessment.isBlocked ? "lock.shield.fill" : (assessment.level == .caution ? "exclamationmark.shield.fill" : "checkmark.shield.fill"))
                                .font(.system(size: 9))
                            Text(assessment.level == .safe ? "Safe" : (assessment.isBlocked ? "Blocked" : "Review"))
                                .font(.system(size: 9, weight: .bold))
                        }
                        .foregroundColor(assessment.isBlocked ? .red : (assessment.level == .caution ? .orange : Color(red: 0.12, green: 0.65, blue: 0.28)))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(assessment.isBlocked ? Color.red.opacity(0.14) : (assessment.level == .caution ? Color.orange.opacity(0.14) : Color.green.opacity(0.14)))
                        )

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
                .disabled(hasBlockedItems)
            }
            .padding(16)
            .background(Color(NSColor.controlBackgroundColor))
        }
        .frame(width: 600, height: 490)
    }
}
