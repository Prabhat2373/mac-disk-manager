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

    /// Fast recursive scan of a directory building an aggregated FileNode tree
    public func scan(
        directoryURL: URL,
        maxDepth: Int = 5,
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
        startTime: Date,
        scannedCount: inout Int,
        totalBytes: inout Int64,
        progressHandler: (@Sendable (ScanProgress) -> Void)?
    ) async throws -> FileNode {
        if isCancelled {
            throw CancellationError()
        }

        let fileManager = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .fileSizeKey,
            .isDirectoryKey,
            .contentModificationDateKey,
            .isPackageKey,
            .isSymbolicLinkKey
        ]

        guard let resourceValues = try? url.resourceValues(forKeys: resourceKeys) else {
            return FileNode(url: url, size: 0, isDirectory: false)
        }

        let isDir = resourceValues.isDirectory ?? false
        let isSymLink = resourceValues.isSymbolicLink ?? false
        let modDate = resourceValues.contentModificationDate

        // If it's a symbolic link, don't recurse to avoid infinite loops
        if isSymLink {
            return FileNode(url: url, size: 0, isDirectory: false, modificationDate: modDate)
        }

        // If it's a file or a package treated as a single item
        if !isDir {
            let fileSize = Int64(resourceValues.fileSize ?? 0)
            scannedCount += 1
            totalBytes += fileSize

            if scannedCount % 100 == 0 {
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

        // If we hit max depth, calculate size of directory contents without deep tree nesting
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
            let contents = try fileManager.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsHiddenFiles]
            )

            for childURL in contents {
                if isCancelled { throw CancellationError() }

                let childNode = try await scanDirectoryNode(
                    url: childURL,
                    currentDepth: currentDepth + 1,
                    maxDepth: maxDepth,
                    startTime: startTime,
                    scannedCount: &scannedCount,
                    totalBytes: &totalBytes,
                    progressHandler: progressHandler
                )
                childNodes.append(childNode)
            }
        } catch {
            // Permission denied or unreadable directory - return empty folder node gracefully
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
            options: [.skipsHiddenFiles]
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

        // Media extensions
        let mediaExtensions: Set<String> = [
            "mp4", "mov", "m4v", "avi", "mkv", "mp3", "wav", "aac", "flac", "jpg", "jpeg", "png", "heic", "gif", "raw", "psd"
        ]
        if mediaExtensions.contains(ext) {
            return .media
        }

        // Documents & Archives
        let docExtensions: Set<String> = [
            "pdf", "docx", "doc", "pages", "xlsx", "csv", "zip", "tar", "gz", "dmg", "pkg", "7z", "iso"
        ]
        if docExtensions.contains(ext) {
            return .documents
        }

        return .other
    }
}
