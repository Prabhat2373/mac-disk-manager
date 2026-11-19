import Foundation
import AppKit

public struct RecoverableItem: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public let fileName: String
    public let originalPath: String
    public var trashPath: String
    public let size: Int64
    public let category: StorageCategory
    public let deletedDate: Date
    public var isRestored: Bool
    public var restoredDate: Date?

    public init(
        id: UUID = UUID(),
        fileName: String,
        originalPath: String,
        trashPath: String,
        size: Int64,
        category: StorageCategory,
        deletedDate: Date = Date(),
        isRestored: Bool = false,
        restoredDate: Date? = nil
    ) {
        self.id = id
        self.fileName = fileName
        self.originalPath = originalPath
        self.trashPath = trashPath
        self.size = size
        self.category = category
        self.deletedDate = deletedDate
        self.isRestored = isRestored
        self.restoredDate = restoredDate
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }

    public var isStillInTrash: Bool {
        FileManager.default.fileExists(atPath: trashPath)
    }
}

public struct RecoverySession: Identifiable, Codable, Sendable, Hashable {
    public let id: UUID
    public let sessionName: String
    public let timestamp: Date
    public var items: [RecoverableItem]

    public init(
        id: UUID = UUID(),
        sessionName: String,
        timestamp: Date = Date(),
        items: [RecoverableItem]
    ) {
        self.id = id
        self.sessionName = sessionName
        self.timestamp = timestamp
        self.items = items
    }

    public var totalSize: Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    public var formattedTotalSize: String {
        ByteFormatter.format(totalSize)
    }

    public var unrestoredCount: Int {
        items.filter { !$0.isRestored && $0.isStillInTrash }.count
    }

    public var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: timestamp)
    }
}

public actor RecoveryManager {
    public static let shared = RecoveryManager()

    private let manifestURL: URL

    public init() {
        let newSupport = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OtenceArc/Recovery")
        let oldSupport = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/DiskSweep/Recovery")
        try? FileManager.default.createDirectory(at: newSupport, withIntermediateDirectories: true)

        let newManifest = newSupport.appendingPathComponent("recovery_manifest.json")
        let oldManifest = oldSupport.appendingPathComponent("recovery_manifest.json")
        if !FileManager.default.fileExists(atPath: newManifest.path) && FileManager.default.fileExists(atPath: oldManifest.path) {
            try? FileManager.default.copyItem(at: oldManifest, to: newManifest)
        }
        self.manifestURL = newManifest
    }

    /// Loads all recorded recovery sessions from local disk
    public func loadSessions() -> [RecoverySession] {
        guard let data = try? Data(contentsOf: manifestURL),
              let sessions = try? JSONDecoder().decode([RecoverySession].self, from: data)
        else {
            return []
        }
        return sessions.sorted { $0.timestamp > $1.timestamp }
    }

    /// Records a new cleanup session into recovery history
    public func recordSession(_ session: RecoverySession) {
        var sessions = loadSessions()
        sessions.insert(session, at: 0)
        saveSessions(sessions)
    }

    /// Restores a single deleted item back to its original path
    public func restoreItem(_ item: RecoverableItem) throws {
        let fileManager = FileManager.default
        let trashURL = URL(fileURLWithPath: item.trashPath)
        let originalURL = URL(fileURLWithPath: item.originalPath)

        guard fileManager.fileExists(atPath: trashURL.path) else {
            throw NSError(
                domain: "DiskSweepRecovery",
                code: 404,
                userInfo: [NSLocalizedDescriptionKey: "Item is no longer in macOS Trash (it may have been emptied or permanently deleted)."]
            )
        }

        // Ensure parent destination directory exists
        let parentDir = originalURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: parentDir.path) {
            try fileManager.createDirectory(at: parentDir, withIntermediateDirectories: true)
        }

        // If a file already exists at original path, handle gracefully
        if fileManager.fileExists(atPath: originalURL.path) {
            let backupOriginal = parentDir.appendingPathComponent("\(originalURL.lastPathComponent).existing_\(Int(Date().timeIntervalSince1970))")
            try? fileManager.moveItem(at: originalURL, to: backupOriginal)
        }

        try fileManager.moveItem(at: trashURL, to: originalURL)

        // Update state in manifest
        var sessions = loadSessions()
        for sessionIndex in sessions.indices {
            if let itemIndex = sessions[sessionIndex].items.firstIndex(where: { $0.id == item.id }) {
                sessions[sessionIndex].items[itemIndex].isRestored = true
                sessions[sessionIndex].items[itemIndex].restoredDate = Date()
                break
            }
        }
        saveSessions(sessions)
    }

    /// Restores all items in an entire recovery session
    public func restoreEntireSession(sessionID: UUID) throws -> Int {
        let sessions = loadSessions()
        guard let sessionIndex = sessions.firstIndex(where: { $0.id == sessionID }) else {
            return 0
        }

        var restoredCount = 0
        for itemIndex in sessions[sessionIndex].items.indices {
            let item = sessions[sessionIndex].items[itemIndex]
            if !item.isRestored && item.isStillInTrash {
                do {
                    try restoreItem(item)
                    restoredCount += 1
                } catch {
                    print("Failed to restore \(item.fileName): \(error)")
                }
            }
        }

        return restoredCount
    }

    /// Opens macOS Trash in Finder
    @MainActor
    public static func openSystemTrash() {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        NSWorkspace.shared.open(trashURL)
    }

    private func saveSessions(_ sessions: [RecoverySession]) {
        if let data = try? JSONEncoder().encode(sessions) {
            try? data.write(to: manifestURL, options: .atomic)
        }
    }
}
