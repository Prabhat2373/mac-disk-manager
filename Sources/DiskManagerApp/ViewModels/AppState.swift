import SwiftUI
import DiskManagerCore

public enum NavigationSection: String, CaseIterable, Identifiable {
    case storage = "STORAGE"
    case cleanup = "CLEANUP"
    case rescue = "RECOVERY & REPAIR"
    case preferences = "SETTINGS"

    public var id: String { rawValue }
}

public enum NavigationTab: String, CaseIterable, Identifiable {
    case explorer = "Storage Explorer"
    case cleaner = "Smart Cleaner"
    case uninstaller = "App Uninstaller"
    case developer = "Developer Tools"
    case duplicates = "Duplicate Finder"
    case recovery = "Rescue & Repair"
    case settings = "Licensing"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .explorer: return "chart.pie.fill"
        case .cleaner: return "sparkles"
        case .uninstaller: return "trash.fill"
        case .developer: return "hammer.fill"
        case .duplicates: return "square.on.square.fill"
        case .recovery: return "lifepreserver.fill"
        case .settings: return "gearshape.fill"
        }
    }

    public var section: NavigationSection {
        switch self {
        case .explorer:
            return .storage
        case .cleaner, .uninstaller, .developer, .duplicates:
            return .cleanup
        case .recovery:
            return .rescue
        case .settings:
            return .preferences
        }
    }

    public var badgeColors: [Color] {
        switch self {
        case .explorer:
            return [Color.blue, Color(red: 0.1, green: 0.45, blue: 0.95)]
        case .cleaner:
            return [Color.orange, Color(red: 0.95, green: 0.45, blue: 0.15)]
        case .uninstaller:
            return [Color.red, Color(red: 0.85, green: 0.2, blue: 0.35)]
        case .developer:
            return [Color.indigo, Color(red: 0.4, green: 0.3, blue: 0.85)]
        case .duplicates:
            return [Color.teal, Color(red: 0.15, green: 0.7, blue: 0.75)]
        case .recovery:
            return [Color(red: 0.12, green: 0.72, blue: 0.65), Color(red: 0.08, green: 0.55, blue: 0.82)]
        case .settings:
            return [Color.gray, Color(red: 0.45, green: 0.48, blue: 0.52)]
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
    @Published public var explorerSortOption: ExplorerSortOption = .sizeDescending
    @Published public var isExpandingNode = false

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

    // File Repair Studio State
    @Published public var repairDiagnosis: CorruptionDiagnosis?
    @Published public var isDiagnosingFile = false
    @Published public var isRepairingFile = false
    @Published public var lastRepairResult: RepairResult?
    @Published public var referenceVideoURL: URL?

    // Unsaved Drafts / Lost Files State
    @Published public var isScanningLostFiles = false
    @Published public var lostFiles: [LostFileItem] = []
    @Published public var lastRecoveredFileURL: URL?

    // APFS Snapshot State
    @Published public var isScanningSnapshots = false
    @Published public var mountedSnapshotURL: URL?

    // Modal Confirmation State
    @Published public var activeConfirmation: ConfirmationContext?

    // Safety Stopper State (Industry Standard Protection)
    @Published public var safetyAlertMessage: String?
    @Published public var showSafetyAlert: Bool = false

    // QuickLook State (Spacebar file preview)
    @Published public var quickLookURL: URL?

    // APFS Snapshots & Hidden Space State (DaisyDisk Parity)
    @Published public var localSnapshots: [APFSSnapshot] = []
    @Published public var purgeableSpaceBytes: Int64 = 0
    @Published public var isThinningSnapshots = false
    @Published public var showHiddenSpaceSheet: Bool = false

    // Licensing State
    @Published public var licenseStatus: LicenseStatus = LicenseManager.shared.currentStatus()
    @Published public var quotaExceededMessage: String?
    @Published public var showUpgradeModal: Bool = false
    @Published public var showOnboarding: Bool = false
    @Published public var showLicenseActivationModal: Bool = false

    public var isProLicensed: Bool {
        licenseStatus.plan.isPro
    }

    public var licenseKey: String {
        licenseStatus.key ?? ""
    }

    public func refreshLicenseStatus() {
        self.licenseStatus = LicenseManager.shared.currentStatus()
    }

    public func activateLicense(key: String, email: String? = nil) -> (success: Bool, message: String) {
        let result = LicenseManager.shared.activate(key: key, email: email)
        refreshLicenseStatus()
        return result
    }

    public func deactivateLicense() {
        LicenseManager.shared.deactivate()
        refreshLicenseStatus()
    }

    public init() {
        refreshDiskOverview()
        refreshMountedDrives()
        reloadRecoverySessions()
        refreshLicenseStatus()
        
        let hasSeenOnboarding = UserDefaults.standard.bool(forKey: "com.disksweep.hasCompletedOnboarding")
        if !hasSeenOnboarding {
            self.showOnboarding = true
        }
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
                maxDepth: 6,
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
                maxDepth: 5,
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

    // MARK: - Collector Tray (Select to Delete with Safety Stoppers)

    public func toggleCollection(of node: FileNode) {
        // Tapping hidden space opens the APFS Snapshot & Purgeable Space Inspector
        if node.name.contains("hidden space") {
            self.showHiddenSpaceSheet = true
            return
        }
        if node.name.contains("smaller objects") || node.isVirtual {
            return
        }

        // Industry Standard Safety Stopper Check (DaisyDisk parity)
        let assessment = SystemSafeguards.assess(url: node.url)
        if assessment.isBlocked {
            self.safetyAlertMessage = "'\(node.name)' is needed by macOS and cannot be deleted."
            self.showSafetyAlert = true
            NSSound.beep()
            return
        }

        if let index = collectedNodes.firstIndex(where: { $0.id == node.id }) {
            collectedNodes.remove(at: index)
        } else {
            collectedNodes.append(node)
        }
    }

    public func previewNode(_ node: FileNode) {
        guard !node.isVirtual, node.url.isFileURL else { return }
        self.quickLookURL = node.url
    }

    public func loadSnapshotsAndPurgeableSpace() async {
        let mount = selectedDrive?.url.path ?? "/"
        let snapshots = await SnapshotManager.shared.listLocalSnapshots(mountPoint: mount)
        let purgeable = SnapshotManager.shared.queryPurgeableSpace(for: selectedDrive?.url ?? URL(fileURLWithPath: "/"))
        self.localSnapshots = snapshots
        self.purgeableSpaceBytes = purgeable
    }

    public func thinLocalSnapshots() async -> Bool {
        isThinningSnapshots = true
        let mount = selectedDrive?.url.path ?? "/"
        let success = await SnapshotManager.shared.thinSnapshots(mountPoint: mount)
        await loadSnapshotsAndPurgeableSpace()
        refreshDiskOverview()
        refreshMountedDrives()
        isThinningSnapshots = false
        return success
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
        let targetSize = collectedNodes.reduce(0) { $0 + $1.size }
        let check = LicenseManager.shared.canClean(bytes: targetSize)
        if !check.allowed {
            self.quotaExceededMessage = check.reason
            self.showUpgradeModal = true
            return
        }

        isCleaning = true
        let targetURLs = collectedNodes
            .filter { !$0.isVirtual && $0.url.isFileURL }
            .map { $0.url }

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(
            at: targetURLs,
            sessionName: "Storage Explorer Cleanup",
            category: .other
        )

        LicenseManager.shared.recordCleanedBytes(result.bytesFreed)
        refreshLicenseStatus()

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

    public func expandNode(_ node: FileNode, force: Bool = false) async {
        guard node.isDirectory else { return }
        guard node.children.isEmpty || force else { return }

        isExpandingNode = true
        let scanner = FastScanner()
        do {
            let expandedSubtree = try await scanner.scan(
                directoryURL: node.url,
                maxDepth: 4,
                includeHiddenFiles: showHiddenFilesInExplorer
            )
            node.children = expandedSubtree.children
            if expandedSubtree.size > 0 {
                node.size = expandedSubtree.size
            }
            node.fileCount = expandedSubtree.fileCount
            node.sortChildrenBySize()

            if self.currentExplorationNode?.id == node.id {
                self.currentExplorationNode = node
            }
        } catch {
            print("Failed expanding node: \(error)")
        }
        isExpandingNode = false
    }

    public func drillIntoNode(_ node: FileNode) {
        guard node.isDirectory else { return }
        currentExplorationNode = node
        breadcrumbTrail.append(node)

        if node.children.isEmpty {
            Task {
                await expandNode(node)
            }
        }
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
            title: "Clean Selected Items?",
            subtitle: "These files will be moved to your Mac's Trash.",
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
            title: "Clean Developer Caches?",
            subtitle: "Selected build files will be moved to Trash.",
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
        let totalSelectedBytes = junkItems.reduce(0) { $0 + $1.selectedSize }
        let check = LicenseManager.shared.canClean(bytes: totalSelectedBytes)
        if !check.allowed {
            self.quotaExceededMessage = check.reason
            self.showUpgradeModal = true
            return
        }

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

        LicenseManager.shared.recordCleanedBytes(result.bytesFreed)
        refreshLicenseStatus()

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

    // MARK: - File Repair Studio & Lost File Rescue Actions

    public func diagnoseFileForRepair(fileURL: URL) async {
        isDiagnosingFile = true
        lastRepairResult = nil
        let diagnosis = await FileRepairEngine.shared.diagnose(fileURL: fileURL)
        self.repairDiagnosis = diagnosis
        self.isDiagnosingFile = false
    }

    public func repairSelectedFile(fileURL: URL) async {
        isRepairingFile = true
        let result = await FileRepairEngine.shared.repair(
            fileURL: fileURL,
            referenceFileURL: referenceVideoURL
        )
        self.lastRepairResult = result
        self.isRepairingFile = false
    }

    public func scanLostFiles() async {
        isScanningLostFiles = true
        let items = await LostFileScanner.shared.scanUnsavedVaults()
        self.lostFiles = items
        self.isScanningLostFiles = false
    }

    public func recoverLostFile(_ item: LostFileItem) async -> URL? {
        do {
            let recoveredURL = try await LostFileScanner.shared.recoverFile(item: item)
            self.lastRecoveredFileURL = recoveredURL
            return recoveredURL
        } catch {
            print("Failed to recover file: \(error)")
            return nil
        }
    }

    public func refreshLocalSnapshots() async {
        isScanningSnapshots = true
        let snapshots = await APFSSnapshotRescue.shared.fetchAvailableSnapshots()
        self.localSnapshots = snapshots
        self.isScanningSnapshots = false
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
