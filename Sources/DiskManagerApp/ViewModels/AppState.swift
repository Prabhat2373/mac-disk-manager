import SwiftUI
import DiskManagerCore

public enum NavigationTab: String, CaseIterable, Identifiable {
    case explorer = "Storage Explorer"
    case cleaner = "Smart Cleaner"
    case uninstaller = "App Uninstaller"
    case developer = "Developer Tools"
    case duplicates = "Duplicate Finder"
    case recovery = "Recovery Vault"
    case settings = "Licensing & About"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .explorer: return "chart.pie.fill"
        case .cleaner: return "sparkles"
        case .uninstaller: return "trash.circle.fill"
        case .developer: return "hammer.fill"
        case .duplicates: return "square.on.square.fill"
        case .recovery: return "arrow.uturn.backward.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

public struct ConfirmationContext: Identifiable {
    public let id = UUID()
    public let title: String
    public let subtitle: String
    public let candidates: [PreDeleteCandidate]
    public let onConfirmAction: @MainActor () async -> Void

    public init(
        title: String,
        subtitle: String,
        candidates: [PreDeleteCandidate],
        onConfirmAction: @escaping @MainActor () async -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.candidates = candidates
        self.onConfirmAction = onConfirmAction
    }
}

@MainActor
public final class AppState: ObservableObject {
    @Published public var currentTab: NavigationTab = .cleaner
    @Published public var diskOverview: DiskOverview = DiskOverview.currentSystemDisk()

    // Drives & External Storage State
    @Published public var mountedDrives: [MountedDrive] = []
    @Published public var selectedDrive: MountedDrive?

    // Explorer State
    @Published public var isScanningExplorer = false
    @Published public var explorerRootNode: FileNode?
    @Published public var currentExplorationNode: FileNode?
    @Published public var breadcrumbTrail: [FileNode] = []
    @Published public var explorerProgress: ScanProgress?
    @Published public var showHiddenFilesInExplorer = true

    // Explorer Collector Tray (Select to delete)
    @Published public var collectedNodes: [FileNode] = []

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

    // Recovery Vault State
    @Published public var recoverySessions: [RecoverySession] = []

    // Modal Confirmation State
    @Published public var activeConfirmation: ConfirmationContext?

    // Licensing State
    @AppStorage("isProLicenseActivated") public var isProLicensed: Bool = false
    @AppStorage("licenseKey") public var licenseKey: String = ""

    public init() {
        refreshDiskOverview()
        refreshMountedDrives()
        reloadRecoverySessions()
    }

    public func refreshDiskOverview() {
        self.diskOverview = DiskOverview.currentSystemDisk()
    }

    public func refreshMountedDrives() {
        let drives = MountedDrive.detectMountedDrives()
        self.mountedDrives = drives
        if selectedDrive == nil {
            self.selectedDrive = drives.first { $0.url.path == "/" } ?? drives.first
        }
    }

