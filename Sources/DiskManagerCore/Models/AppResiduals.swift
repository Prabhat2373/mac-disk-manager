import Foundation

public struct AppResidualFile: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let url: URL
    public let path: String
    public let name: String
    public let size: Int64
    public let locationDescription: String
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        size: Int64,
        locationDescription: String,
        isSelected: Bool = true
    ) {
        self.id = id
        self.url = url
        self.path = url.path
        self.name = name ?? url.lastPathComponent
        self.size = size
        self.locationDescription = locationDescription
        self.isSelected = isSelected
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func == (lhs: AppResidualFile, rhs: AppResidualFile) -> Bool {
        lhs.id == rhs.id
    }
}

public struct InstalledApp: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let name: String
    public let bundleIdentifier: String?
    public let version: String?
    public let appURL: URL
    public let binarySize: Int64
    public var residualFiles: [AppResidualFile]
    public var isSelected: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        bundleIdentifier: String?,
        version: String?,
        appURL: URL,
        binarySize: Int64,
        residualFiles: [AppResidualFile] = [],
        isSelected: Bool = false
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.appURL = appURL
        self.binarySize = binarySize
        self.residualFiles = residualFiles
        self.isSelected = isSelected
    }

    public var totalSize: Int64 {
        binarySize + residualFiles.reduce(0) { $0 + $1.size }
    }

    public var totalResidualSize: Int64 {
        residualFiles.reduce(0) { $0 + $1.size }
    }

    public var formattedTotalSize: String {
        ByteFormatter.format(totalSize)
    }

    public var formattedResidualSize: String {
        ByteFormatter.format(totalResidualSize)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func == (lhs: InstalledApp, rhs: InstalledApp) -> Bool {
        lhs.id == rhs.id
    }
}
