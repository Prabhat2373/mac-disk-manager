import Foundation
import AppKit

public struct SnapshotRecoveryItem: Identifiable, Sendable {
    public let id = UUID()
    public let snapshot: APFSSnapshot
    public let statusMessage: String

    public init(snapshot: APFSSnapshot, statusMessage: String = "Available for Rollback") {
        self.snapshot = snapshot
        self.statusMessage = statusMessage
    }
}

public actor APFSSnapshotRescue {
    public static let shared = APFSSnapshotRescue()

    public init() {}

    /// Discovers all local APFS snapshots available on the system
    public func fetchAvailableSnapshots() async -> [APFSSnapshot] {
        return await SnapshotManager.shared.listLocalSnapshots()
    }

    /// Mounts an APFS local snapshot as a read-only volume in /Volumes so user can browse and extract lost files
    public func mountSnapshot(snapshot: APFSSnapshot) async -> (mountURL: URL?, error: String?) {
        let mountDir = FileManager.default.temporaryDirectory.appendingPathComponent("OtenceArc_Snapshot_\(snapshot.id.prefix(16))")
        try? FileManager.default.createDirectory(at: mountDir, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/mount_apfs")
        process.arguments = ["-s", snapshot.name, "-o", "rdonly", "/", mountDir.path]

        let pipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()

            if process.terminationStatus == 0 {
                return (mountDir, nil)
            } else {
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                let errStr = String(data: errData, encoding: .utf8) ?? "Mount failed"
                return (nil, errStr.isEmpty ? "Requires Full Disk Access or administrative privileges." : errStr)
            }
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    /// Unmounts a previously mounted APFS snapshot
    public func unmountSnapshot(mountURL: URL) async -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/umount")
        process.arguments = [mountURL.path]

        do {
            try process.run()
            process.waitUntilExit()
            try? FileManager.default.removeItem(at: mountURL)
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