    public func reloadRecoverySessions() {
        Task {
            let sessions = await RecoveryManager.shared.loadSessions()
            self.recoverySessions = sessions
        }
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

    public func scanEntireDisk() async {
        isScanningExplorer = true
        refreshDiskOverview()
        let scanner = FastScanner()
        do {
            let root = try await scanner.scanEntireStorage(
                diskOverview: self.diskOverview,
                maxDepth: 4,
                includeHiddenFiles: showHiddenFilesInExplorer
            ) { [weak self] progress in
                Task { @MainActor in
                    self?.explorerProgress = progress
                }
            }
            self.explorerRootNode = root
            self.currentExplorationNode = root
            self.breadcrumbTrail = [root]
        } catch {
            print("Entire storage scan error: \(error)")
        }
        isScanningExplorer = false
    }

    public func scanStorageExplorer(at url: URL) async {
        isScanningExplorer = true
        let scanner = FastScanner()
        do {
            let root = try await scanner.scan(
                directoryURL: url,
                maxDepth: 4,
                includeHiddenFiles: showHiddenFilesInExplorer
            ) { [weak self] progress in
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

    public func selectAndScanDrive(_ drive: MountedDrive) async {
        self.selectedDrive = drive
        if drive.url.path == "/" {
            await scanEntireDisk()
        } else {
            await scanStorageExplorer(at: drive.url)
        }
    }

    // MARK: - Collector Tray (Select to Delete)

    public func toggleCollection(of node: FileNode) {
        // Prevent collecting virtual summary nodes
        if node.name.contains("hidden space") || node.name.contains("smaller objects") {
            return
        }
        if let index = collectedNodes.firstIndex(where: { $0.id == node.id }) {
            collectedNodes.remove(at: index)
        } else {
            collectedNodes.append(node)
        }
    }

    public func isCollected(_ node: FileNode) -> Bool {
        collectedNodes.contains { $0.id == node.id }
    }

    public func removeFromCollector(_ node: FileNode) {
        collectedNodes.removeAll { $0.id == node.id }
    }

    public func clearCollector() {
        collectedNodes.removeAll()
    }

    public func requestCollectorCleanConfirmation() {
        guard !collectedNodes.isEmpty else { return }

        let candidates = collectedNodes.map {
            PreDeleteCandidate(url: $0.url, name: $0.name, size: $0.size, category: $0.category)
        }

        self.activeConfirmation = ConfirmationContext(
            title: "Delete \(candidates.count) Selected Items?",
            subtitle: "Selected folders and files from Storage Explorer will be moved safely to macOS Trash.",
            candidates: candidates
        ) { [weak self] in
            await self?.executeCollectorClean()
        }
    }

    public func executeCollectorClean() async {
        isCleaning = true
        let targetURLs = collectedNodes.map { $0.url }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(
            at: targetURLs,
            sessionName: "Storage Explorer Cleanup",
            category: .other
        )

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false
        self.clearCollector()

        if let current = currentExplorationNode {
            await scanStorageExplorer(at: current.url)
        }
        reloadRecoverySessions()
        refreshDiskOverview()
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

    // MARK: - Safe Confirmation Triggers

    public func requestSmartCleanConfirmation() {
        var candidates: [PreDeleteCandidate] = []
        for item in junkItems {
            for file in item.files where file.isSelected {
                candidates.append(PreDeleteCandidate(
                    url: file.url,
                    name: file.name,
                    size: file.size,
                    category: item.category
                ))
            }
        }
        guard !candidates.isEmpty else { return }

        self.activeConfirmation = ConfirmationContext(
            title: "Confirm Smart Cleanup",
            subtitle: "Clean safe application caches, temporary files, and crash logs.",
            candidates: candidates
        ) { [weak self] in
            await self?.executeSmartClean()
        }
    }

    public func requestDeveloperCleanConfirmation() {
        var candidates: [PreDeleteCandidate] = []
        for item in developerItems {
            for file in item.files where file.isSelected {
                candidates.append(PreDeleteCandidate(
                    url: file.url,
                    name: file.name,
                    size: file.size,
                    category: item.category
                ))
            }
        }
        guard !candidates.isEmpty else { return }

        self.activeConfirmation = ConfirmationContext(
            title: "Confirm Developer Clean",
            subtitle: "Clean selected Xcode build caches, archives, and simulators.",
            candidates: candidates
        ) { [weak self] in
            await self?.executeDeveloperClean()
        }
    }

    public func requestAppUninstallConfirmation(_ app: InstalledApp) {
        var candidates: [PreDeleteCandidate] = [
            PreDeleteCandidate(url: app.appURL, name: "\(app.name).app", size: app.binarySize, category: .applications)
        ]
        for residual in app.residualFiles where residual.isSelected {
            candidates.append(PreDeleteCandidate(
                url: residual.url,
                name: "\(residual.name) (\(residual.locationDescription))",
                size: residual.size,
                category: .appResiduals
            ))
        }

        self.activeConfirmation = ConfirmationContext(
            title: "Uninstall \(app.name)?",
            subtitle: "Completely remove the app and its linked data folders from your Mac.",
            candidates: candidates
        ) { [weak self] in
            await self?.uninstallApp(app)
        }
    }

    public func requestDuplicateRemovalConfirmation() {
        var candidates: [PreDeleteCandidate] = []
        for group in duplicateGroups {
            for file in group.files where file.isMarkedForDeletion {
                candidates.append(PreDeleteCandidate(
                    url: file.url,
                    name: file.name,
                    size: file.size,
                    category: .duplicates
                ))
            }
        }
        guard !candidates.isEmpty else { return }

        self.activeConfirmation = ConfirmationContext(
            title: "Remove Duplicate Copies",
            subtitle: "One original file from each group will be kept safe.",
            candidates: candidates
        ) { [weak self] in
            await self?.removeDuplicates()
        }
    }

    // MARK: - Execution

    public func executeSmartClean() async {
        isCleaning = true
        var targetURLs: [URL] = []

        for item in junkItems {
            for file in item.files where file.isSelected {
                targetURLs.append(file.url)
            }
        }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(
            at: targetURLs,
            sessionName: "Smart Safe Cleanup",
            category: .userCache
        )

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        await scanSmartClean()
        reloadRecoverySessions()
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
        let result = await deletionManager.recycleItems(
            at: targetURLs,
            sessionName: "Developer Cache Sweep",
            category: .developer
        )

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        await scanDeveloperTools()
        reloadRecoverySessions()
        refreshDiskOverview()
    }

    public func uninstallApp(_ app: InstalledApp) async {
        isCleaning = true
        var targetURLs = [app.appURL]
        for residual in app.residualFiles where residual.isSelected {
            targetURLs.append(residual.url)
        }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(
            at: targetURLs,
            sessionName: "App Uninstall: \(app.name)",
            category: .appResiduals
        )

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        await scanApps()
        reloadRecoverySessions()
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
        let result = await deletionManager.recycleItems(
            at: targetURLs,
            sessionName: "Duplicate Copies Purge",
            category: .duplicates
        )

        self.lastCleanResult = result
        self.showCleanSuccessModal = true
        self.isCleaning = false

        reloadRecoverySessions()
        refreshDiskOverview()
    }

    // MARK: - Recovery Actions

    public func restoreSingleItem(_ item: RecoverableItem) async throws {
        try await RecoveryManager.shared.restoreItem(item)
        reloadRecoverySessions()
        refreshDiskOverview()
    }

    public func restoreSession(_ session: RecoverySession) async -> Int {
        do {
            let count = try await RecoveryManager.shared.restoreEntireSession(sessionID: session.id)
            reloadRecoverySessions()
            refreshDiskOverview()
            return count
        } catch {
            print("Failed to restore session: \(error)")
            return 0
        }
    }
}
