# 🌈 Otence Arc — Modern, Fast & Transparent macOS Storage & Rescue Manager

> **DaisyDisk’s visual elegance + CleanMyMac’s cleaning power + Professional Data Rescue & Repair — without the \$39/year subscription or background bloatware.**

Built 100% in native **Swift 6 & SwiftUI** for macOS 13+.

---

## 🌟 Why Otence Arc?

| Feature | CleanMyMac X / 5 | DaisyDisk | **Otence Arc** |
| :--- | :--- | :--- | :--- |
| **Price** | \$39.95/year or \$89.95 | \$9.99 one-time | **\$9.99 one-time lifetime** (Free tier available) |
| **Interactive Sunburst Map** | ❌ No | ✅ Yes | ✅ **Yes (Interactive Canvas)** |
| **Smart System & User Cleaner** | ✅ Yes | ❌ No | ✅ **Yes (Zero-risk cache/log cleaner)** |
| **Deep App Residual Uninstaller** | ✅ Yes | ❌ No | ✅ **Yes (Detects plists, App Support, Caches)** |
| **Developer Space Saver** | ⚠️ Generic | ❌ No | ✅ **Yes (Xcode, Simulators, Homebrew, node_modules)** |
| **Duplicate File Finder** | ✅ Yes | ❌ No | ✅ **Yes (Fast 3-stage SHA-256 hash)** |
| **Footprint & Background Daemons** | 250MB+, 24/7 background daemons | Minimal, no cleaner | **< 20MB, Zero background battery drain** |
| **Safety Net** | Immediate deletion | Immediate deletion | **Trash-First Reversible Mode (`NSWorkspace.recycle`)** |

---

## 🚀 Key Modules

### 1. 📊 Visual Storage Explorer (DaisyDisk-Style)
* Interactive concentric radial arcs representing folder depths rendered in real-time.
* Hover inspection, click-to-drill-down, and instant breadcrumb navigation.
* Displays proportions and identifies the exact folders gobbling up storage.

### 2. 🧹 Smart Safe Cleaner
* Targets zero-risk caches:
  * User Application Caches (`~/Library/Caches`)
  * User Logs & Diagnostic Reports (`~/Library/Logs`)
  * Mail Attachment Downloads Cache
  * Broken & Incomplete Downloads (`.download`, `.crdownload`, `.part`)
  * Trash Bins (`~/.Trash`)

### 3. 📦 Deep App Uninstaller & Residual Hunter
* Standard Mac uninstallation (dragging to Trash) leaves gigabytes of clutter behind.
* DiskSweep resolves the app's `CFBundleIdentifier` and searches:
  * `~/Library/Application Support/<App>`
  * `~/Library/Caches/<BundleID>`
  * `~/Library/Preferences/<BundleID>.plist`
  * `~/Library/Saved Application State/<BundleID>.savedState`
  * `~/Library/WebKit/<BundleID>`
  * `~/Library/HTTPStorages/<BundleID>`
  * `~/Library/LaunchAgents/`
* Allows 1-click total eradication or single-click cache reset.

### 4. 🛠 Developer Space Saver
* Specifically designed for developers who often lose 30GB to 100GB to ghost build files:
  * **Xcode**: `DerivedData`, `Archives`, `iOS DeviceSupport`, simulator caches.
  * **Package Managers**: Homebrew download cache, CocoaPods cache, SPM cache.
  * **Build Tools**: Gradle & Android build caches.
  * **Web/Node**: Automatic discovery of abandoned `node_modules` folders.

### 5. ♊️ Duplicate File Finder
* Ultra-fast 3-phase matching:
  1. Exact byte size grouping (instantly discards unique files).
  2. 4KB header prefix hash (discards non-matching file contents).
  3. Full SHA-256 validation (guarantees identical byte equality).
* Keeps the original file safe and marks copies for reversible trash recycling.

### 6. 🛠️ Data Rescue & Corrupted File Repair Studio
* **Format-Aware File Repair**:
  * **Videos (MP4 / MOV)**: Reconstructs severed `moov` atom indices caused by camera crashes or interrupted recordings using reference video sample grafting. Fast-start atom re-positioning.
  * **Photos (JPEG / PNG)**: Restores broken SOI (`0xFFD8`)/EOI boundary markers and missing PNG `IEND` trailer chunks.
  * **Documents & Archives (DOCX / XLSX / ZIP)**: Scans valid local file entries and synthesizes reconstructed Central Directory headers to salvage documents.
* **APFS Snapshot Rescue**:
  * Discovers hidden local APFS snapshots created by macOS and Time Machine.
  * Mounts snapshots read-only to browse and recover files that were deleted in past hours/days.
* **AutoSave & Crash Recovery Vault**:
  * Deep scans Microsoft Office AutoRecovery, Apple Pages/Keynote drafts, and macOS system auto-save vaults for lost or unsaved work.
  2. 4KB header prefix hash (discards non-matching file contents).
  3. Full SHA-256 validation (guarantees identical byte equality).
* Keeps the original file safe and marks copies for reversible trash recycling.

---

## 💰 Pricing & Monetization Strategy

* **Free Community Edition**:
  * Unlimited Storage Explorer (Sunburst map)
  * Basic cache overview
  * Application leftover diagnostic
* **Pro Edition (\$14.99 one-time lifetime / \$9.99 early bird)**:
  * Unlimited Smart Cleanup
  * Deep Residual Uninstaller
  * Developer Space Saver (Xcode, node_modules, Homebrew)
  * Duplicate Finder
  * Lifetime updates for v1.x
* **Family / Power User (\$24.99 one-time)**:
  * Valid on up to 3 personal Macs

---

## 🛠 Building & Running

### Prerequisites
* macOS 13.0+ (Ventura, Sonoma, Sequoia)
* Xcode 15+ / Swift 6.0+

### Run the Native SwiftUI Mac App
```bash
swift run DiskSweepApp
```

### Build as a Standalone macOS App Bundle (`Otence Arc.app`)
```bash
./scripts/build_app.sh
open "build/Otence Arc.app"
```

### Run the CLI Tool
```bash
# Quick storage diagnostic
swift run disksweep-cli clean-scan

# Developer caches scan (Xcode, simulators, Homebrew)
swift run disksweep-cli dev-scan

# Installed applications & residual files audit
swift run disksweep-cli apps

# Fast scan of a specific directory
swift run disksweep-cli scan ~/Downloads
```

### Run the Test Suite
```bash
swift test
```
