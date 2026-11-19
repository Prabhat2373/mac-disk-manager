import Foundation
import DiskManagerCore

@main
struct OtenceArcCLI {
    static func main() async {
        print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        print(" 🧹 Otence Arc CLI — Fast, Native macOS Storage & Rescue Manager")
        print("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n")

        let overview = DiskOverview.currentSystemDisk()
        print("💾 Disk: \(overview.volumeName)")
        print("   Total:     \(overview.formattedTotal)")
        print("   Used:      \(overview.formattedUsed) (\(String(format: "%.1f", overview.usedPercentage * 100))%)")
        print("   Available: \(overview.formattedAvailable)")
        print("   Purgeable: \(overview.formattedPurgeable)\n")

        let args = CommandLine.arguments

        if args.contains("--help") || args.contains("-h") {
            printUsage()
            return
        }

        if args.contains("clean-scan") {
            await runSmartCleanScan()
            return
        }

        if args.contains("dev-scan") {
            await runDevCleanScan()
            return
        }

        if args.contains("apps") {
            await runAppsScan()
            return
        }

        if args.contains("scan-disk") {
            await runEntireDiskScan(overview: overview)
            return
        }

        if args.contains("scan") {
            let targetPath = args.count > 2 ? args[2] : NSHomeDirectory()
            await runDirectoryScan(path: targetPath)
            return
        }

        // Default: Run quick smart analysis
        print("Running quick storage diagnostic...\n")
        await runSmartCleanScan()
        print("\nTip: Run with 'scan <path>', 'dev-scan', or 'apps' for deeper inspection.")
    }

    static func printUsage() {
        print("""
        Usage: disksweep-cli <command> [options]

        Commands:
          scan <path>      Perform high-speed recursive disk scan of directory
          clean-scan       Analyze user caches, logs, trash, and temporary files
          dev-scan         Analyze Xcode DerivedData, Archives, Simulators, and Homebrew
          apps             Discover installed applications and their residual files
          --help, -h       Show this help message
        """)
    }

    static func runSmartCleanScan() async {
        print("🔍 Scanning for safe cleanable junk...")
        let cleaner = SmartCleaner()
        let items = await cleaner.scanJunkItems()

        var grandTotal: Int64 = 0
        for item in items {
            print("\n📁 \(item.title) [\(item.safetyLevel.rawValue)]")
            print("   \(item.description)")
            print("   Reclaimable: \(item.formattedTotalSize) (\(item.fileCount) items)")
            grandTotal += item.totalSize

            for file in item.files.prefix(3) {
                print("   • \(file.name) (\(file.formattedSize))")
            }
            if item.files.count > 3 {
                print("   ... and \(item.files.count - 3) more items")
            }
        }

        print("\n════════════════════════════════════════════════════════════")
        print("✨ Total Reclaimable Space: \(ByteFormatter.format(grandTotal))")
        print("════════════════════════════════════════════════════════════")
    }

    static func runDevCleanScan() async {
        print("🛠 Scanning Developer Caches & Artifacts...")
        let devCleaner = DeveloperCleaner()
        let items = await devCleaner.scanDeveloperJunk()

        var grandTotal: Int64 = 0
        for item in items {
            print("\n📦 \(item.title)")
            print("   Reclaimable: \(item.formattedTotalSize)")
            grandTotal += item.totalSize
            for file in item.files.prefix(3) {
                print("   • \(file.name) (\(file.formattedSize))")
            }
        }

        print("\n════════════════════════════════════════════════════════════")
        print("✨ Developer Bloat Reclaimable: \(ByteFormatter.format(grandTotal))")
        print("════════════════════════════════════════════════════════════")
    }

    static func runAppsScan() async {
        print("📱 Scanning Installed Applications & Leftover Files...")
        let uninstaller = AppUninstaller()
        let apps = await uninstaller.scanInstalledApplications()

        print("\nFound \(apps.count) installed applications. Top space consumers:")
        for app in apps.prefix(10) {
            let resCount = app.residualFiles.count
            print("• \(app.name) (v\(app.version ?? "1.0")): Total \(app.formattedTotalSize)")
            print("    Binary: \(ByteFormatter.format(app.binarySize)) | Residuals: \(app.formattedResidualSize) (\(resCount) locations)")
        }
    }

    static func runDirectoryScan(path: String) async {
        let url = URL(fileURLWithPath: path)
        print("⚡️ Fast Scanning directory: \(url.path)")

        let scanner = FastScanner()
        do {
            let root = try await scanner.scan(directoryURL: url, maxDepth: 3) { progress in
                if progress.filesScanned % 500 == 0 {
                    print("   Scanned \(progress.filesScanned) files... (\(ByteFormatter.format(progress.bytesProcessed)))", terminator: "\r")
                    fflush(stdout)
                }
            }

            print("\n\n📊 Scan Results for \(root.name): Total \(root.formattedSize) (\(root.fileCount) files)")
            print("Largest Subfolders:")
            for child in root.children.prefix(8) {
                print("  ├── \(child.name): \(child.formattedSize) (\(child.fileCount) items)")
            }
        } catch {
            print("Scan failed: \(error.localizedDescription)")
        }
    }

    static func runEntireDiskScan(overview: DiskOverview) async {
        print("⚡️ Fast Scanning ENTIRE Storage (Root /) including hidden files & APFS snapshots...")

        let scanner = FastScanner()
        do {
            let root = try await scanner.scanEntireStorage(diskOverview: overview, maxDepth: 3, includeHiddenFiles: true) { progress in
                if progress.filesScanned % 500 == 0 {
                    print("   Scanned \(progress.filesScanned) files... (\(ByteFormatter.format(progress.bytesProcessed)))", terminator: "\r")
                    fflush(stdout)
                }
            }

            print("\n\n📊 Storage Breakdown for \(root.name): Total \(root.formattedSize)")
            print("Root Folders & System Overhead:")
            for child in root.children {
                print("  ├── \(child.name): \(child.formattedSize) (\(child.fileCount) items)")
            }
        } catch {
            print("Entire disk scan failed: \(error.localizedDescription)")
        }
    }
}
