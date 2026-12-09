import Foundation

public struct DeletionResult: Sendable {
    public let bytesFreed: Int64
    public let successfulCount: Int
    public let failedCount: Int
    public let protectedSkippedCount: Int
    public let errors: [String]
    public let sessionID: UUID?

    public init(
        bytesFreed: Int64,
        successfulCount: Int,
        failedCount: Int,
        protectedSkippedCount: Int = 0,
        errors: [String] = [],
        sessionID: UUID? = nil
    ) {
        self.bytesFreed = bytesFreed
        self.successfulCount = successfulCount
        self.failedCount = failedCount
        self.protectedSkippedCount = protectedSkippedCount
        self.errors = errors
        self.sessionID = sessionID
    }

    public var formattedBytesFreed: String {
        ByteFormatter.format(bytesFreed)
    }
}

public actor DeletionManager {
    public init() {}

    /// Safely moves items to the macOS Trash with full recovery tracking and system safeguards
    public func recycleItems(
        at urls: [URL],
        sessionName: String = "Storage Cleanup",
        category: StorageCategory = .other
    ) async -> DeletionResult {
        let fileManager = FileManager.default
        var freedBytes: Int64 = 0
        var successCount = 0
        var failCount = 0
        var protectedCount = 0
        var errorMessages: [String] = []
        var recoverableItems: [RecoverableItem] = []

        let sessionID = UUID()

        for url in urls {
            guard fileManager.fileExists(atPath: url.path) else { continue }

            // Safeguard 1: Verify path is not protected
            if SystemSafeguards.isProtected(url: url) {
                protectedCount += 1
                let reason = SystemSafeguards.protectionReason(for: url) ?? "Protected system location."
                errorMessages.append("Safeguard skipped: \(url.lastPathComponent) (\(reason))")
                continue
            }

            let itemSize = calculateSize(of: url)

            do {
                var resultingURL: NSURL?
                try fileManager.trashItem(at: url, resultingItemURL: &resultingURL)

                freedBytes += itemSize
                successCount += 1

                guard let trashPath = (resultingURL as URL?)?.path else {
                    errorMessages.append("Moved \(url.lastPathComponent) to Trash, but macOS did not return a recovery location.")
                    continue
                }

                recoverableItems.append(RecoverableItem(
                    fileName: url.lastPathComponent,
                    originalPath: url.path,
                    trashPath: trashPath,
                    size: itemSize,
                    category: category
                ))
            } catch {
                failCount += 1
                errorMessages.append("Failed to trash \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        // Record recovery session if items were moved to Trash
        if !recoverableItems.isEmpty {
            let session = RecoverySession(
                id: sessionID,
                sessionName: sessionName,
                timestamp: Date(),
                items: recoverableItems
            )
            await RecoveryManager.shared.recordSession(session)
        }

        return DeletionResult(
            bytesFreed: freedBytes,
            successfulCount: successCount,
            failedCount: failCount,
            protectedSkippedCount: protectedCount,
            errors: errorMessages,
            sessionID: recoverableItems.isEmpty ? nil : sessionID
        )
    }

    /// Permanently removes files (used only when emptying Trash or explicitly confirmed)
    public func permanentlyErase(at urls: [URL]) -> DeletionResult {
        let fileManager = FileManager.default
        var freedBytes: Int64 = 0
        var successCount = 0
        var failCount = 0
        var protectedCount = 0
        var errorMessages: [String] = []

        for url in urls {
            guard fileManager.fileExists(atPath: url.path) else { continue }

            if SystemSafeguards.isProtected(url: url) {
                protectedCount += 1
                errorMessages.append("Safeguard skipped: \(url.lastPathComponent) is a protected system location.")
                continue
            }

            let itemSize = calculateSize(of: url)

            do {
                try fileManager.removeItem(at: url)
                freedBytes += itemSize
                successCount += 1
            } catch {
                failCount += 1
                errorMessages.append("Failed to erase \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return DeletionResult(
            bytesFreed: freedBytes,
            successfulCount: successCount,
            failedCount: failCount,
            protectedSkippedCount: protectedCount,
            errors: errorMessages
        )
    }

    private func calculateSize(of url: URL) -> Int64 {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }

        if !isDir.boolValue {
            return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
            options: []
        ) else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey]),
               values.isDirectory == false {
                total += Int64(values.fileSize ?? 0)
            }
        }
        return total
    }
}
