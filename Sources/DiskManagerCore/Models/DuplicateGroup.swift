import Foundation

public struct DuplicateFile: Identifiable, Sendable {
    public let id: UUID
    public let url: URL
    public let path: String
    public let name: String
    public let size: Int64
    public let modificationDate: Date?
    public var isMarkedForDeletion: Bool

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        size: Int64,
        modificationDate: Date? = nil,
        isMarkedForDeletion: Bool = false
    ) {
        self.id = id
        self.url = url
        self.path = url.path
        self.name = name ?? url.lastPathComponent
        self.size = size
        self.modificationDate = modificationDate
        self.isMarkedForDeletion = isMarkedForDeletion
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }
}

public struct DuplicateGroup: Identifiable, Sendable {
    public let id: UUID
    public let fileHash: String
    public let singleFileSize: Int64
    public var files: [DuplicateFile]

    public init(
        id: UUID = UUID(),
        fileHash: String,
        singleFileSize: Int64,
        files: [DuplicateFile]
    ) {
        self.id = id
        self.fileHash = fileHash
        self.singleFileSize = singleFileSize
        self.files = files
    }

    public var totalGroupSize: Int64 {
        singleFileSize * Int64(files.count)
    }

    public var reclaimableSize: Int64 {
        let markedCount = files.filter(\.isMarkedForDeletion).count
        return singleFileSize * Int64(markedCount)
    }

    public var formattedReclaimable: String {
        ByteFormatter.format(reclaimableSize)
    }

    public var formattedSingleSize: String {
        ByteFormatter.format(singleFileSize)
    }
}
