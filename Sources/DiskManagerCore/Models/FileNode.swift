import Foundation

public final class FileNode: Identifiable, @unchecked Sendable {
    public let id: UUID
    public let url: URL
    public let path: String
    public let name: String
    public var size: Int64
    public let isDirectory: Bool
    public var children: [FileNode]
    public var fileCount: Int
    public let modificationDate: Date?
    public var category: StorageCategory

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        size: Int64 = 0,
        isDirectory: Bool,
        children: [FileNode] = [],
        fileCount: Int = 1,
        modificationDate: Date? = nil,
        category: StorageCategory = .other
    ) {
        self.id = id
        self.url = url
        self.path = url.path
        self.name = name ?? url.lastPathComponent
        self.size = size
        self.isDirectory = isDirectory
        self.children = children
        self.fileCount = fileCount
        self.modificationDate = modificationDate
        self.category = category
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }

    public func sortChildrenBySize() {
        children.sort { $0.size > $1.size }
        for child in children where child.isDirectory {
            child.sortChildrenBySize()
        }
    }

    public func sortedChildren(by sortOption: ExplorerSortOption) -> [FileNode] {
        var regular = children.filter {
            !$0.name.contains("hidden space") && !$0.name.contains("smaller objects")
        }
        let special = children.filter {
            $0.name.contains("hidden space") || $0.name.contains("smaller objects")
        }

        switch sortOption {
        case .sizeDescending:
            regular.sort { $0.size > $1.size }
        case .sizeAscending:
            regular.sort { $0.size < $1.size }
        case .nameAscending:
            regular.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .nameDescending:
            regular.sort { $0.name.localizedStandardCompare($1.name) == .orderedDescending }
        case .dateModifiedDescending:
            regular.sort {
                ($0.modificationDate ?? .distantPast) > ($1.modificationDate ?? .distantPast)
            }
        case .dateModifiedAscending:
            regular.sort {
                ($0.modificationDate ?? .distantPast) < ($1.modificationDate ?? .distantPast)
            }
        }

        return regular + special
    }

    public func calculateAggregateSizes() {
        if isDirectory && !children.isEmpty {
            var total: Int64 = 0
            var count = 0
            for child in children {
                child.calculateAggregateSizes()
                total += child.size
                count += child.fileCount
            }
            self.size = total
            self.fileCount = count
        }
    }

    /// Finds a node by path
    public func findNode(byPath targetPath: String) -> FileNode? {
        if path == targetPath {
            return self
        }
        guard isDirectory else { return nil }
        for child in children {
            if targetPath.hasPrefix(child.path) {
                if let found = child.findNode(byPath: targetPath) {
                    return found
                }
            }
        }
        return nil
    }

    /// Prune small nodes (e.g. < 0.5% of total size) into an "Other small files" bucket for optimal visual rendering
    public func visualNodes(minFraction: Double = 0.01) -> [FileNode] {
        guard isDirectory, size > 0 else { return [] }
        let threshold = Int64(Double(size) * minFraction)
        var significant: [FileNode] = []
        var smallTotalSize: Int64 = 0
        var smallCount = 0

        for child in children {
            if child.size >= threshold {
                significant.append(child)
            } else {
                smallTotalSize += child.size
                smallCount += child.fileCount
            }
        }

        if smallTotalSize > 0 {
            let placeholderUrl = url.appendingPathComponent("• Small Items (\(smallCount))")
            let smallNode = FileNode(
                url: placeholderUrl,
                name: "Other (\(smallCount) small files)",
                size: smallTotalSize,
                isDirectory: false,
                children: [],
                fileCount: smallCount,
                category: .other
            )
            significant.append(smallNode)
        }

        return significant
    }
}
