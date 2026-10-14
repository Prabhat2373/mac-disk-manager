import XCTest
@testable import DiskManagerCore

final class DiskManagerCoreTests: XCTestCase {
    var tempDirectory: URL!

    override func setUp() async throws {
        tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempDirectory)
    }

    func testByteFormatter() {
        XCTAssertEqual(ByteFormatter.format(1000), "1 KB")
        XCTAssertEqual(ByteFormatter.format(1_000_000), "1 MB")
        XCTAssertEqual(ByteFormatter.format(1_000_000_000), "1 GB")
    }

    func testDiskOverview() {
        let overview = DiskOverview.currentSystemDisk()
        XCTAssertGreaterThan(overview.totalCapacity, 0)
        XCTAssertGreaterThan(overview.availableCapacity, 0)
        XCTAssertLessThanOrEqual(overview.usedPercentage, 1.0)
    }

    func testFastScannerHierarchy() async throws {
        let subDirA = tempDirectory.appendingPathComponent("SubDirA")
        let subDirB = tempDirectory.appendingPathComponent("SubDirB")
        try FileManager.default.createDirectory(at: subDirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: subDirB, withIntermediateDirectories: true)

        let file1 = subDirA.appendingPathComponent("file1.txt")
        let file2 = subDirB.appendingPathComponent("file2.txt")
        let data1 = Data(repeating: 65, count: 5000) // 5KB
        let data2 = Data(repeating: 66, count: 15000) // 15KB

        try data1.write(to: file1)
        try data2.write(to: file2)

        let scanner = FastScanner()
        let rootNode = try await scanner.scan(directoryURL: tempDirectory, maxDepth: 4)

        XCTAssertEqual(rootNode.size, 20000)
        XCTAssertEqual(rootNode.children.count, 2)
        XCTAssertEqual(rootNode.children[0].name, "SubDirB")
        XCTAssertEqual(rootNode.children[1].name, "SubDirA")
    }

    func testDuplicateFinder() async throws {
        let dupDir = tempDirectory.appendingPathComponent("DuplicatesTest")
        try FileManager.default.createDirectory(at: dupDir, withIntermediateDirectories: true)

        let fileA = dupDir.appendingPathComponent("original.bin")
        let fileB = dupDir.appendingPathComponent("copy1.bin")
        let fileC = dupDir.appendingPathComponent("unique.bin")

        let dupData = Data(repeating: 42, count: 120_000)
        let uniqueData = Data(repeating: 99, count: 120_000)

        try dupData.write(to: fileA)
        try dupData.write(to: fileB)
        try uniqueData.write(to: fileC)

        let finder = DuplicateFinder()
        let duplicates = await finder.findDuplicates(in: dupDir, minFileSize: 50_000)

        XCTAssertEqual(duplicates.count, 1)
        XCTAssertEqual(duplicates.first?.files.count, 2)
        XCTAssertEqual(duplicates.first?.singleFileSize, 120_000)
        XCTAssertEqual(duplicates.first?.reclaimableSize, 120_000)
    }

    func testSystemSafeguards() {
        // Critical system paths must be protected
        XCTAssertTrue(SystemSafeguards.isProtected(url: URL(fileURLWithPath: "/System")))
        XCTAssertTrue(SystemSafeguards.isProtected(url: URL(fileURLWithPath: "/usr/bin")))
        XCTAssertTrue(SystemSafeguards.isProtected(url: URL(fileURLWithPath: "/Library/Keychains")))
        XCTAssertTrue(SystemSafeguards.isProtected(url: URL(fileURLWithPath: "\(NSHomeDirectory())/.ssh/id_rsa")))
        XCTAssertTrue(SystemSafeguards.isProtected(url: URL(fileURLWithPath: "\(NSHomeDirectory())/Library/Preferences/com.apple.finder.plist")))

        // Standard user caches should not be protected
        XCTAssertFalse(SystemSafeguards.isProtected(url: URL(fileURLWithPath: "\(NSHomeDirectory())/Library/Caches/SampleApp")))
    }

    func testSafeTrashRecyclingAndRecovery() async throws {
        let testFile = tempDirectory.appendingPathComponent("test_recovery.txt")
        let testContent = "Important user data to be recovered"
        try testContent.data(using: .utf8)?.write(to: testFile)

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(
            at: [testFile],
            sessionName: "Unit Test Session",
            category: .documents
        )

        XCTAssertEqual(result.successfulCount, 1)
        XCTAssertEqual(result.failedCount, 0)
        XCTAssertEqual(result.protectedSkippedCount, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: testFile.path))

        // Check that recovery session was saved
        let sessions = await RecoveryManager.shared.loadSessions()
        let matchingSession = sessions.first { $0.id == result.sessionID }
        XCTAssertNotNil(matchingSession)

        if let recoverable = matchingSession?.items.first {
            // Restore file back to original location
            try await RecoveryManager.shared.restoreItem(recoverable)
            XCTAssertTrue(FileManager.default.fileExists(atPath: testFile.path))
            let restoredData = try String(contentsOf: testFile, encoding: .utf8)
            XCTAssertEqual(restoredData, testContent)
        }
    }

    func testMountedDriveDetection() {
        let drives = MountedDrive.detectMountedDrives()
        XCTAssertFalse(drives.isEmpty)
        // Root system disk must be detected
        let hasRoot = drives.contains { $0.url.path == "/" }
        XCTAssertTrue(hasRoot)
        XCTAssertGreaterThan(drives[0].totalCapacity, 0)
    }
}
