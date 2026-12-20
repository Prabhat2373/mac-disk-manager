import Foundation

public final class FileNode: Identifiable, @unchecked Sendable {
    public let id: UUID
    public let url: URL
    public let path: String
    public let name: String
    public let isDirectory: Bool
    public let modificationDate: Date?
    public let isVirtual: Bool

    private let lock = NSLock()
    private var _size: Int64
    private var _children: [FileNode]
    private var _fileCount: Int
    private var _category: StorageCategory

    public var size: Int64 {
        get { lock.withLock { _size } }
        set { lock.withLock { _size = newValue } }
    }

    public var children: [FileNode] {
        get { lock.withLock { _children } }
        set { lock.withLock { _children = newValue } }
    }

    public var fileCount: Int {
        get { lock.withLock { _fileCount } }
        set { lock.withLock { _fileCount = newValue } }
    }

    public var category: StorageCategory {
        get { lock.withLock { _category } }
        set { lock.withLock { _category = newValue } }
    }

    public init(
        id: UUID = UUID(),
        url: URL,
        name: String? = nil,
        size: Int64 = 0,
        isDirectory: Bool,
        children: [FileNode] = [],
        fileCount: Int = 1,
        modificationDate: Date? = nil,
        category: StorageCategory = .other,
        isVirtual: Bool = false
    ) {
        self.id = id
        self.url = url
        self.path = url.isFileURL ? url.path : ""
        self.name = name ?? url.lastPathComponent
        self._size = size
        self.isDirectory = isDirectory
        self._children = children
        self._fileCount = fileCount
        self.modificationDate = modificationDate
        self._category = category
        self.isVirtual = isVirtual
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }

    public func sortChildrenBySize() {
        let sorted = lock.withLock {
            _children.sort { $0.size > $1.size }
            return _children
        }
        for child in sorted where child.isDirectory {
            child.sortChildrenBySize()
        }
    }

    public func sortedChildren(by sortOption: ExplorerSortOption) -> [FileNode] {
        let snapshot = lock.withLock { _children }
        var regular = snapshot.filter {
            !$0.isVirtual && !$0.name.contains("hidden space") && !$0.name.contains("smaller objects")
        }
        let special = snapshot.filter {
            $0.isVirtual || $0.name.contains("hidden space") || $0.name.contains("smaller objects")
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
        let snapshot = lock.withLock { _children }
        if isDirectory && !snapshot.isEmpty {
            var total: Int64 = 0
            var count = 0
            for child in snapshot {
                child.calculateAggregateSizes()
                total += child.size
                count += child.fileCount
            }
            lock.withLock {
                _size = total
                _fileCount = count
            }
        }
    }

    /// Finds a node by path
    public func findNode(byPath targetPath: String) -> FileNode? {
        guard !isVirtual else { return nil }
        if path == targetPath {
            return self
        }
        guard isDirectory else { return nil }
        let snapshot = lock.withLock { _children }
        for child in snapshot {
            if !child.isVirtual, targetPath.hasPrefix(child.path) {
                if let found = child.findNode(byPath: targetPath) {
                    return found
                }
            }
        }
        return nil
    }

    /// Prune small nodes (e.g. < 0.5% of total size) into an "Other small files" bucket for optimal visual rendering
    public func visualNodes(minFraction: Double = 0.01) -> [FileNode] {
        let (currentSize, snapshot) = lock.withLock { (_size, _children) }
        guard isDirectory, currentSize > 0 else { return [] }
        let threshold = Int64(Double(currentSize) * minFraction)
        var significant: [FileNode] = []
        var smallTotalSize: Int64 = 0
        var smallCount = 0

        for child in snapshot {
            if child.size >= threshold {
                significant.append(child)
            } else {
                smallTotalSize += child.size
                smallCount += child.fileCount
            }
        }

        if smallTotalSize > 0 {
            let bucketID = UUID()
            let virtualURL = URL(string: "otence-virtual://small-items/\(bucketID.uuidString)")!
            let smallNode = FileNode(
                id: bucketID,
                url: virtualURL,
                name: "Other (\(smallCount) small files)",
                size: smallTotalSize,
                isDirectory: false,
                children: [],
                fileCount: smallCount,
                category: .other,
                isVirtual: true
            )
            significant.append(smallNode)
        }

        return significant
    }
}
