import Foundation

public struct MountedDrive: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let url: URL
    public let name: String
    public let totalCapacity: Int64
    public let availableCapacity: Int64
    public let usedCapacity: Int64
    public let isRemovable: Bool
    public let isInternal: Bool
    public let fileSystemType: String

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String,
        totalCapacity: Int64,
        availableCapacity: Int64,
        isRemovable: Bool,
        isInternal: Bool,
        fileSystemType: String
    ) {
        self.id = id
        self.url = url
        self.name = name
        self.totalCapacity = totalCapacity
        self.availableCapacity = availableCapacity
        self.usedCapacity = max(0, totalCapacity - availableCapacity)
        self.isRemovable = isRemovable
        self.isInternal = isInternal
        self.fileSystemType = fileSystemType
    }

    public var formattedTotal: String { ByteFormatter.format(totalCapacity) }
    public var formattedAvailable: String { ByteFormatter.format(availableCapacity) }
    public var formattedUsed: String { ByteFormatter.format(usedCapacity) }

    public var usedPercentage: Double {
        guard totalCapacity > 0 else { return 0 }
        return Double(usedCapacity) / Double(totalCapacity)
    }

    public var iconName: String {
        if isRemovable {
            return "externaldrive.fill"
        } else if isInternal {
            return "internaldrive.fill"
        } else {
            return "opticaldiscdrive.fill"
        }
    }

    /// Detects all mounted storage volumes (Internal SSD, USB Flash/Pendrives, External HDDs, SD cards)
    public static func detectMountedDrives() -> [MountedDrive] {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeIsRemovableKey,
            .volumeIsEjectableKey,
            .volumeIsInternalKey,
            .volumeLocalizedFormatDescriptionKey
        ]

        let fileManager = FileManager.default
        let mountedURLs = fileManager.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []

        var drives: [MountedDrive] = []

        for volumeURL in mountedURLs {
            guard let values = try? volumeURL.resourceValues(forKeys: Set(keys)) else { continue }
            let name = values.volumeName ?? volumeURL.lastPathComponent
            let total = Int64(values.volumeTotalCapacity ?? 0)
            guard total > 0 else { continue }

            let available = values.volumeAvailableCapacityForImportantUsage ?? Int64(values.volumeAvailableCapacity ?? 0)
            let isRemovable = (values.volumeIsRemovable ?? false) || (values.volumeIsEjectable ?? false)
            let isInternal = values.volumeIsInternal ?? !isRemovable
            let format = values.volumeLocalizedFormatDescription ?? "APFS"

            // Filter out system virtual mirrors or recovery mounts
            let path = volumeURL.path
            if path == "/System/Volumes/Data" || path == "/System/Volumes/VM" || path == "/System/Volumes/Preboot" || path == "/System/Volumes/Update" {
                continue
            }

            drives.append(MountedDrive(
                url: volumeURL,
                name: name,
                totalCapacity: total,
                availableCapacity: available,
                isRemovable: isRemovable,
                isInternal: isInternal,
                fileSystemType: format
            ))
        }

        // Put internal Macintosh HD first, then external drives
        drives.sort {
            if $0.isInternal != $1.isInternal {
                return $0.isInternal && !$1.isInternal
            }
            return $0.name < $1.name
        }

        return drives
    }
}
