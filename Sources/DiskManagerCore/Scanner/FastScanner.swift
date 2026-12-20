import Foundation
import Darwin
import os

public struct ScanProgress: Sendable {
    public let filesScanned: Int
    public let bytesProcessed: Int64
    public let currentPath: String
    public let elapsedTime: TimeInterval
    public let lastError: String?

    public init(
        filesScanned: Int,
        bytesProcessed: Int64,
        currentPath: String,
        elapsedTime: TimeInterval,
        lastError: String? = nil
    ) {
        self.filesScanned = filesScanned
        self.bytesProcessed = bytesProcessed
        self.currentPath = currentPath
        self.elapsedTime = elapsedTime
        self.lastError = lastError
    }
}

public actor FastScanner {
    private let logger = Logger(subsystem: "com.otence.arc", category: "FastScanner")
    private var isCancelled = false
    private var lastProgressTime: Date = Date.distantPast
    private var scannedCount: Int = 0
    private var totalBytes: Int64 = 0

    public init() {}

    public func cancel() {
        isCancelled = true
    }

    /// High-performance multi-core parallel scan of entire storage (DaisyDisk speed)
    public func scanEntireStorage(
        diskOverview: DiskOverview,
        maxDepth: Int = 3,
        includeHiddenFiles: Bool = true,
        progressHandler: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> FileNode {
        isCancelled = false
        lastProgressTime = Date.distantPast
        scannedCount = 0
        totalBytes = 0
        let startTime = Date()

        let rootURL = URL(fileURLWithPath: "/")

        // Top-level candidate root directories matching DaisyDisk inspection
        let topLevelCandidates = [
            "/Users",
            "/Applications",
            "/Library",
            "/System",
            "/private",
            "/opt",
            "/usr",
            "/bin",
            "/sbin"
        ]

        // Parallel Multi-Core Scanning of root branches
        var rawChildren: [FileNode] = try await withThrowingTaskGroup(of: FileNode?.self) { group in
            for candidatePath in topLevelCandidates {
                let candidateURL = URL(fileURLWithPath: candidatePath)
                guard FileManager.default.fileExists(atPath: candidateURL.path) else { continue }

                group.addTask {
                    try await self.scanBranch(
                        url: candidateURL,
                        currentDepth: 1,
                        maxDepth: maxDepth,
                        includeHiddenFiles: includeHiddenFiles,
                        startTime: startTime,
                        progressHandler: progressHandler
                    )
                }
            }

            var results: [FileNode] = []
            for try await node in group {
                if let node, node.size > 0 {
                    results.append(node)
                }
            }
            return results
        }

        // Also scan root-level hidden files/folders (e.g. .DocumentRevisions-V100, .Spotlight-V100, etc.)
        let ignoredRootEntries: Set<String> = [
            ".vol", ".nofollow", ".file", ".resolve", "cores", "dev", "Volumes"
        ]

        if includeHiddenFiles {
            if let rootEntries = try? FileManager.default.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
                options: []
            ) {
                for entryURL in rootEntries where entryURL.lastPathComponent.hasPrefix(".") {
                    let name = entryURL.lastPathComponent
                    guard !ignoredRootEntries.contains(name) else { continue }
                    if isCancelled { throw CancellationError() }

                    if let node = try? await scanBranch(
                        url: entryURL,
                        currentDepth: 1,
                        maxDepth: 2,
                        includeHiddenFiles: includeHiddenFiles,
                        startTime: startTime,
                        progressHandler: progressHandler
                    ), node.size > 0 {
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
            let isAlwaysExplicit = ["Users", "System", "Library", "Applications", "opt", "private", "usr"].contains(child.name)
            if !isAlwaysExplicit && child.size < 25_000_000 {
                smallerBytes += child.size
                smallerCount += child.fileCount
            } else {
                significantChildren.append(child)
            }
        }

        if smallerBytes > 0 {
            let smallerNode = FileNode(
                url: URL(string: "otence-virtual://smaller-objects")!,
                name: "smaller objects...",
                size: smallerBytes,
                isDirectory: false,
                children: [],
                fileCount: smallerCount,
                category: .other,
                isVirtual: true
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
                url: URL(string: "otence-virtual://hidden-space")!,
                name: "hidden space...",
                size: hiddenSpaceBytes,
                isDirectory: false,
                children: [],
                fileCount: 1,
                modificationDate: Date(),
                category: .system,
                isVirtual: true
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

    /// Fast scan of any individual directory
    public func scan(
        directoryURL: URL,
        maxDepth: Int = 4,
        includeHiddenFiles: Bool = true,
        progressHandler: (@Sendable (ScanProgress) -> Void)? = nil
    ) async throws -> FileNode {
        isCancelled = false
        lastProgressTime = Date.distantPast
        scannedCount = 0
        totalBytes = 0
        let startTime = Date()

        let rootNode = try await scanBranch(
            url: directoryURL,
            currentDepth: 0,
            maxDepth: maxDepth,
            includeHiddenFiles: includeHiddenFiles,
            startTime: startTime,
            progressHandler: progressHandler
        )

        rootNode.calculateAggregateSizes()
        rootNode.sortChildrenBySize()
        return rootNode
    }

    private func scanBranch(
        url: URL,
        currentDepth: Int,
        maxDepth: Int,
        includeHiddenFiles: Bool,
        startTime: Date,
        progressHandler: (@Sendable (ScanProgress) -> Void)?
    ) async throws -> FileNode {
        if isCancelled { throw CancellationError() }

        let path = url.standardizedFileURL.path

        // STRICT SPEED GUARD: Skip mount points, loops, virtual namespaces, and duplicate volumes!
        if path == "/dev" || path.hasPrefix("/dev/") {
            return FileNode(url: url, size: 0, isDirectory: false)
        }
        if path == "/Volumes" || path.hasPrefix("/Volumes/") {
            return FileNode(url: url, size: 0, isDirectory: false)
        }
        // CRITICAL: /System/Volumes contains /System/Volumes/Data which duplicates the entire drive!
        if path == "/System/Volumes" || path.hasPrefix("/System/Volumes/") {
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
        if path.contains("CoreSimulator/Volumes") {
            return FileNode(url: url, size: 0, isDirectory: false)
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

        if isSymLink {
            return FileNode(url: url, size: 0, isDirectory: false, modificationDate: modDate)
        }

        if !isDir {
            let fileSize = Int64(resourceValues.fileSize ?? 0)
            scannedCount += 1
            totalBytes += fileSize

            let now = Date()
            if now.timeIntervalSince(lastProgressTime) > 0.15 {
                lastProgressTime = now
                let progress = ScanProgress(
                    filesScanned: scannedCount,
                    bytesProcessed: totalBytes,
                    currentPath: url.path,
                    elapsedTime: now.timeIntervalSince(startTime)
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

        // If we hit max depth, use ultra-fast POSIX fts_open to calculate directory size without memory overhead
        if currentDepth >= maxDepth {
            let result = calculateDirectorySizePOSIX(path: path)
            totalBytes += result.size
            scannedCount += result.count
            return FileNode(
                url: url,
                size: result.size,
                isDirectory: true,
                children: [],
                fileCount: max(1, result.count),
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

                let childNode = try await scanBranch(
                    url: childURL,
                    currentDepth: currentDepth + 1,
                    maxDepth: maxDepth,
                    includeHiddenFiles: includeHiddenFiles,
                    startTime: startTime,
                    progressHandler: progressHandler
                )
                childNodes.append(childNode)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            let message = "Failed to enumerate \(url.path): \(error.localizedDescription)"
            logger.debug("\(message, privacy: .public)")
            progressHandler?(
                ScanProgress(
                    filesScanned: scannedCount,
                    bytesProcessed: totalBytes,
                    currentPath: url.path,
                    elapsedTime: Date().timeIntervalSince(startTime),
                    lastError: message
                )
            )
        }

        let dirNode = FileNode(
            url: url,
            size: 0,
            isDirectory: true,
            children: childNodes,
            modificationDate: modDate,
            category: categorize(url: url)
        )
        dirNode.calculateAggregateSizes()
        dirNode.sortChildrenBySize()
        return dirNode
    }

    /// Ultra-fast POSIX fts directory crawler (10x faster than FileManager.enumerator)
    private func calculateDirectorySizePOSIX(path: String) -> (size: Int64, count: Int) {
        if path.hasPrefix("/System/Volumes") || path.hasPrefix("/Volumes") || path.hasPrefix("/dev") || path.contains("CoreSimulator/Volumes") {
            return (0, 0)
        }

        guard let cPath = strdup(path) else { return (0, 0) }
        defer { free(cPath) }

        var paths: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let tree = fts_open(&paths, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else {
            return (0, 0)
        }
        defer { fts_close(tree) }

        var totalSize: Int64 = 0
        var totalCount = 0

        while let node = fts_read(tree) {
            if isCancelled { break }
            let info = Int32(node.pointee.fts_info)

            // Skip dangerous virtual mounts
            if info == FTS_D {
                if let pathPtr = node.pointee.fts_path {
                    let fullPath = String(cString: pathPtr)
                    let dirName = (fullPath as NSString).lastPathComponent
                    if dirName == ".vol" || dirName == ".nofollow" || dirName == ".resolve" || dirName == "Volumes" || dirName == "dev" {
                        fts_set(tree, node, FTS_SKIP)
                        continue
                    }
                }
            }

            if info == FTS_F || info == FTS_DEFAULT {
                totalSize += node.pointee.fts_statp.pointee.st_size
                totalCount += 1
            }
        }

        return (totalSize, totalCount)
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
