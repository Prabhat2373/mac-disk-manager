import Foundation

public actor AppUninstaller {
    public init() {}

    /// Scans installed applications in /Applications and ~/Applications
    public func scanInstalledApplications() async -> [InstalledApp] {
        let appDirectories = [
            URL(fileURLWithPath: "/Applications"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]

        var apps: [InstalledApp] = []

        for dir in appDirectories {
            guard let contents = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for itemURL in contents where itemURL.pathExtension.lowercased() == "app" {
                if let appInfo = inspectApplication(at: itemURL) {
                    apps.append(appInfo)
                }
            }
        }

        // Sort by total size descending
        apps.sort { $0.totalSize > $1.totalSize }
        return apps
    }

    private func inspectApplication(at appURL: URL) -> InstalledApp? {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        guard FileManager.default.fileExists(atPath: plistURL.path),
              let plistData = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else {
            return nil
        }

        let name = (plist["CFBundleDisplayName"] as? String) ??
                   (plist["CFBundleName"] as? String) ??
                   appURL.deletingPathExtension().lastPathComponent
        let bundleID = plist["CFBundleIdentifier"] as? String
        let version = (plist["CFBundleShortVersionString"] as? String) ?? (plist["CFBundleVersion"] as? String)

        let binarySize = calculateAppSize(appURL)
        let residuals = scanResidualsForApp(name: name, bundleID: bundleID)

        return InstalledApp(
            name: name,
            bundleIdentifier: bundleID,
            version: version,
            appURL: appURL,
            binarySize: binarySize,
            residualFiles: residuals
        )
    }

    private func scanResidualsForApp(name: String, bundleID: String?) -> [AppResidualFile] {
        var residuals: [AppResidualFile] = []
        let home = FileManager.default.homeDirectoryForCurrentUser
        let library = home.appendingPathComponent("Library")

        // Search locations
        let candidateTargets: [(subpath: String, locationDesc: String, matchByID: Bool, matchByName: Bool)] = [
            ("Application Support", "Application Data", true, true),
            ("Caches", "Cache Files", true, true),
            ("Preferences", "Preferences (.plist)", true, false),
            ("Saved Application State", "Saved Window State", true, false),
            ("WebKit", "WebKit Data", true, false),
            ("HTTPStorages", "HTTP Cookies & Storage", true, false),
            ("Logs", "App Logs", true, true),
            ("Containers", "App Sandbox Container", true, false)
        ]

        for target in candidateTargets {
            let targetDir = library.appendingPathComponent(target.subpath)
            guard FileManager.default.fileExists(atPath: targetDir.path) else { continue }

            if let bid = bundleID, target.matchByID {
                // Exact bundle ID match or extension match
                let candidateURL = targetDir.appendingPathComponent(bid)
                checkAndAppend(candidateURL, locationDesc: target.locationDesc, into: &residuals)

                // e.g. Preferences/com.example.app.plist
                let plistURL = targetDir.appendingPathComponent("\(bid).plist")
                checkAndAppend(plistURL, locationDesc: target.locationDesc, into: &residuals)

                // e.g. Saved Application State/com.example.app.savedState
                let savedStateURL = targetDir.appendingPathComponent("\(bid).savedState")
                checkAndAppend(savedStateURL, locationDesc: target.locationDesc, into: &residuals)
            }

            if target.matchByName {
                let nameURL = targetDir.appendingPathComponent(name)
                checkAndAppend(nameURL, locationDesc: target.locationDesc, into: &residuals)
            }
        }

        // Search LaunchAgents for auto-launch plists
        let launchAgentsDir = library.appendingPathComponent("LaunchAgents")
        if let agentFiles = try? FileManager.default.contentsOfDirectory(at: launchAgentsDir, includingPropertiesForKeys: nil) {
            for agentURL in agentFiles {
                let fileName = agentURL.lastPathComponent.lowercased()
                if let bid = bundleID, fileName.contains(bid.lowercased()) {
                    checkAndAppend(agentURL, locationDesc: "Background Launch Agent", into: &residuals)
                }
            }
        }

        return residuals
    }

    private func checkAndAppend(_ url: URL, locationDesc: String, into list: inout [AppResidualFile]) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        // Ensure no duplicates in the list
        guard !list.contains(where: { $0.path == url.path }) else { return }

        let size = calculateAppSize(url)
        list.append(AppResidualFile(
            url: url,
            name: url.lastPathComponent,
            size: size,
            locationDescription: locationDesc
        ))
    }

    private func calculateAppSize(_ url: URL) -> Int64 {
        let fileManager = FileManager.default
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }

        if !isDir.boolValue {
            return Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
        }

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey],
            options: []
        ) else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey]),
               values.isDirectory == false {
                total += Int64(values.fileSize ?? 0)
            }
        }
        return total
    }
}
