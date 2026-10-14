import Foundation

public struct DeletionResult: Sendable {
    public let bytesFreed: Int64
    public let successfulCount: Int
    public let failedCount: Int
    public let errors: [String]

    public var formattedBytesFreed: String {
        ByteFormatter.format(bytesFreed)
    }
}

public actor DeletionManager {
    public init() {}

    /// Safely moves items to the macOS Trash (reversible)
    public func recycleItems(at urls: [URL]) -> DeletionResult {
        let fileManager = FileManager.default
        var freedBytes: Int64 = 0
        var successCount = 0
        var failCount = 0
        var errorMessages: [String] = []

        for url in urls {
            guard fileManager.fileExists(atPath: url.path) else { continue }
            let itemSize = calculateSize(of: url)

            do {
                var resultingURL: NSURL?
                try fileManager.trashItem(at: url, resultingItemURL: &resultingURL)
                freedBytes += itemSize
                successCount += 1
            } catch {
                failCount += 1
                errorMessages.append("Failed to trash \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return DeletionResult(
            bytesFreed: freedBytes,
            successfulCount: successCount,
            failedCount: failCount,
            errors: errorMessages
        )
    }

    /// Permanently removes files (used when clearing ~/.Trash or when user explicitly requests permanent erase)
    public func permanentlyErase(at urls: [URL]) -> DeletionResult {
        let fileManager = FileManager.default
        var freedBytes: Int64 = 0
        var successCount = 0
        var failCount = 0
        var errorMessages: [String] = []

        for url in urls {
            guard fileManager.fileExists(atPath: url.path) else { continue }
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
