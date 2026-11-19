import Foundation
import AppKit

public struct LostFileItem: Identifiable, Sendable, Hashable {
    public let id: UUID
    public let name: String
    public let path: String
    public let size: Int64
    public let dateModified: Date
    public let sourceVault: String
    public let recoveryType: String
    public let iconName: String

    public init(
        id: UUID = UUID(),
        name: String,
        path: String,
        size: Int64,
        dateModified: Date,
        sourceVault: String,
        recoveryType: String,
        iconName: String = "doc.fill"
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.size = size
        self.dateModified = dateModified
        self.sourceVault = sourceVault
        self.recoveryType = recoveryType
        self.iconName = iconName
    }

    public var formattedSize: String {
        ByteFormatter.format(size)
    }

    public var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: dateModified)
    }
}

public actor LostFileScanner {
    public static let shared = LostFileScanner()

    public init() {}

    /// Scans macOS application auto-save vaults, crash recovery caches, and orphaned project drafts
    public func scanUnsavedVaults() async -> [LostFileItem] {
        var results: [LostFileItem] = []
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser

        // Target locations where macOS & major apps hide recoverable unsaved work
        let targetLocations: [(path: String, vaultName: String, type: String, icon: String)] = [
            (
                path: home.appendingPathComponent("Library/Autosave Information").path,
                vaultName: "macOS System AutoSave Vault",
                type: "Unsaved Document",
                icon: "clock.arrow.2.circlepath"
            ),
            (
                path: home.appendingPathComponent("Library/Containers/com.microsoft.Word/Data/Library/Preferences/AutoRecovery").path,
                vaultName: "Microsoft Word AutoRecovery",
                type: "Word Document Draft",
                icon: "doc.text.fill"
            ),
            (
                path: home.appendingPathComponent("Library/Containers/com.microsoft.Excel/Data/Library/Preferences/AutoRecovery").path,
                vaultName: "Microsoft Excel AutoRecovery",
                type: "Excel Spreadsheet Draft",
                icon: "tablecells.fill"
            ),
            (
                path: home.appendingPathComponent("Library/Containers/com.microsoft.Powerpoint/Data/Library/Preferences/AutoRecovery").path,
                vaultName: "PowerPoint AutoRecovery",
                type: "Presentation Draft",
                icon: "rectangle.inset.filled.and.person.filled"
            ),
            (
                path: home.appendingPathComponent("Library/Containers/com.apple.iWork.Pages/Data/Library/Autosave Information").path,
                vaultName: "Apple Pages AutoSave",
                type: "Pages Draft",
                icon: "doc.richtext.fill"
            ),
            (
                path: home.appendingPathComponent("Library/Containers/com.apple.iWork.Keynote/Data/Library/Autosave Information").path,
                vaultName: "Apple Keynote AutoSave",
                type: "Keynote Draft",
                icon: "play.rectangle.fill"
            ),
            (
                path: home.appendingPathComponent("Library/Application Support/Adobe").path,
                vaultName: "Adobe Auto-Recovery",
                type: "Creative Cloud Asset",
                icon: "photo.on.rectangle.angled"
            ),
            (
                path: home.appendingPathComponent("Downloads").path,
                vaultName: "Incomplete Downloads",
                type: "Partial Download File",
                icon: "arrow.down.doc.fill"
            )
        ]

        for loc in targetLocations {
            guard fileManager.fileExists(atPath: loc.path) else { continue }

            if loc.vaultName == "Incomplete Downloads" {
                // Look for .crdownload, .part, .download files
                if let contents = try? fileManager.contentsOfDirectory(atPath: loc.path) {
                    for item in contents {
                        if item.hasSuffix(".download") || item.hasSuffix(".crdownload") || item.hasSuffix(".part") {
                            let fullPath = (loc.path as NSString).appendingPathComponent(item)
                            if let attrs = try? fileManager.attributesOfItem(atPath: fullPath),
                               let size = attrs[.size] as? Int64, size > 1024,
                               let date = attrs[.modificationDate] as? Date {
                                results.append(LostFileItem(
                                    name: item,
                                    path: fullPath,
                                    size: size,
                                    dateModified: date,
                                    sourceVault: loc.vaultName,
                                    recoveryType: loc.type,
                                    iconName: loc.icon
                                ))
                            }
                        }
                    }
                }
            } else {
                let items = enumerateDirectory(path: loc.path, vaultName: loc.vaultName, type: loc.type, icon: loc.icon)
                results.append(contentsOf: items)
            }
        }

        return results.sorted { $0.dateModified > $1.dateModified }
    }

    private nonisolated func enumerateDirectory(path: String, vaultName: String, type: String, icon: String) -> [LostFileItem] {
        var items: [LostFileItem] = []
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: URL(fileURLWithPath: path),
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        ) else { return [] }

        while let fileURL = enumerator.nextObject() as? URL {
            guard let vals = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]),
                  vals.isRegularFile == true,
                  let size = vals.fileSize, size > 512,
                  let date = vals.contentModificationDate
            else { continue }

            let name = fileURL.lastPathComponent
            if name.hasPrefix(".") || name.hasSuffix(".plist") { continue }

            items.append(LostFileItem(
                name: name,
                path: fileURL.path,
                size: Int64(size),
                dateModified: date,
                sourceVault: vaultName,
                recoveryType: type,
                iconName: icon
            ))
        }
        return items
    }

    /// Recovers a lost/draft file to the user's Desktop or custom directory
    public func recoverFile(item: LostFileItem, destinationFolder: URL? = nil) async throws -> URL {
        let destDir = destinationFolder ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/OtenceArc_Recovered")
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)

        let targetURL = destDir.appendingPathComponent(item.name)
        let sourceURL = URL(fileURLWithPath: item.path)

        // If target file already exists, create unique name
        var finalURL = targetURL
        var counter = 1
        while FileManager.default.fileExists(atPath: finalURL.path) {
            let baseName = (item.name as NSString).deletingPathExtension
            let ext = (item.name as NSString).pathExtension
            let newName = ext.isEmpty ? "\(baseName)_\(counter)" : "\(baseName)_\(counter).\(ext)"
            finalURL = destDir.appendingPathComponent(newName)
            counter += 1
        }

        try FileManager.default.copyItem(at: sourceURL, to: finalURL)
        return finalURL
    }
}
