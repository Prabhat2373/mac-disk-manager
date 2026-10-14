import SwiftUI
import DiskManagerCore

public enum NavigationTab: String, CaseIterable, Identifiable {
    case explorer = "Storage Explorer"
    case cleaner = "Smart Cleaner"
    case uninstaller = "App Uninstaller"
    case developer = "Developer Tools"
    case duplicates = "Duplicate Finder"
    case settings = "Licensing & About"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .explorer: return "chart.pie.fill"
        case .cleaner: return "sparkles"
        case .uninstaller: return "trash.circle.fill"
        case .developer: return "hammer.fill"
        case .duplicates: return "square.on.square.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

@MainActor
public final class AppState: ObservableObject {
    @Published public var currentTab: NavigationTab = .cleaner
    @Published public var diskOverview: DiskOverview = DiskOverview.currentSystemDisk()

    // Explorer State
    @Published public var isScanningExplorer = false
    @Published public var explorerRootNode: FileNode?
    @Published public var currentExplorationNode: FileNode?
    @Published public var breadcrumbTrail: [FileNode] = []
    @Published public var explorerProgress: ScanProgress?

    // Smart Cleaner State
    @Published public var isScanningCleaner = false
    @Published public var junkItems: [JunkItem] = []
    @Published public var isCleaning = false
    @Published public var lastCleanResult: DeletionResult?
    @Published public var showCleanSuccessModal = false

    // App Uninstaller State
    @Published public var isScanningApps = false
    @Published public var installedApps: [InstalledApp] = []
    @Published public var selectedAppForDetail: InstalledApp?

    // Developer Tools State
    @Published public var isScanningDeveloper = false
    @Published public var developerItems: [JunkItem] = []

    // Duplicate Finder State
    @Published public var isScanningDuplicates = false
    @Published public var duplicateGroups: [DuplicateGroup] = []
    @Published public var duplicateScanStatus = ""

    // Licensing State
    @AppStorage("isProLicenseActivated") public var isProLicensed: Bool = false
    @AppStorage("licenseKey") public var licenseKey: String = ""

    public init() {
        refreshDiskOverview()
    }

    public func refreshDiskOverview() {
        self.diskOverview = DiskOverview.currentSystemDisk()
    }

    // MARK: - Actions

    public func scanSmartClean() async {
        isScanningCleaner = true
        let cleaner = SmartCleaner()
        self.junkItems = await cleaner.scanJunkItems()
        isScanningCleaner = false
    }

    public func scanDeveloperTools() async {
        isScanningDeveloper = true
        let devCleaner = DeveloperCleaner()
        self.developerItems = await devCleaner.scanDeveloperJunk()
        isScanningDeveloper = false
    }

    public func scanApps() async {
        isScanningApps = true
        let uninstaller = AppUninstaller()
        self.installedApps = await uninstaller.scanInstalledApplications()
        if let first = installedApps.first {
            selectedAppForDetail = first
        }
        isScanningApps = false
    }

    public func scanStorageExplorer(at url: URL) async {
        isScanningExplorer = true
        let scanner = FastScanner()
        do {
            let root = try await scanner.scan(directoryURL: url, maxDepth: 4) { [weak self] progress in
                Task { @MainActor in
                    self?.explorerProgress = progress
                }
            }
            self.explorerRootNode = root
            self.currentExplorationNode = root
            self.breadcrumbTrail = [root]
        } catch {
            print("Explorer scan error: \(error)")
        }
        isScanningExplorer = false
    }

    public func drillIntoNode(_ node: FileNode) {
        guard node.isDirectory else { return }
        currentExplorationNode = node
        breadcrumbTrail.append(node)
    }

    public func navigateBackToBreadcrumb(at index: Int) {
        guard index >= 0 && index < breadcrumbTrail.count else { return }
        currentExplorationNode = breadcrumbTrail[index]
        breadcrumbTrail = Array(breadcrumbTrail.prefix(through: index))
    }

    public func executeSmartClean() async {
        isCleaning = true
        var targetURLs: [URL] = []

        for item in junkItems {
            for file in item.files where file.isSelected {
                targetURLs.append(file.url)
            }
        }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(at: targetURLs)

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        // Re-scan and refresh
        await scanSmartClean()
        refreshDiskOverview()
    }

    public func executeDeveloperClean() async {
        isCleaning = true
        var targetURLs: [URL] = []

        for item in developerItems {
            for file in item.files where file.isSelected {
                targetURLs.append(file.url)
            }
        }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(at: targetURLs)

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        await scanDeveloperTools()
        refreshDiskOverview()
    }

    public func uninstallApp(_ app: InstalledApp) async {
        isCleaning = true
        var targetURLs = [app.appURL]
        for residual in app.residualFiles where residual.isSelected {
            targetURLs.append(residual.url)
        }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(at: targetURLs)

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        await scanApps()
        refreshDiskOverview()
    }

    public func scanDuplicates(in directoryURL: URL) async {
        isScanningDuplicates = true
        let finder = DuplicateFinder()
        self.duplicateGroups = await finder.findDuplicates(in: directoryURL) { [weak self] status in
            Task { @MainActor in
                self?.duplicateScanStatus = status
            }
        }
        isScanningDuplicates = false
    }

    public func removeDuplicates() async {
        isCleaning = true
        var targetURLs: [URL] = []

        for group in duplicateGroups {
            for file in group.files where file.isMarkedForDeletion {
                targetURLs.append(file.url)
            }
        }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(at: targetURLs)

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        // Filter out deleted files from state
        refreshDiskOverview()
    }
}
