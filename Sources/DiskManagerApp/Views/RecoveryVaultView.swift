import SwiftUI
import DiskManagerCore
import UniformTypeIdentifiers

public enum RescueSubTab: String, CaseIterable, Identifiable {
    case repair = "File Repair"
    case snapshots = "System Snapshots"
    case drafts = "Auto-Saved Drafts"
    case undo = "Recently Cleaned"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .repair: return "wrench.and.screwdriver.fill"
        case .snapshots: return "camera.metering.matrix"
        case .drafts: return "clock.arrow.circlepath"
        case .undo: return "arrow.uturn.backward.circle.fill"
        }
    }
}

public struct RecoveryVaultView: View {
    @ObservedObject var appState: AppState
    @State private var selectedSubTab: RescueSubTab = .repair

    // Repair Studio State
    @State private var selectedCorruptedFileURL: URL?
    @State private var isTargetedForDrop = false
    @State private var alertMessage: String?
    @State private var showAlert = false

    public var body: some View {
        VStack(spacing: 0) {
            // Apple Style Two-Tier Header
            headerBar

            Divider()

            // Sub-Tab Content Switcher
            switch selectedSubTab {
            case .repair:
                fileRepairStudioView
            case .snapshots:
                apfsSnapshotsView
            case .drafts:
                unsavedDraftsView
            case .undo:
                trashUndoView
            }
        }
        .alert("Rescue & Repair", isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .onAppear {
            appState.reloadRecoverySessions()
            Task {
                await appState.refreshLocalSnapshots()
                await appState.scanLostFiles()
            }
        }
    }

    // MARK: - Header Bar & Sub-Tab Bar (Apple System Settings / Disk Utility Aesthetic)

    private var headerBar: some View {
        VStack(spacing: 12) {
            // Row 1: Icon, Title, and Context Actions
            HStack(alignment: .center, spacing: 14) {
                AppleSidebarBadge(
                    systemName: "lifepreserver.fill",
                    gradient: [Color(red: 0.12, green: 0.72, blue: 0.65), Color(red: 0.08, green: 0.55, blue: 0.82)],
                    size: 38,
                    cornerRadius: 10
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text("Rescue & Repair")
                        .font(.title3.bold())
                    Text("Repair unplayable videos and photos, or recover files from backups and drafts.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Spacer()

                // Contextual Secondary Action Button
                if selectedSubTab == .repair && selectedCorruptedFileURL != nil {
                    Button(action: resetRepairSelection) {
                        HStack(spacing: 5) {
                            Image(systemName: "xmark.circle")
                            Text("Clear File")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                } else if selectedSubTab == .snapshots {
                    Button(action: {
                        Task { await appState.refreshLocalSnapshots() }
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                            Text("Refresh Snapshots")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                } else if selectedSubTab == .drafts {
                    Button(action: {
                        Task { await appState.scanLostFiles() }
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                            Text("Rescan Vaults")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                } else if selectedSubTab == .undo {
                    Button(action: {
                        RecoveryManager.openSystemTrash()
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: "trash")
                            Text("Open macOS Trash")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }
            }

            // Row 2: Clean, Wide Apple Segmented Bar (Fixes vertical label clipping bug)
            HStack {
                Picker("", selection: $selectedSubTab) {
                    ForEach(RescueSubTab.allCases) { tab in
                        Label(tab.rawValue, systemImage: tab.icon)
                            .tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden() // Hides SwiftUI internal label so it never clips vertically
                .frame(maxWidth: 580)

                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(Color(NSColor.windowBackgroundColor))
    }

    // MARK: - 1. File Repair Studio View

    private var fileRepairStudioView: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Interactive Drag & Drop Studio Card
                repairDropzone

                // Live Diagnosis Panel
                if appState.isDiagnosingFile {
                    HStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Analyzing file byte structures and container atoms...")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(NSColor.controlBackgroundColor))
                    )
                } else if let diag = appState.repairDiagnosis {
                    diagnosisResultCard(diag: diag)
                }

                // Repair Success Result Banner
                if let result = appState.lastRepairResult {
                    repairResultBanner(result: result)
                }

                // Format-Aware Capabilities Showcase
                formatCapabilitiesShowcase
            }
            .padding(20)
        }
    }

    // MARK: - Dropzone Card (Elevated Apple Pro Design)

    private var repairDropzone: some View {
        VStack(spacing: 16) {
            // Icon Badge
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: isTargetedForDrop
                                ? [Color.accentColor.opacity(0.25), Color.teal.opacity(0.2)]
                                : [Color.accentColor.opacity(0.12), Color.teal.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 68, height: 68)

                Image(systemName: isTargetedForDrop ? "arrow.down.doc.fill" : "wrench.and.screwdriver.fill")
                    .font(.system(size: 28))
                    .foregroundColor(isTargetedForDrop ? .accentColor : Color(red: 0.12, green: 0.65, blue: 0.75))
                    .scaleEffect(isTargetedForDrop ? 1.1 : 1.0)
                    .animation(.spring(response: 0.25), value: isTargetedForDrop)
            }

            // Headline & Explanation
            VStack(spacing: 6) {
                Text(selectedCorruptedFileURL?.lastPathComponent ?? "Drop Corrupted Video, Photo, or Document")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)

                Text("Drag any unplayable or damaged file directly here, or choose from your Mac.")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            // Format Badges Pill Row
            HStack(spacing: 8) {
                formatChip(name: "MP4 / MOV", icon: "video.fill", color: .purple)
                formatChip(name: "JPEG / PNG", icon: "photo.fill", color: .blue)
                formatChip(name: "DOCX / XLSX", icon: "doc.text.fill", color: .orange)
                formatChip(name: "ZIP Archives", icon: "archivebox.fill", color: .teal)
            }
            .padding(.top, 2)

            // Primary File Chooser Action Button
            HStack(spacing: 10) {
                Button(action: selectFileForRepair) {
                    HStack(spacing: 7) {
                        Image(systemName: "plus.circle.fill")
                        Text(selectedCorruptedFileURL == nil ? "Choose File from Mac..." : "Choose Another File...")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)

                if selectedCorruptedFileURL != nil {
                    Button("Reset", role: .cancel) {
                        resetRepairSelection()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 24)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    isTargetedForDrop ? Color.accentColor : Color(NSColor.separatorColor).opacity(0.4),
                    style: StrokeStyle(lineWidth: isTargetedForDrop ? 2.5 : 1.0, dash: isTargetedForDrop ? [6, 4] : [])
                )
        )
        .shadow(color: Color.black.opacity(0.04), radius: 6, y: 2)
        .onDrop(of: [.fileURL], isTargeted: $isTargetedForDrop) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url = url else { return }
                DispatchQueue.main.async {
                    self.selectedCorruptedFileURL = url
                    Task {
                        await appState.diagnoseFileForRepair(fileURL: url)
                    }
                }
            }
            return true
        }
    }

    private func formatChip(name: String, icon: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10))
                .foregroundColor(color)
            Text(name)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(color.opacity(0.09))
        )
    }

    // MARK: - Diagnosis Result Card

    private func diagnosisResultCard(diag: CorruptionDiagnosis) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header: File Info & Severity Pill
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                        .frame(width: 36, height: 36)
                    Image(systemName: diag.fileType.systemIcon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.accentColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(diag.fileName)
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                    Text("\(diag.fileType.rawValue) • \(diag.formattedSize)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                severityBadge(diag.severity)
            }

            Divider()

            // Diagnostics Checklist
            VStack(alignment: .leading, spacing: 8) {
                Text("Structural Diagnostics")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.secondary)

                ForEach(diag.issues, id: \.self) { issue in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: diag.severity == .healthy ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(diag.severity == .healthy ? .green : .orange)
                            .padding(.top, 1)

                        Text(issue)
                            .font(.system(size: 12))
                            .foregroundColor(.primary)
                    }
                }
            }

            // Proposed Repair Strategy
            VStack(alignment: .leading, spacing: 4) {
                Text("Recommended Repair Strategy")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.secondary)

                Text(diag.proposedAction)
                    .font(.system(size: 12))
                    .foregroundColor(.primary)
            }

            // Reference File Card (When Moov Atom is missing)
            if diag.requiresReferenceFile {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "video.badge.plus")
                            .foregroundColor(.accentColor)
                            .font(.system(size: 14, weight: .semibold))
                        Text("Sample Video Needed to Fix Playback")
                            .font(.system(size: 13, weight: .bold))
                    }

                    Text("This video was cut short while recording (like a dead battery or sudden crash). Select another working video from the same phone or camera so Otence Arc can fix it.")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    HStack(spacing: 10) {
                        Button(action: selectReferenceVideo) {
                            HStack(spacing: 6) {
                                Image(systemName: "video.fill")
                                Text(appState.referenceVideoURL?.lastPathComponent ?? "Choose Working Sample Video...")
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)

                        if appState.referenceVideoURL != nil {
                            Label("Reference Loaded", systemImage: "checkmark.circle.fill")
                                .font(.caption.bold())
                                .foregroundColor(.green)
                        }
                    }
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.accentColor.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.accentColor.opacity(0.2), lineWidth: 1)
                )
            }

            Divider()

            // Action Button Row
            HStack {
                Spacer()

                Button(action: {
                    guard let url = selectedCorruptedFileURL else { return }
                    Task {
                        await appState.repairSelectedFile(fileURL: url)
                    }
                }) {
                    HStack(spacing: 8) {
                        if appState.isRepairingFile {
                            ProgressView()
                                .controlSize(.small)
                            Text("Reconstructing File...")
                        } else {
                            Image(systemName: "wand.and.stars")
                            Text("Repair & Export File")
                        }
                    }
                    .font(.system(size: 13, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(appState.isRepairingFile || (diag.requiresReferenceFile && appState.referenceVideoURL == nil))
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 1)
        )
    }

    private func severityBadge(_ severity: CorruptionSeverity) -> some View {
        let (color, icon, text): (Color, String, String) = {
            switch severity {
            case .healthy: return (.green, "checkmark.circle.fill", "Healthy")
            case .minor: return (.blue, "info.circle.fill", "Minor Issue")
            case .moderate: return (.orange, "wrench.and.screwdriver.fill", "Reconstructable")
            case .severe: return (.red, "exclamationmark.octagon.fill", "Severe")
            }
        }()

        return HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(text)
                .font(.system(size: 11, weight: .bold))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.16)))
        .foregroundColor(color)
    }

    private func repairResultBanner(result: RepairResult) -> some View {
        HStack(spacing: 14) {
            Image(systemName: result.isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 26))
                .foregroundColor(result.isSuccess ? .green : .red)

            VStack(alignment: .leading, spacing: 2) {
                Text(result.isSuccess ? "File Successfully Repaired" : "Repair Encountered Issues")
                    .font(.system(size: 14, weight: .bold))
                Text(result.message)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if let outURL = result.outputURL {
                Button(action: {
                    NSWorkspace.shared.activateFileViewerSelecting([outURL])
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                        Text("Reveal in Finder")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(result.isSuccess ? Color.green.opacity(0.12) : Color.red.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(result.isSuccess ? Color.green.opacity(0.35) : Color.red.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Format Capabilities Showcase Cards (Apple Style Grid)

    private var formatCapabilitiesShowcase: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("What Otence Arc Can Repair")
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Text("Repairs common file corruption")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 14) {
                capabilityCard(
                    icon: "video.fill",
                    color: .purple,
                    title: "Videos (MP4 / MOV)",
                    desc: "Fixes unplayable videos when recording cut off unexpectedly (such as a battery drop or app crash), so they play smoothly.",
                    tags: ["Crashed Videos", "Playable Fix"]
                )

                capabilityCard(
                    icon: "photo.fill",
                    color: .blue,
                    title: "Photos (JPEG / PNG)",
                    desc: "Repairs damaged or incomplete photo headers so Apple Preview and other apps can open and display them again.",
                    tags: ["Header Repair", "Photo Fix"]
                )

                capabilityCard(
                    icon: "doc.text.fill",
                    color: .orange,
                    title: "Documents (Office / ZIP)",
                    desc: "Recovers damaged Word, Excel, and ZIP archives that give an error saying 'The file is corrupt and cannot be opened'.",
                    tags: ["Unreadable Docs", "Archive Rescue"]
                )
            }
        }
        .padding(.top, 6)
    }

    private func capabilityCard(
        icon: String,
        color: Color,
        title: String,
        desc: String,
        tags: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // Icon & Title
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(color.opacity(0.15))
                        .frame(width: 30, height: 30)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(color)
                }

                Text(title)
                    .font(.system(size: 13, weight: .bold))
            }

            // Description
            Text(desc)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            // Tags
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { tag in
                    Text(tag)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(color)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(color.opacity(0.1)))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(0.3), lineWidth: 0.5)
        )
    }

    private func resetRepairSelection() {
        selectedCorruptedFileURL = nil
        appState.repairDiagnosis = nil
        appState.lastRepairResult = nil
        appState.referenceVideoURL = nil
    }

    private func selectFileForRepair() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.title = "Select Corrupted File to Diagnose & Repair"

        if panel.runModal() == .OK, let url = panel.url {
            self.selectedCorruptedFileURL = url
            Task {
                await appState.diagnoseFileForRepair(fileURL: url)
            }
        }
    }

    private func selectReferenceVideo() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.mpeg4Movie, .quickTimeMovie, .movie]
        panel.title = "Select Intact Sample Video from Same Camera"

        if panel.runModal() == .OK, let url = panel.url {
            appState.referenceVideoURL = url
        }
    }

    // MARK: - 2. APFS Snapshots View

    private var apfsSnapshotsView: some View {
        VStack(spacing: 0) {
            // Snapshot Explanation Banner
            HStack(spacing: 12) {
                Image(systemName: "camera.badge.clock.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.accentColor)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Time Machine & System Snapshots")
                        .font(.system(size: 14, weight: .bold))
                    Text("macOS creates restore points before system updates and backups. If you deleted a file recently, you can browse earlier snapshots and copy it back.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .padding(16)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            if appState.isScanningSnapshots {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Discovering APFS snapshots on disk...")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .frame(maxHeight: .infinity)
            } else if appState.localSnapshots.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "camera.metering.unknown")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)
                    Text("No Local APFS Snapshots Found")
                        .font(.title3.bold())
                    Text("No local snapshots exist on the main disk right now. Enable Time Machine in System Settings to keep automatic hourly safety snapshots.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxHeight: .infinity)
                .padding(20)
            } else {
                List(appState.localSnapshots) { snapshot in
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.accentColor.opacity(0.12))
                                .frame(width: 34, height: 34)
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 15))
                                .foregroundColor(.accentColor)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(snapshot.dateString)
                                .font(.system(size: 13, weight: .bold))
                            Text(snapshot.name)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Button("Browse in Finder") {
                            Task {
                                let (mountURL, error) = await APFSSnapshotRescue.shared.mountSnapshot(snapshot: snapshot)
                                if let url = mountURL {
                                    NSWorkspace.shared.open(url)
                                } else {
                                    self.alertMessage = error ?? "Failed to mount snapshot."
                                    self.showAlert = true
                                }
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
    }

    // MARK: - 3. Unsaved Drafts & Crash Recovery Vault

    private var unsavedDraftsView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.system(size: 22))
                    .foregroundColor(.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Auto-Saved Drafts & Crash Recovery")
                        .font(.system(size: 14, weight: .bold))
                    Text("Finds unsaved documents from Microsoft Office, Pages, Keynote, and apps that closed unexpectedly.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .padding(16)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            if appState.isScanningLostFiles {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Scanning for auto-saved drafts and recovery folders...")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .frame(maxHeight: .infinity)
            } else if appState.lostFiles.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "doc.badge.checkmark")
                        .font(.system(size: 40))
                        .foregroundColor(.green)
                    Text("No Orphaned Drafts Found")
                        .font(.title3.bold())
                    Text("All document autosaves and crash recovery vaults are currently clean.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxHeight: .infinity)
                .padding(20)
            } else {
                List(appState.lostFiles) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.iconName)
                            .font(.system(size: 18))
                            .foregroundColor(.accentColor)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(size: 13, weight: .bold))
                            Text("\(item.sourceVault) • \(item.formattedSize) • \(item.formattedDate)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Button("Recover to Desktop") {
                            Task {
                                if let recovered = await appState.recoverLostFile(item) {
                                    NSWorkspace.shared.activateFileViewerSelecting([recovered])
                                }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
    }

    // MARK: - 4. Trash Undo View

    private var trashUndoView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.uturn.backward.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.green)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Recently Cleaned Files")
                        .font(.system(size: 14, weight: .bold))
                    Text("Items cleaned in Otence Arc are moved to Trash first. You can put any file back in its original folder anytime.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }

                Spacer()
            }
            .padding(16)
            .background(Color(NSColor.controlBackgroundColor))

            Divider()

            if appState.recoverySessions.isEmpty {
                emptyRecoveryView
            } else {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(appState.recoverySessions) { session in
                            sessionCard(session: session)
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    private var emptyRecoveryView: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "arrow.uturn.backward.circle")
                    .font(.system(size: 34))
                    .foregroundColor(.accentColor)
            }

            VStack(spacing: 6) {
                Text("No Cleaned Files Yet")
                    .font(.title3.bold())
                Text("When you clean caches or duplicates, they will appear here so you can easily restore them if needed.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
        }
        .frame(maxHeight: .infinity)
        .padding(20)
    }

    private func sessionCard(session: RecoverySession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.green.opacity(0.12))
                        .frame(width: 32, height: 32)
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 14))
                        .foregroundColor(.green)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.sessionName)
                        .font(.system(size: 14, weight: .semibold))
                    Text(session.formattedDate)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Text("\(session.items.count) files (\(session.formattedTotalSize))")
                    .font(.caption)
                    .foregroundColor(.secondary)

                if session.unrestoredCount > 0 {
                    Button(action: {
                        Task {
                            let count = await appState.restoreSession(session)
                            self.alertMessage = "Successfully restored \(count) file(s) to their original locations."
                            self.showAlert = true
                        }
                    }) {
                        Text("Restore All (\(session.unrestoredCount))")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.accentColor)
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            VStack(spacing: 6) {
                ForEach(session.items) { item in
                    itemRow(item: item)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(0.3), lineWidth: 0.5)
        )
    }

    private func itemRow(item: RecoverableItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.category.iconName)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.fileName)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(item.originalPath)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(item.formattedSize)
                .font(.system(size: 11, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.secondary)

            if item.isRestored {
                Label("Restored", systemImage: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundColor(.green)
            } else if !item.isStillInTrash {
                Text("Emptied from Trash")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                Button("Restore") {
                    Task {
                        do {
                            try await appState.restoreSingleItem(item)
                            self.alertMessage = "Restored '\(item.fileName)' to \(item.originalPath)"
                            self.showAlert = true
                        } catch {
                            self.alertMessage = "Failed to restore: \(error.localizedDescription)"
                            self.showAlert = true
                        }
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.vertical, 3)
    }
}
