import Foundation

public struct CleanableFile: Identifiable, Sendable {
    public let id: UUID
    public let url: URL
    public let path: String
    public let name: String
    public let size: Int64
    public let modificationDate: Date?
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        size: Int64,
        modificationDate: Date? = nil,
        isSelected: Bool = true
    ) {
        self.id = id
        self.url = url
        self.path = url.path
        self.name = name ?? url.lastPathComponent
        self.size = size
        self.modificationDate = modificationDate
        self.isSelected = isSelected
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }
}

public struct JunkItem: Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let description: String
    public let category: StorageCategory
    public let safetyLevel: SafetyLevel
    public var files: [CleanableFile]
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        description: String,
        category: StorageCategory,
        safetyLevel: SafetyLevel,
        files: [CleanableFile] = [],
        isSelected: Bool = true
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.category = category
        self.safetyLevel = safetyLevel
        self.files = files
        self.isSelected = isSelected
    }

    public var totalSize: Int64 {
        files.reduce(0) { $0 + $1.size }
    }

    public var selectedSize: Int64 {
        files.filter(\.isSelected).reduce(0) { $0 + $1.size }
    }

    public var fileCount: Int {
        files.count
    }

    public var formattedTotalSize: String {
        ByteFormatter.format(totalSize)
    }

    public var formattedSelectedSize: String {
        ByteFormatter.format(selectedSize)
    }
}
