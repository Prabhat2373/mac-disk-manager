import Foundation

public struct ScanProgress: Sendable {
    public let filesScanned: Int
    public let bytesProcessed: Int64
    public let currentPath: String
    public let elapsedTime: TimeInterval
}

public actor FastScanner {
    private var isCancelled = false

    public init() {}

    public func cancel() {
        isCancelled = true
    }

    /// Scans the entire Macintosh HD storage from the root level, accounting for firmlinks,
    /// hidden files, system volumes, and APFS snapshots/hidden space (DaisyDisk style).
    public func scanEntireStorage(
        diskOverview: DiskOverview,
        maxDepth: Int = 4,
        includeHiddenFiles: Bool = true,
        progressHandler: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> FileNode {
        isCancelled = false
        let startTime = Date()
        var scannedCount = 0
        var totalBytes: Int64 = 0

        let rootURL = URL(fileURLWithPath: "/")
        let fileManager = FileManager.default

        // Top-level candidate root directories matching DaisyDisk inspection
        let topLevelCandidates = [
            "/Users",
            "/System",
            "/Library",
            "/Applications",
            "/opt",
            "/private",
            "/usr",
            "/bin",
            "/sbin"
        ]

        var rawChildren: [FileNode] = []

        for candidatePath in topLevelCandidates {
            if isCancelled { throw CancellationError() }
            let candidateURL = URL(fileURLWithPath: candidatePath)
            guard fileManager.fileExists(atPath: candidateURL.path) else { continue }

            let node = try await scanDirectoryNode(
                url: candidateURL,
                currentDepth: 1,
                maxDepth: maxDepth,
                includeHiddenFiles: includeHiddenFiles,
                isRootStorageScan: true,
                startTime: startTime,
                scannedCount: &scannedCount,
                totalBytes: &totalBytes,
                progressHandler: progressHandler
            )
            node.calculateAggregateSizes()
            if node.size > 0 {
                rawChildren.append(node)
            }
        }

        // Also scan root-level hidden files/folders (e.g. .DocumentRevisions-V100, .Spotlight-V100, etc.)
        // Ignoring kernel virtual mounts that loop back to the entire filesystem
        let ignoredKernelVirtualHooks: Set<String> = [
            ".vol", ".nofollow", ".file", ".resolve", "cores", "dev", "Volumes"
        ]

        if includeHiddenFiles {
            if let rootEntries = try? fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
                options: []
            ) {
                for entryURL in rootEntries where entryURL.lastPathComponent.hasPrefix(".") {
                    let name = entryURL.lastPathComponent
                    guard !ignoredKernelVirtualHooks.contains(name) else { continue }

                    if isCancelled { throw CancellationError() }
                    let node = try await scanDirectoryNode(
                        url: entryURL,
                        currentDepth: 1,
                        maxDepth: 2,
                        includeHiddenFiles: includeHiddenFiles,
                        isRootStorageScan: true,
                        startTime: startTime,
                        scannedCount: &scannedCount,
                        totalBytes: &totalBytes,
                        progressHandler: progressHandler
                    )
                    node.calculateAggregateSizes()
                    if node.size > 0 {
                        rawChildren.append(node)
                    }
                }
            }
        }

        // Group into clean DaisyDisk layout
        var significantChildren: [FileNode] = []
        var smallerBytes: Int64 = 0
        var smallerCount = 0

        for child in rawChildren {
            // Keep major system/user folders explicit; group tiny root items (< 20MB)
            let isAlwaysExplicit = ["Users", "System", "Library", "Applications", "opt", "private", "usr"].contains(child.name)
            if !isAlwaysExplicit && child.size < 20_000_000 {
                smallerBytes += child.size
                smallerCount += child.fileCount
            } else {
                significantChildren.append(child)
            }
        }

        if smallerBytes > 0 {
            let smallerNode = FileNode(
                url: URL(fileURLWithPath: "/• smaller objects..."),
                name: "smaller objects...",
                size: smallerBytes,
                isDirectory: false,
                children: [],
                fileCount: smallerCount,
                category: .other
            )
            significantChildren.append(smallerNode)
        }

        // Sort significant children by size descending
        significantChildren.sort { $0.size > $1.size }

        // Account for APFS Hidden Space / Snapshots / System Sealed delta
        let scannedSum = rawChildren.reduce(0) { $0 + $1.size }
        let totalUsedOnDisk = diskOverview.usedCapacity

        if totalUsedOnDisk > scannedSum {
            let hiddenSpaceBytes = totalUsedOnDisk - scannedSum
            let hiddenSpaceNode = FileNode(
                url: URL(fileURLWithPath: "/• hidden space..."),
                name: "hidden space...",
                size: hiddenSpaceBytes,
                isDirectory: false,
                children: [],
                fileCount: 1,
                modificationDate: Date(),
                category: .system
            )
            significantChildren.append(hiddenSpaceNode)
        }

        let entireStorageNode = FileNode(
            url: rootURL,
            name: diskOverview.volumeName.isEmpty ? "Macintosh HD" : diskOverview.volumeName,
            size: totalUsedOnDisk > 0 ? totalUsedOnDisk : scannedSum,
            isDirectory: true,
            children: significantChildren,
            fileCount: scannedCount,
            modificationDate: Date(),
            category: .system
        )

        return entireStorageNode
    }

    /// Fast recursive scan of any directory building an aggregated FileNode tree
    public func scan(
        directoryURL: URL,
        maxDepth: Int = 5,
        includeHiddenFiles: Bool = true,
        progressHandler: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> FileNode {
        isCancelled = false
        let startTime = Date()
        var scannedCount = 0
        var totalBytes: Int64 = 0

        let rootNode = try await scanDirectoryNode(
            url: directoryURL,
            currentDepth: 0,
            maxDepth: maxDepth,
            includeHiddenFiles: includeHiddenFiles,
            isRootStorageScan: false,
            startTime: startTime,
            scannedCount: &scannedCount,
            totalBytes: &totalBytes,
            progressHandler: progressHandler
        )

        rootNode.calculateAggregateSizes()
        rootNode.sortChildrenBySize()
        return rootNode
    }

    private func scanDirectoryNode(
        url: URL,
        currentDepth: Int,
        maxDepth: Int,
        includeHiddenFiles: Bool,
        isRootStorageScan: Bool,
        startTime: Date,
        scannedCount: inout Int,
        totalBytes: inout Int64,
        progressHandler: (@Sendable (ScanProgress) -> Void)?
    ) async throws -> FileNode {
        if isCancelled {
            throw CancellationError()
        }

        let path = url.standardizedFileURL.path

        // Guard against loops or external mounts during root storage scan
        if isRootStorageScan {
            if path == "/dev" || path.hasPrefix("/dev/") {
                return FileNode(url: url, size: 0, isDirectory: false)
            }
            if path == "/Volumes" || path.hasPrefix("/Volumes/") {
                return FileNode(url: url, size: 0, isDirectory: false)
            }
            if path == "/.nofollow" || path.hasPrefix("/.nofollow/") {
                return FileNode(url: url, size: 0, isDirectory: false)
            }
            if path == "/.vol" || path.hasPrefix("/.vol/") {
                return FileNode(url: url, size: 0, isDirectory: false)
            }
            if path == "/.resolve" || path.hasPrefix("/.resolve/") {
                return FileNode(url: url, size: 0, isDirectory: false)
            }
            // In /System/Volumes, avoid /System/Volumes/Data because its contents (/Users, /Applications, etc.)
            // are already scanned at the root level via firmlinks!
            if path == "/System/Volumes/Data" || path.hasPrefix("/System/Volumes/Data/") {
                return FileNode(url: url, size: 0, isDirectory: false)
            }
        }

        let fileManager = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .fileSizeKey,
            .isDirectoryKey,
            .contentModificationDateKey,
            .isSymbolicLinkKey
        ]

        guard let resourceValues = try? url.resourceValues(forKeys: resourceKeys) else {
            return FileNode(url: url, size: 0, isDirectory: false)
        }

        let isDir = resourceValues.isDirectory ?? false
        let isSymLink = resourceValues.isSymbolicLink ?? false
        let modDate = resourceValues.contentModificationDate

        // If it's a symbolic link, don't recurse to avoid circular references
        if isSymLink {
            return FileNode(url: url, size: 0, isDirectory: false, modificationDate: modDate)
        }

        // If it's a file
        if !isDir {
            let fileSize = Int64(resourceValues.fileSize ?? 0)
            scannedCount += 1
            totalBytes += fileSize

            if scannedCount % 150 == 0 {
                let progress = ScanProgress(
                    filesScanned: scannedCount,
                    bytesProcessed: totalBytes,
                    currentPath: url.path,
                    elapsedTime: Date().timeIntervalSince(startTime)
                )
                progressHandler?(progress)
            }

            return FileNode(
                url: url,
                size: fileSize,
                isDirectory: false,
                fileCount: 1,
                modificationDate: modDate,
                category: categorize(url: url)
            )
        }

        // It is a directory
        var childNodes: [FileNode] = []

        // If we hit max depth, calculate shallow size without building deep tree structures
        if currentDepth >= maxDepth {
            let shallowSize = calculateDirectorySizeFast(url: url, count: &scannedCount)
            totalBytes += shallowSize
            return FileNode(
                url: url,
                size: shallowSize,
                isDirectory: true,
                children: [],
                fileCount: 1,
                modificationDate: modDate,
                category: categorize(url: url)
            )
        }

        do {
            let options: FileManager.DirectoryEnumerationOptions = includeHiddenFiles ? [] : [.skipsHiddenFiles]
            let contents = try fileManager.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Array(resourceKeys),
                options: options
            )

            for childURL in contents {
                if isCancelled { throw CancellationError() }

                let childNode = try await scanDirectoryNode(
                    url: childURL,
                    currentDepth: currentDepth + 1,
                    maxDepth: maxDepth,
                    includeHiddenFiles: includeHiddenFiles,
                    isRootStorageScan: isRootStorageScan,
                    startTime: startTime,
                    scannedCount: &scannedCount,
                    totalBytes: &totalBytes,
                    progressHandler: progressHandler
                )
                childNodes.append(childNode)
            }
        } catch {
            // Permission denied - gracefully handled
        }

        return FileNode(
            url: url,
            size: 0,
            isDirectory: true,
            children: childNodes,
            modificationDate: modDate,
            category: categorize(url: url)
        )
    }

    private func calculateDirectorySizeFast(url: URL, count: inout Int) -> Int64 {
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
            options: [] // Include hidden files
        ) else { return 0 }

        var size: Int64 = 0
        for case let fileURL as URL in enumerator {
            if isCancelled { break }
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey]),
               values.isDirectory == false {
                size += Int64(values.fileSize ?? 0)
                count += 1
            }
        }
        return size
    }

    private func categorize(url: URL) -> StorageCategory {
        let path = url.path.lowercased()
        let ext = url.pathExtension.lowercased()

        if path.contains("/caches/") || path.hasSuffix("/caches") {
            return .userCache
        }
        if path.contains("/logs/") || path.hasSuffix("/logs") {
            return .logs
        }
        if path.contains("/.trash") {
            return .trash
        }
        if path.contains("/developer/") || path.contains("deriveddata") || path.contains("node_modules") {
            return .developer
        }
        if ext == "app" || path.contains("/applications/") {
            return .applications
        }
        if path.contains("/downloads/") {
            return .downloads
        }

        let mediaExtensions: Set<String> = [
            "mp4", "mov", "m4v", "avi", "mkv", "mp3", "wav", "aac", "flac", "jpg", "jpeg", "png", "heic", "gif", "raw", "psd"
        ]
        if mediaExtensions.contains(ext) {
            return .media
        }

        let docExtensions: Set<String> = [
            "pdf", "docx", "doc", "pages", "xlsx", "csv", "zip", "tar", "gz", "dmg", "pkg", "7z", "iso"
        ]
        if docExtensions.contains(ext) {
            return .documents
        }

        return .other
    }
}
