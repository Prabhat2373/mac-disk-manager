import Foundation

/// Represents a local APFS / Time Machine snapshot
public struct APFSSnapshot: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let dateString: String
    public let creationDate: Date?

    public init(name: String) {
        self.id = name
        self.name = name

        // Parse date from standard TimeMachine snapshot name:
        // e.g. com.apple.TimeMachine.2026-10-14-114522.local
        let parts = name.components(separatedBy: ".")
        if parts.count >= 4 {
            let rawDate = parts[3]
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd-HHmmss"
            if let date = formatter.date(from: rawDate) {
                self.creationDate = date
                let displayFormatter = DateFormatter()
                displayFormatter.dateStyle = .medium
                displayFormatter.timeStyle = .short
                self.dateString = displayFormatter.string(from: date)
            } else {
                self.creationDate = nil
                self.dateString = rawDate
            }
        } else {
            self.creationDate = nil
            self.dateString = "Local Snapshot"
        }
    }
}

/// Discovers and safely manages APFS snapshots and purgeable hidden space (matching DaisyDisk technical specs)
public actor SnapshotManager {
    public static let shared = SnapshotManager()

    public init() {}

    /// Lists all local APFS snapshots on the specified mount point
    public func listLocalSnapshots(mountPoint: String = "/") async -> [APFSSnapshot] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        process.arguments = ["listlocalsnapshots", mountPoint]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return [] }

            var snapshots: [APFSSnapshot] = []
            let lines = output.components(separatedBy: .newlines)
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.contains("com.apple.TimeMachine") || trimmed.contains(".local") {
                    snapshots.append(APFSSnapshot(name: trimmed))
                }
            }
            return snapshots
        } catch {
            return []
        }
    }

    /// Queries the purgeable space (APFS cache assets marked for reclamation by macOS)
    public nonisolated func queryPurgeableSpace(for volumeURL: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForOpportunisticUsageKey
        ]
        guard let values = try? volumeURL.resourceValues(forKeys: keys),
              let standardAvailable = values.volumeAvailableCapacity,
              let opportunisticAvailable = values.volumeAvailableCapacityForOpportunisticUsage
        else { return 0 }

        return max(0, opportunisticAvailable - Int64(standardAvailable))
    }

    /// Thins local snapshots safely to reclaim purgeable hidden space
    public func thinSnapshots(mountPoint: String = "/", bytesToReclaim: Int64 = 10_000_000_000) async -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tmutil")
        // Urgency 4 (maximum urgency) thins unneeded local snapshots
        process.arguments = ["thinlocalsnapshots", mountPoint, String(bytesToReclaim), "4"]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
