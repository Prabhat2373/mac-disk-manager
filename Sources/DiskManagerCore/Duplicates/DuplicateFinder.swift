import Foundation
import CryptoKit

public actor DuplicateFinder {
    private var isCancelled = false

    public init() {}

    public func cancel() {
        isCancelled = true
    }

    /// Scans a directory for duplicate files using a 3-stage filter (Size -> Header Hash -> Full Hash)
    public func findDuplicates(
        in directoryURL: URL,
        minFileSize: Int64 = 100_000, // 100 KB min to avoid trivial files
        progressHandler: (@Sendable (String) -> Void)? = nil
    ) async -> [DuplicateGroup] {
        isCancelled = false
        progressHandler?("Indexing files by size...")

        // Stage 1: Collect files grouped by size
        let filesBySize = indexFilesBySize(in: directoryURL, minFileSize: minFileSize)

        // Filter out unique file sizes
        let candidateGroups = filesBySize.filter { $0.value.count > 1 }
        progressHandler?("Found \(candidateGroups.count) candidate size groups. Analyzing headers...")

        var duplicateGroups: [DuplicateGroup] = []

        // Stage 2 & 3: Prefix hash & full hash verification
        for (_, urls) in candidateGroups {
            if isCancelled { break }

            var prefixGroups: [String: [URL]] = [:]
            for url in urls {
                if let prefixHash = computePrefixHash(url: url) {
                    prefixGroups[prefixHash, default: []].append(url)
                }
            }

            for (_, prefixUrls) in prefixGroups where prefixUrls.count > 1 {
                if isCancelled { break }

                var fullHashGroups: [String: [URL]] = [:]
                for url in prefixUrls {
                    if let fullHash = computeFullHash(url: url) {
                        fullHashGroups[fullHash, default: []].append(url)
                    }
                }

                for (hash, matchingUrls) in fullHashGroups where matchingUrls.count > 1 {
                    let firstSize = (try? matchingUrls[0].resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                    var duplicateFiles: [DuplicateFile] = []

                    for (index, matchURL) in matchingUrls.enumerated() {
                        let modDate = (try? matchURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                        duplicateFiles.append(DuplicateFile(
                            url: matchURL,
                            name: matchURL.lastPathComponent,
                            size: Int64(firstSize),
                            modificationDate: modDate,
                            // Suggest keeping the first/original file, mark others for deletion
                            isMarkedForDeletion: index > 0,
                            isOriginal: index == 0
                        ))
                    }

                    duplicateGroups.append(DuplicateGroup(
                        fileHash: hash,
                        singleFileSize: Int64(firstSize),
                        files: duplicateFiles
                    ))
                }
            }
        }

        // Sort by largest reclaimable space
        duplicateGroups.sort { $0.reclaimableSize > $1.reclaimableSize }
        return duplicateGroups
    }

    private func indexFilesBySize(in directoryURL: URL, minFileSize: Int64) -> [Int64: [URL]] {
        var sizeMap: [Int64: [URL]] = [:]
        let fileManager = FileManager.default

        guard let enumerator = fileManager.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return sizeMap }

        for case let fileURL as URL in enumerator {
            if isCancelled { break }
            guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == false,
                  values.isSymbolicLink == false,
                  let size = values.fileSize,
                  Int64(size) >= minFileSize
            else { continue }

            sizeMap[Int64(size), default: []].append(fileURL)
        }

        return sizeMap
    }

    private func computePrefixHash(url: URL, prefixLength: Int = 4096) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        guard let data = try? handle.read(upToCount: prefixLength), !data.isEmpty else { return nil }
        let digest = SHA256.hash(data: data)
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }

    private func computeFullHash(url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        var hasher = SHA256()
        let bufferSize = 65536 // 64KB buffer

        while let data = try? handle.read(upToCount: bufferSize), !data.isEmpty {
            if isCancelled { return nil }
            hasher.update(data: data)
        }

        let digest = hasher.finalize()
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }
}
