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
        // Create test folder hierarchy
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
        // Check sorting (largest first)
        XCTAssertEqual(rootNode.children[0].name, "SubDirB")
        XCTAssertEqual(rootNode.children[1].name, "SubDirA")
    }

    func testDuplicateFinder() async throws {
        let dupDir = tempDirectory.appendingPathComponent("DuplicatesTest")
        try FileManager.default.createDirectory(at: dupDir, withIntermediateDirectories: true)

        let fileA = dupDir.appendingPathComponent("original.bin")
        let fileB = dupDir.appendingPathComponent("copy1.bin")
        let fileC = dupDir.appendingPathComponent("unique.bin")

        let dupData = Data(repeating: 42, count: 120_000) // 120KB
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

    func testSafeTrashRecycling() async throws {
        let testFile = tempDirectory.appendingPathComponent("trash_me.txt")
        try "Delete me safely".data(using: .utf8)?.write(to: testFile)

        let deletionManager = DeletionManager()
        let result = await deletionManager.recycleItems(at: [testFile])

        XCTAssertEqual(result.successfulCount, 1)
        XCTAssertEqual(result.failedCount, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: testFile.path))
    }
}
