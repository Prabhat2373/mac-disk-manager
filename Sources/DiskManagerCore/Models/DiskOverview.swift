import Foundation

public struct DiskOverview: Sendable {
    public let volumeName: String
    public let totalCapacity: Int64
    public let availableCapacity: Int64
    public let purgeableCapacity: Int64
    public let usedCapacity: Int64

    public var formattedTotal: String { ByteFormatter.format(totalCapacity) }
    public var formattedAvailable: String { ByteFormatter.format(availableCapacity) }
    public var formattedPurgeable: String { ByteFormatter.format(purgeableCapacity) }
    public var formattedUsed: String { ByteFormatter.format(usedCapacity) }

    public var usedPercentage: Double {
        guard totalCapacity > 0 else { return 0 }
        return Double(usedCapacity) / Double(totalCapacity)
    }

    public static func currentSystemDisk() -> DiskOverview {
        let rootURL = URL(fileURLWithPath: "/")
        let purgeableKey = URLResourceKey("NSURLVolumePurgeableCapacityKey")
        do {
            let values = try rootURL.resourceValues(forKeys: [
                .volumeNameKey,
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .volumeAvailableCapacityForOpportunisticUsageKey,
                .volumeAvailableCapacityKey,
                purgeableKey
            ])

            let total = Int64(values.volumeTotalCapacity ?? 0)
            let standardAvailable = Int64(values.volumeAvailableCapacity ?? 0)
            let available = values.volumeAvailableCapacityForImportantUsage ?? standardAvailable
            let used = max(0, total - available)

            // Prefer the system-reported purgeable capacity key when available; otherwise fall back
            // to opportunistic-minus-standard available capacity (matching SnapshotManager).
            let purgeable: Int64
            if let directPurgeable = (values.allValues[purgeableKey] as? NSNumber)?.int64Value {
                purgeable = max(0, directPurgeable)
            } else {
                purgeable = SnapshotManager.shared.queryPurgeableSpace(for: rootURL)
            }

            return DiskOverview(
                volumeName: values.volumeName ?? "Macintosh HD",
                totalCapacity: total,
                availableCapacity: available,
                purgeableCapacity: purgeable,
                usedCapacity: used
            )
        } catch {
            return DiskOverview(
                volumeName: "Macintosh HD",
                totalCapacity: 0,
                availableCapacity: 0,
                purgeableCapacity: 0,
                usedCapacity: 0
            )
        }
    }
}
