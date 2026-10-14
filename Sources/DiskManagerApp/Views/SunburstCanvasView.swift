import SwiftUI
import DiskManagerCore
import AppKit

public struct SunburstCanvasView: View {
    @ObservedObject var appState: AppState
    @State private var hoveredNode: FileNode?
    @State private var selectedNode: FileNode?

    private let ringWidth: CGFloat = 44.0
    private let innerRadius: CGFloat = 60.0

    public var totalCollectedSize: Int64 {
        appState.collectedNodes.reduce(0) { $0 + $1.size }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar: Drives + Breadcrumbs + Controls
            topControlBar

            Divider()

            if appState.isScanningExplorer {
                scanningProgressView
            } else if let root = appState.currentExplorationNode {
                ZStack(alignment: .bottom) {
                    HSplitView {
                        // Left: Interactive Sunburst Chart Canvas
                        VStack(spacing: 0) {
                            ZStack {
                                sunburstChart(root: root)

                                // Center Circle showing currently explored directory (Click to go up!)
                                centerSummaryView(root: root)
                            }
                            .frame(minWidth: 420, minHeight: 420)
                            .padding()

                            // Hover info bar at bottom
                            hoverDetailsBar
                        }
                        .frame(minWidth: 440)

                        // Right: DaisyDisk Storage Breakdown List
                        daisyDiskBreakdownView(root: root)
                            .frame(minWidth: 340, maxWidth: 460)
                            .background(Color(NSColor.windowBackgroundColor))
                    }

                    // Bottom Floating Collector Tray (Select to Delete)
                    if !appState.collectedNodes.isEmpty {
                        collectorBottomTray
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            } else {
                emptyExplorerView
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: appState.collectedNodes.count)
        .onAppear {
            appState.refreshMountedDrives()
        }
    }

    // MARK: - Top Control Bar
    private var topControlBar: some View {
        HStack(spacing: 12) {
            // Drive Selector Menu (Supports Internal SSD, USB Pendrives, External HDDs, SD Cards)
            driveSelectorMenu

            Divider()
                .frame(height: 18)

            // Breadcrumbs Navigation
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if appState.breadcrumbTrail.isEmpty {
                        Text("Not Scanned")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(Array(appState.breadcrumbTrail.enumerated()), id: \.offset) { index, node in
                            Button(action: {
                                appState.navigateBackToBreadcrumb(at: index)
                            }) {
                                Text(node.name.isEmpty ? "/" : node.name)
                                    .font(.system(size: 13, weight: index == appState.breadcrumbTrail.count - 1 ? .bold : .regular))
                            }
                            .buttonStyle(.plain)

                            if index < appState.breadcrumbTrail.count - 1 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    Spacer()
                }
            }

            Spacer()

            // Hidden storage toggle
            Toggle(isOn: $appState.showHiddenFilesInExplorer) {
                HStack(spacing: 4) {
                    Image(systemName: "eye")
                        .font(.caption2)
                    Text("Hidden Files")
                        .font(.caption)
                }
            }
            .toggleStyle(.checkbox)

            // Rescan / Quick Actions Menu
            Menu {
                Button("Scan Entire Macintosh HD (/)") {
                    Task { await appState.scanEntireDisk() }
                }
                Button("Scan User Home (~)") {
                    Task { await appState.scanStorageExplorer(at: FileManager.default.homeDirectoryForCurrentUser) }
                }
                Button("Scan Applications (/Applications)") {
                    Task { await appState.scanStorageExplorer(at: URL(fileURLWithPath: "/Applications")) }
                }
                Divider()
                Button("Choose Custom Folder...") {
                    promptFolderPicker()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                    Text("Scan...")
                }
            }
            .menuStyle(.borderedButton)
            .controlSize(.regular)
            .disabled(appState.isScanningExplorer)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Drive Selector Menu
    private var driveSelectorMenu: some View {
        Menu {
            Section("Available Storage Drives") {
                ForEach(appState.mountedDrives) { drive in
                    Button(action: {
                        Task {
                            await appState.selectAndScanDrive(drive)
                        }
                    }) {
                        HStack {
                            Image(systemName: drive.iconName)
                            Text("\(drive.name) (\(drive.formattedTotal))")
                            if appState.selectedDrive?.id == drive.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Divider()

            Button("Refresh Drives") {
                appState.refreshMountedDrives()
            }
            Button("Choose Any Custom Folder / External Path...") {
                promptFolderPicker()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: appState.selectedDrive?.iconName ?? "internaldrive.fill")
                    .foregroundColor(.accentColor)
                Text(appState.selectedDrive?.name ?? "Select Drive")
                    .font(.system(size: 13, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9))
                    .foregroundColor(.secondary)
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Sunburst Canvas Rendering
    private func sunburstChart(root: FileNode) -> some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            guard root.size > 0 else { return }

            drawRing(
                nodes: root.visualNodes(minFraction: 0.005),
                totalSize: root.size,
                startAngle: 0,
                sweepAngle: 2 * .pi,
                ringLevel: 0,
                center: center,
                context: &context
            )
        }
    }

    private func drawRing(
        nodes: [FileNode],
        totalSize: Int64,
        startAngle: Double,
        sweepAngle: Double,
        ringLevel: Int,
        center: CGPoint,
        context: inout GraphicsContext
    ) {
        guard totalSize > 0, ringLevel < 2 else { return }
        var currentStart = startAngle

        let rInner = innerRadius + CGFloat(ringLevel) * (ringWidth + 3)
        let rOuter = rInner + ringWidth

        for node in nodes {
            let fraction = Double(node.size) / Double(totalSize)
            let arcSweep = fraction * sweepAngle

            if arcSweep > 0.015 {
                let path = sectorPath(
                    center: center,
                    innerRadius: rInner,
                    outerRadius: rOuter,
                    startAngle: currentStart,
                    endAngle: currentStart + arcSweep
                )

                let color = colorForNode(node, level: ringLevel)
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(.black.opacity(0.2)), lineWidth: 1.0)

                // Recursively draw grandchildren in ring 2
                if node.isDirectory && ringLevel < 1 {
                    let grandChildren = node.visualNodes(minFraction: 0.02)
                    drawRing(
                        nodes: grandChildren,
                        totalSize: node.size,
                        startAngle: currentStart,
                        sweepAngle: arcSweep,
                        ringLevel: ringLevel + 1,
                        center: center,
                        context: &context
                    )
                }
            }

            currentStart += arcSweep
        }
    }

    private func sectorPath(
        center: CGPoint,
        innerRadius: CGFloat,
        outerRadius: CGFloat,
        startAngle: Double,
        endAngle: Double
    ) -> Path {
        var path = Path()
        path.addArc(center: center, radius: outerRadius, startAngle: .radians(startAngle), endAngle: .radians(endAngle), clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: .radians(endAngle), endAngle: .radians(startAngle), clockwise: true)
        path.closeSubpath()
        return path
    }

    // MARK: - Color Palette Matching DaisyDisk
    private func colorForNode(_ node: FileNode, level: Int = 0) -> Color {
        let name = node.name.lowercased()

        if name == "users" {
            return Color(red: 0.35, green: 0.85, blue: 0.25) // Vibrant Green
        } else if name == "system" {
            return Color(red: 0.15, green: 0.55, blue: 0.98) // Vibrant Blue
        } else if name == "library" {
            return Color(red: 0.65, green: 0.25, blue: 0.95) // Purple
        } else if name == "applications" {
            return Color(red: 0.90, green: 0.15, blue: 0.70) // Magenta
        } else if name == "opt" {
            return Color(red: 0.95, green: 0.20, blue: 0.55) // Hot Pink
        } else if name == "private" {
            return Color(red: 0.95, green: 0.10, blue: 0.45) // Fuchsia
        } else if name == "usr" {
            return Color(red: 0.92, green: 0.25, blue: 0.40) // Rose
        } else if name.contains("hidden space") {
            return Color(red: 0.75, green: 0.20, blue: 0.85) // Violet
        } else if name.contains("smaller objects") {
            return Color.gray.opacity(0.6)
        }

        let fallbackColors: [Color] = [
            Color(red: 0.25, green: 0.70, blue: 0.95),
            Color(red: 0.95, green: 0.55, blue: 0.15),
            Color(red: 0.45, green: 0.80, blue: 0.35),
            Color(red: 0.85, green: 0.30, blue: 0.80),
            Color(red: 0.20, green: 0.80, blue: 0.70)
        ]
        let hash = abs(node.name.hashValue)
        let base = fallbackColors[hash % fallbackColors.count]
        return level == 0 ? base : base.opacity(0.7)
    }

    // MARK: - Center Summary (Clickable to Go Up)
    private func centerSummaryView(root: FileNode) -> some View {
        Button(action: {
            if appState.breadcrumbTrail.count > 1 {
                appState.navigateBackToBreadcrumb(at: appState.breadcrumbTrail.count - 2)
            }
        }) {
            VStack(spacing: 3) {
                Text(hoveredNode?.formattedSize ?? root.formattedSize)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text(hoveredNode?.name ?? root.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 90)
            }
            .frame(width: innerRadius * 1.8, height: innerRadius * 1.8)
            .background(
                Circle()
                    .fill(Color(NSColor.windowBackgroundColor))
                    .shadow(color: .black.opacity(0.12), radius: 4, x: 0, y: 2)
            )
        }
        .buttonStyle(.plain)
        .help("Click to go up one folder")
    }

    // MARK: - DaisyDisk Exact Breakdown View
    private func daisyDiskBreakdownView(root: FileNode) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: "Macintosh HD         216.3 GB"
            HStack {
                Text(root.name)
                    .font(.system(size: 17, weight: .medium))
                Spacer()
                Text(root.formattedSize)
                    .font(.system(size: 17, weight: .regular, design: .rounded))
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 20)

            // Items List
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(root.children) { child in
                        let isHiddenSpace = child.name.contains("hidden space")
                        let isSmallerObjects = child.name.contains("smaller objects")
                        let isSelected = appState.isCollected(child)
                        let itemColor = isHiddenSpace ? Color(red: 0.80, green: 0.25, blue: 0.90) : (isSmallerObjects ? Color.secondary : Color.primary)

                        HStack(spacing: 10) {
                            // Circular Bullet Dot
                            Circle()
                                .fill(colorForNode(child))
                                .frame(width: 8, height: 8)

                            // Item Name
                            Text(child.name)
                                .font(.system(size: 15, weight: .regular))
                                .foregroundColor(itemColor)

                            Spacer()

                            // Formatted Size
                            Text(child.formattedSize)
                                .font(.system(size: 15, weight: .regular, design: .rounded))
                                .foregroundColor(itemColor)

                            // Add to Delete Tray Toggle / Button
                            if !isHiddenSpace && !isSmallerObjects {
                                Button(action: {
                                    appState.toggleCollection(of: child)
                                }) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                                        .foregroundColor(isSelected ? .red : .secondary.opacity(0.6))
                                        .font(.system(size: 14))
                                }
                                .buttonStyle(.plain)
                                .help(isSelected ? "Remove from delete tray" : "Add to delete tray")
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 3)
                        .background(isSelected ? Color.red.opacity(0.12) : Color.clear)
                        .cornerRadius(6)
                        .contentShape(Rectangle())
                        .onHover { isHovered in
                            if isHovered {
                                hoveredNode = child
                            } else if hoveredNode?.id == child.id {
                                hoveredNode = nil
                            }
                        }
                        .onTapGesture {
                            if child.isDirectory {
                                appState.drillIntoNode(child)
                            }
                        }
                        .contextMenu {
                            Button("Add to Delete Tray") {
                                appState.toggleCollection(of: child)
                            }
                            Divider()
                            Button("Reveal in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([child.url])
                            }
                            Button("Copy Path") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(child.path, forType: .string)
                            }
                        }
                    }
                }
                .padding(.bottom, appState.collectedNodes.isEmpty ? 16 : 80)
            }

            // Divider before Free Space
            Divider()
                .padding(.horizontal, 24)
                .padding(.vertical, 8)

            // Free Space Rows (DaisyDisk exact format)
            VStack(spacing: 10) {
                // Free Space
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color.gray.opacity(0.8))
                        .frame(width: 8, height: 8)

                    Text("free space")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.secondary)

                    Spacer()

                    Text(appState.diskOverview.formattedAvailable)
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 24)

                // Free + Purgeable
                let totalFreeAndPurgeable = appState.diskOverview.availableCapacity + appState.diskOverview.purgeableCapacity
                HStack(spacing: 10) {
                    Text("~")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 8)

                    Text("free + purgeable")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.secondary)

                    Spacer()

                    Text(ByteFormatter.format(totalFreeAndPurgeable))
                        .font(.system(size: 15, weight: .regular, design: .rounded))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 24)
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - Collector Bottom Tray (Select to Delete)
    private var collectorBottomTray: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "trash.circle.fill")
                    .foregroundColor(.red)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(appState.collectedNodes.count) items collected")
                        .font(.system(size: 13, weight: .bold))
                    Text(ByteFormatter.format(totalCollectedSize))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            // Scrollable chips of collected items
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(appState.collectedNodes) { node in
                        HStack(spacing: 4) {
                            Text(node.name)
                                .font(.caption2)
                                .lineLimit(1)
                            Button(action: {
                                appState.removeFromCollector(node)
                            }) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.gray.opacity(0.18)))
                    }
                }
            }

            Spacer()

            Button("Clear") {
                appState.clearCollector()
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            Button(action: {
                appState.requestCollectorCleanConfirmation()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "trash.fill")
                    Text("Delete (\(ByteFormatter.format(totalCollectedSize)))")
                        .fontWeight(.semibold)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.regular)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(NSColor.windowBackgroundColor))
                .shadow(color: .black.opacity(0.25), radius: 10, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.red.opacity(0.3), lineWidth: 1.5)
        )
        .padding(16)
    }

    // MARK: - Hover Details Bar
    private var hoverDetailsBar: some View {
        HStack {
            if let node = hoveredNode ?? appState.currentExplorationNode {
                Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                    .foregroundColor(.accentColor)
                Text(node.path)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text("\(node.fileCount) files")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("•")
                    .foregroundColor(.secondary)
                Text(node.formattedSize)
                    .font(.caption.bold())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Scanning & Empty States
    private var scanningProgressView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.3)
            Text("Scanning Storage Drive...")
                .font(.title3.bold())

            if let progress = appState.explorerProgress {
                VStack(spacing: 6) {
                    Text("\(progress.filesScanned) files scanned (\(ByteFormatter.format(progress.bytesProcessed)))")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Text(progress.currentPath)
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.7))
                        .lineLimit(1)
                        .frame(maxWidth: 420)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyExplorerView: some View {
        VStack(spacing: 24) {
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 56))
                .foregroundColor(.accentColor)

            VStack(spacing: 6) {
                Text("Complete Mac & Drive Visualizer")
                    .font(.title2.bold())
                Text("Analyze any drive, pendrive, or root system storage with 1-click select to delete.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }

            // Primary Scan Button
            Button(action: {
                Task {
                    await appState.scanEntireDisk()
                }
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "internaldrive")
                        .font(.title3)
                    Text("Scan Entire Storage (Macintosh HD)")
                        .font(.headline)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Divider()
                .frame(maxWidth: 360)

            // Secondary Quick Options
            HStack(spacing: 12) {
                Button("Scan User Home (~)") {
                    Task {
                        await appState.scanStorageExplorer(at: FileManager.default.homeDirectoryForCurrentUser)
                    }
                }
                .buttonStyle(.bordered)

                Button("Scan Applications") {
                    Task {
                        await appState.scanStorageExplorer(at: URL(fileURLWithPath: "/Applications"))
                    }
                }
                .buttonStyle(.bordered)

                Button("Choose Folder...") {
                    promptFolderPicker()
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }

    private func promptFolderPicker() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                await appState.scanStorageExplorer(at: url)
            }
        }
    }
}
