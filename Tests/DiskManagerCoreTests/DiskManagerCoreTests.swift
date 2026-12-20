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

    func testExplorerSortOptions() {
        let parent = FileNode(url: URL(fileURLWithPath: "/tmp/test"), isDirectory: true)
        let childA = FileNode(url: URL(fileURLWithPath: "/tmp/test/Alpha"), name: "Alpha", size: 100, isDirectory: false)
        let childB = FileNode(url: URL(fileURLWithPath: "/tmp/test/Beta"), name: "Beta", size: 5000, isDirectory: false)
        let childC = FileNode(url: URL(fileURLWithPath: "/tmp/test/Gamma"), name: "Gamma", size: 10, isDirectory: false)
        let specialHidden = FileNode(url: URL(fileURLWithPath: "/tmp/test/hidden space..."), name: "hidden space...", size: 20000, isDirectory: false)

        parent.children = [childA, childB, childC, specialHidden]

        // Size Descending (Big to Small)
        let sortedDesc = parent.sortedChildren(by: .sizeDescending)
        XCTAssertEqual(sortedDesc.map { $0.name }, ["Beta", "Alpha", "Gamma", "hidden space..."])

        // Size Ascending (Small to Big)
        let sortedAsc = parent.sortedChildren(by: .sizeAscending)
        XCTAssertEqual(sortedAsc.map { $0.name }, ["Gamma", "Alpha", "Beta", "hidden space..."])

        // Name Ascending (A to Z)
        let sortedNameAsc = parent.sortedChildren(by: .nameAscending)
        XCTAssertEqual(sortedNameAsc.map { $0.name }, ["Alpha", "Beta", "Gamma", "hidden space..."])

        // Name Descending (Z to A)
        let sortedNameDesc = parent.sortedChildren(by: .nameDescending)
        XCTAssertEqual(sortedNameDesc.map { $0.name }, ["Gamma", "Beta", "Alpha", "hidden space..."])

        // Visual nodes bucket should be marked virtual and not use a filesystem URL
        parent.size = 25110
        let visual = parent.visualNodes(minFraction: 0.1)
        let virtualBucket = visual.first { $0.isVirtual }
        XCTAssertNotNil(virtualBucket)
        XCTAssertFalse(virtualBucket?.url.isFileURL ?? true)
        XCTAssertNil(parent.findNode(byPath: virtualBucket?.path ?? ""))
    }

    func testLicenseKeyGenerationAndValidation() {
        let lm = LicenseManager.shared

        // Test Pro Single Mac key generation and validation
        let singleKey = lm.generateKey(for: .proSingle)
        let singleResult = lm.validate(key: singleKey)
        XCTAssertEqual(singleResult, .valid(plan: .proSingle))

        // Test Family 3 Macs key generation and validation
        let familyKey = lm.generateKey(for: .proFamily)
        let familyResult = lm.validate(key: familyKey)
        XCTAssertEqual(familyResult, .valid(plan: .proFamily))

        // Test Invalid Keys
        let invalidKey1 = "SWP-PRO1-ABCD-1234-ZZZZ"
        let invalidResult1 = lm.validate(key: invalidKey1)
        XCTAssertEqual(invalidResult1, .invalid(reason: "License signature verification failed. Please check your key."))

        let invalidKey2 = "INVALID-FORMAT"
        let invalidResult2 = lm.validate(key: invalidKey2)
        XCTAssertEqual(invalidResult2, .invalid(reason: "Invalid key format. Expected SWP-XXXX-XXXX-XXXX-XXXX"))

        // Hardcoded demo/master keys must not bypass validation
        if case .valid = lm.validate(key: "SWP-PRO1-DEMO-TEST-9921") {
            XCTFail("Hardcoded demo key should not validate")
        }
        if case .valid = lm.validate(key: "SWP-FAM3-DEMO-TEST-8834") {
            XCTFail("Hardcoded demo key should not validate")
        }

        // Test Activation & Deactivation with Email & Machine Binding
        let fingerprint = HardwareIdentifier.machineFingerprint
        XCTAssertTrue(fingerprint.hasPrefix("MAC-"))

        let activation = lm.activate(key: singleKey, email: "user@example.com")
        XCTAssertTrue(activation.success)
        XCTAssertEqual(lm.activePlan(), .proSingle)
        XCTAssertEqual(lm.activeEmail(), "user@example.com")
        XCTAssertTrue(lm.isPro)

        let status = lm.currentStatus()
        XCTAssertEqual(status.machineFingerprint, fingerprint)
        XCTAssertEqual(status.email, "user@example.com")
        XCTAssertEqual(status.maxAllowedDevices, 1)

        lm.deactivate()
        XCTAssertEqual(lm.activePlan(), .free)
        XCTAssertNil(lm.activeEmail())
        XCTAssertFalse(lm.isPro)

        // Test Free Quota check
        let canClean5GB = lm.canClean(bytes: 5 * 1024 * 1024 * 1024)
        XCTAssertTrue(canClean5GB.allowed)

        let canClean15GB = lm.canClean(bytes: 15 * 1024 * 1024 * 1024)
        XCTAssertFalse(canClean15GB.allowed)
    }

    func testSafetyAssessmentAndSnapshots() async {
        // System safeguard assessment
        let sysAssessment = SystemSafeguards.assess(url: URL(fileURLWithPath: "/System"))
        XCTAssertEqual(sysAssessment.level, .blocked)
        XCTAssertTrue(sysAssessment.isBlocked)

        let sshAssessment = SystemSafeguards.assess(url: URL(fileURLWithPath: "\(NSHomeDirectory())/.ssh/id_ed25519"))
        XCTAssertEqual(sshAssessment.level, .blocked)

        let cacheAssessment = SystemSafeguards.assess(url: URL(fileURLWithPath: "\(NSHomeDirectory())/Library/Caches/TemporaryApp"))
        XCTAssertEqual(cacheAssessment.level, .safe)
        XCTAssertFalse(cacheAssessment.isBlocked)

        // Snapshot manager query
        let purgeable = SnapshotManager.shared.queryPurgeableSpace(for: URL(fileURLWithPath: "/"))
        XCTAssertGreaterThanOrEqual(purgeable, 0)
    }

    func testFileRepairEngineJPEG() async throws {
        let engine = FileRepairEngine.shared
        let corruptJPEG = tempDirectory.appendingPathComponent("corrupted_photo.jpg")

        // Write damaged image bytes (missing standard SOI, garbage prefix + payload without EOI)
        let corruptPayload = Data([0x00, 0x12, 0x34]) + Data(repeating: 0xAA, count: 512)
        try corruptPayload.write(to: corruptJPEG)

        let diagnosis = await engine.diagnose(fileURL: corruptJPEG)
        XCTAssertEqual(diagnosis.fileType, .image)
        XCTAssertTrue(diagnosis.canRepairAutomatically)

        let result = await engine.repair(fileURL: corruptJPEG, outputDirectory: tempDirectory)
        XCTAssertTrue(result.isSuccess)
        XCTAssertNotNil(result.outputURL)

        if let outputURL = result.outputURL {
            let repairedData = try Data(contentsOf: outputURL)
            // Verify repaired image starts with SOI (FF D8) and ends with EOI (FF D9)
            XCTAssertTrue(repairedData.starts(with: [0xFF, 0xD8]))
            XCTAssertTrue(repairedData.suffix(2).elementsEqual([0xFF, 0xD9]))
        }
    }

    func testFileRepairEnginePNG() async throws {
        let engine = FileRepairEngine.shared
        let corruptPNG = tempDirectory.appendingPathComponent("damaged_icon.png")

        // Corrupted header + payload without IEND trailer
        let data = Data([0x00, 0x00, 0x00, 0x00]) + Data(repeating: 0xBB, count: 256)
        try data.write(to: corruptPNG)

        let diagnosis = await engine.diagnose(fileURL: corruptPNG)
        XCTAssertEqual(diagnosis.fileType, .image)
        XCTAssertTrue(diagnosis.canRepairAutomatically)

        let result = await engine.repair(fileURL: corruptPNG, outputDirectory: tempDirectory)
        XCTAssertTrue(result.isSuccess)

        if let outputURL = result.outputURL {
            let repairedData = try Data(contentsOf: outputURL)
            // Verify canonical PNG signature restored and IEND appended
            XCTAssertTrue(repairedData.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
            XCTAssertNotNil(repairedData.range(of: Data([0x49, 0x45, 0x4E, 0x44])))
        }
    }

    func testFileRepairEngineZIP() async throws {
        let engine = FileRepairEngine.shared
        let corruptDoc = tempDirectory.appendingPathComponent("broken_report.docx")

        // Simulate a truncated ZIP / DOCX file with local file header but truncated EOCD
        var zipBytes: [UInt8] = [
            0x50, 0x4B, 0x03, 0x04, // Local file header sig
            0x14, 0x00,             // Version needed
            0x00, 0x00,             // Flags
            0x00, 0x00,             // Compression (stored)
            0x00, 0x00, 0x00, 0x00, // Date/Time
            0x00, 0x00, 0x00, 0x00, // CRC-32
            0x04, 0x00, 0x00, 0x00, // Compressed size (4)
            0x04, 0x00, 0x00, 0x00, // Uncompressed size (4)
            0x08, 0x00,             // File name length (8)
            0x00, 0x00              // Extra field length (0)
        ]
        zipBytes.append(contentsOf: Array("word.xml".utf8))
        zipBytes.append(contentsOf: Array("test".utf8))

        try Data(zipBytes).write(to: corruptDoc)

        let diagnosis = await engine.diagnose(fileURL: corruptDoc)
        XCTAssertEqual(diagnosis.fileType, .officeDocument)
        XCTAssertTrue(diagnosis.canRepairAutomatically)

        let result = await engine.repair(fileURL: corruptDoc, outputDirectory: tempDirectory)
        XCTAssertTrue(result.isSuccess)

        if let outputURL = result.outputURL {
            let repairedData = try Data(contentsOf: outputURL)
            // Reconstructed file contains synthesized EOCD marker
            XCTAssertNotNil(repairedData.range(of: Data([0x50, 0x4B, 0x05, 0x06])))
        }
    }

    func testLostFileScanner() async throws {
        let scanner = LostFileScanner.shared
        let items = await scanner.scanUnsavedVaults()
        // Returns an array (empty or containing items if any unsaved files exist on mac)
        XCTAssertNotNil(items)
    }
}


