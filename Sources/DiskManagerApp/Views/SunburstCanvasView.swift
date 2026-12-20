import SwiftUI
import DiskManagerCore
import AppKit
import QuickLook

public struct SunburstCanvasView: View {
    @ObservedObject var appState: AppState
    @State private var hoveredNode: FileNode?
    @State private var selectedNode: FileNode?

    private let ringWidth: CGFloat = 40.0
    private let innerRadius: CGFloat = 55.0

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

                                if appState.isExpandingNode {
                                    VStack(spacing: 6) {
                                        ProgressView()
                                            .controlSize(.regular)
                                        Text("Scanning...")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundColor(.secondary)
                                    }
                                    .offset(y: 75)
                                }
                            }
                            .frame(minWidth: 280, minHeight: 380)
                            .padding(12)

                            // Hover info bar at bottom
                            hoverDetailsBar
                        }
                        .frame(minWidth: 280, idealWidth: 400, maxWidth: .infinity)

                        // Right: Responsive DaisyDisk Storage Breakdown List
                        daisyDiskBreakdownView(root: root)
                            .frame(minWidth: 240, idealWidth: 310, maxWidth: 450)
                            .background(Color(NSColor.windowBackgroundColor))
                    }

                    // Bottom Floating Collector Tray (Select to Delete)
                    if !appState.collectedNodes.isEmpty {
                        collectorBottomTray
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .task(id: root.id) {
                    if root.isDirectory && root.children.isEmpty {
                        await appState.expandNode(root)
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

    // MARK: - Top Control Bar (Apple Unified Toolbar Style)
    private var topControlBar: some View {
        HStack(spacing: 10) {
            // Drive Selector Menu
            driveSelectorMenu

            Divider()
                .frame(height: 16)

            // Apple Finder Path Bar
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    if appState.breadcrumbTrail.isEmpty {
                        Text("Storage Explorer")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(Array(appState.breadcrumbTrail.enumerated()), id: \.offset) { index, node in
                            Button(action: {
                                appState.navigateBackToBreadcrumb(at: index)
                            }) {
                                HStack(spacing: 4) {
                                    if index == 0 {
                                        Image(systemName: appState.selectedDrive?.iconName ?? "internaldrive.fill")
                                            .font(.system(size: 11))
                                            .foregroundColor(.accentColor)
                                    } else {
                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 11))
                                            .foregroundColor(Color(red: 0.25, green: 0.65, blue: 0.95))
                                    }
                                    Text(node.name.isEmpty ? "/" : node.name)
                                        .font(.system(size: 12, weight: index == appState.breadcrumbTrail.count - 1 ? .semibold : .regular))
                                        .foregroundColor(index == appState.breadcrumbTrail.count - 1 ? .primary : .secondary)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(index == appState.breadcrumbTrail.count - 1 ? Color.gray.opacity(0.14) : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)

                            if index < appState.breadcrumbTrail.count - 1 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(.secondary.opacity(0.5))
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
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

            // Sort Menu
            Menu {
                ForEach(ExplorerSortOption.allCases) { option in
                    Button(action: {
                        appState.explorerSortOption = option
                    }) {
                        HStack {
                            Text(option.rawValue)
                            if appState.explorerSortOption == option {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: appState.explorerSortOption.iconName)
                        .font(.system(size: 11, weight: .semibold))
                    Text(appState.explorerSortOption.rawValue)
                        .font(.system(size: 12))
                }
            }
            .menuStyle(.borderedButton)
            .controlSize(.small)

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
                HStack(spacing: 5) {
                    Image(systemName: "arrow.clockwise")
                    Text("Scan...")
                }
            }
            .menuStyle(.borderedButton)
            .controlSize(.small)
            .disabled(appState.isScanningExplorer)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color(NSColor.windowBackgroundColor))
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
            HStack(spacing: 5) {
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
            return Color(red: 0.35, green: 0.85, blue: 0.25)
        } else if name == "system" {
            return Color(red: 0.15, green: 0.55, blue: 0.98)
        } else if name == "library" {
            return Color(red: 0.65, green: 0.25, blue: 0.95)
        } else if name == "applications" {
            return Color(red: 0.90, green: 0.15, blue: 0.70)
        } else if name == "opt" {
            return Color(red: 0.95, green: 0.20, blue: 0.55)
        } else if name == "private" {
            return Color(red: 0.95, green: 0.10, blue: 0.45)
        } else if name == "usr" {
            return Color(red: 0.92, green: 0.25, blue: 0.40)
        } else if name.contains("hidden space") {
            return Color(red: 0.75, green: 0.20, blue: 0.85)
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

    // MARK: - Center Summary (Apple Circular Widget Style)
    private func centerSummaryView(root: FileNode) -> some View {
        Button(action: {
            if appState.breadcrumbTrail.count > 1 {
                appState.navigateBackToBreadcrumb(at: appState.breadcrumbTrail.count - 2)
            }
        }) {
            VStack(spacing: 2) {
                Text(hoveredNode?.formattedSize ?? root.formattedSize)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: true, vertical: false)
                Text(hoveredNode?.name ?? root.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 88)
            }
            .frame(width: innerRadius * 1.85, height: innerRadius * 1.85)
            .background(
                Circle()
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.14), radius: 6, x: 0, y: 2)
            )
            .overlay(
                Circle()
                    .stroke(Color(NSColor.separatorColor).opacity(0.4), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .help("Click to navigate up one folder level")
    }

    // MARK: - DaisyDisk Responsive Breakdown View
    private func daisyDiskBreakdownView(root: FileNode) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header: "Macintosh HD         214.34 GB"
            HStack(spacing: 8) {
                Text(root.name)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                Text(root.formattedSize)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(2)

                if root.isDirectory {
                    Button(action: {
                        Task {
                            await appState.expandNode(root, force: true)
                        }
                    }) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Rescan this folder")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 20)
            .padding(.bottom, 10)

            // In-List Sort Toolbar
            HStack {
                Text("SORTED BY")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
                    .tracking(0.5)

                Spacer()

                Menu {
                    ForEach(ExplorerSortOption.allCases) { option in
                        Button(action: {
                            appState.explorerSortOption = option
                        }) {
                            HStack {
                                Text(option.rawValue)
                                if appState.explorerSortOption == option {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: appState.explorerSortOption.iconName)
                            .font(.system(size: 10, weight: .semibold))
                        Text(appState.explorerSortOption.rawValue)
                            .font(.system(size: 11, weight: .medium))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(NSColor.controlBackgroundColor))
                    .cornerRadius(5)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)

            // Items List
            ScrollView {
                let displayChildren = root.sortedChildren(by: appState.explorerSortOption)
                if displayChildren.isEmpty {
                    if appState.isExpandingNode {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Scanning folder contents...")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 24)
                    } else {
                        VStack(spacing: 10) {
                            Text("Folder has no items or contents not yet loaded.")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                            Button(action: {
                                Task {
                                    await appState.expandNode(root, force: true)
                                }
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.clockwise")
                                    Text("Deep Scan This Folder")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 24)
                    }
                } else {
                    VStack(spacing: 8) {
                        ForEach(displayChildren) { child in
                        let isHiddenSpace = child.name.contains("hidden space")
                        let isSmallerObjects = child.name.contains("smaller objects")
                        let isSelected = appState.isCollected(child)
                        let itemColor = isHiddenSpace ? Color(red: 0.80, green: 0.25, blue: 0.90) : (isSmallerObjects ? Color.secondary : Color.primary)

                        HStack(spacing: 8) {
                            // Circular Bullet Dot
                            Circle()
                                .fill(colorForNode(child))
                                .frame(width: 8, height: 8)

                            if !isHiddenSpace && !isSmallerObjects {
                                Image(systemName: child.isDirectory ? "folder.fill" : "doc.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(colorForNode(child).opacity(0.85))
                            }

                            // Item Name
                            Text(child.name)
                                .font(.system(size: 13, weight: .regular))
                                .foregroundColor(itemColor)
                                .lineLimit(1)
                                .truncationMode(.tail)

                            Spacer(minLength: 8)

                            // Formatted Size (NEVER CLIPPED)
                            Text(child.formattedSize)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(itemColor)
                                .fixedSize(horizontal: true, vertical: false)
                                .layoutPriority(2)

                            // QuickLook Preview (DaisyDisk parity)
                            if !isHiddenSpace && !isSmallerObjects {
                                Button(action: {
                                    appState.previewNode(child)
                                }) {
                                    Image(systemName: "eye")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary.opacity(0.8))
                                }
                                .buttonStyle(.plain)
                                .help("QuickLook Preview (Space)")
                            }

                            // Add to Delete Tray Toggle / Button or Safety Stopper
                            if isHiddenSpace {
                                Button(action: {
                                    appState.showHiddenSpaceSheet = true
                                }) {
                                    Image(systemName: "info.circle.fill")
                                        .foregroundColor(.purple)
                                        .font(.system(size: 13))
                                }
                                .buttonStyle(.plain)
                                .help("Inspect APFS Snapshots & Hidden Space")
                            } else if isSmallerObjects || child.isVirtual {
                                // No action for virtual/smaller objects cluster
                            } else if SystemSafeguards.isProtected(url: child.url) {
                                Button(action: {
                                    appState.safetyAlertMessage = "'\(child.name)' is protected by macOS and cannot be removed."
                                    appState.showSafetyAlert = true
                                }) {
                                    Image(systemName: "lock.shield.fill")
                                        .foregroundColor(.secondary)
                                        .font(.system(size: 13))
                                }
                                .buttonStyle(.plain)
                                .help("Protected by Safety Stopper (SIP)")
                            } else {
                                Button(action: {
                                    appState.toggleCollection(of: child)
                                }) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                                        .foregroundColor(isSelected ? .red : .secondary.opacity(0.6))
                                        .font(.system(size: 13))
                                }
                                .buttonStyle(.plain)
                                .layoutPriority(1)
                                .help(isSelected ? "Remove from delete tray" : "Add to delete tray")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.red.opacity(0.12) : (hoveredNode?.id == child.id ? Color.gray.opacity(0.1) : Color.clear))
                        )
                        .contentShape(Rectangle())
                        .onHover { isHovered in
                            if isHovered {
                                hoveredNode = child
                            } else if hoveredNode?.id == child.id {
                                hoveredNode = nil
                            }
                        }
                        .onTapGesture {
                            if isHiddenSpace {
                                appState.showHiddenSpaceSheet = true
                            } else if child.isDirectory {
                                appState.drillIntoNode(child)
                            } else {
                                appState.previewNode(child)
                            }
                        }
                        .contextMenu {
                            if !child.isVirtual && child.url.isFileURL {
                                Button("QuickLook Preview (Space)") {
                                    appState.previewNode(child)
                                }
                                Divider()
                                if !SystemSafeguards.isProtected(url: child.url) {
                                    Button("Add to Delete Tray") {
                                        appState.toggleCollection(of: child)
                                    }
                                } else {
                                    Text("Protected by Safety Stopper")
                                }
                                Divider()
                                Button("Reveal in Finder") {
                                    NSWorkspace.shared.activateFileViewerSelecting([child.url])
                                }
                                Button("Copy Path") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(child.path, forType: .string)
                                }
                            } else {
                                Text("Virtual summary item")
                            }
                        }
                    }
                    }
                    .padding(.bottom, appState.collectedNodes.isEmpty ? 16 : 76)
                }
            }

            // Divider before Free Space
            Divider()
                .padding(.horizontal, 18)
                .padding(.vertical, 8)

            // Free Space Rows (DaisyDisk exact format)
            VStack(spacing: 8) {
                // Free Space
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.gray.opacity(0.8))
                        .frame(width: 8, height: 8)

                    Text("free space")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(appState.diskOverview.formattedAvailable)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 18)

                // Free + Purgeable
                let totalFreeAndPurgeable = appState.diskOverview.availableCapacity + appState.diskOverview.purgeableCapacity
                HStack(spacing: 8) {
                    Text("~")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.purple)
                        .frame(width: 8)

                    Text("free + purgeable")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(ByteFormatter.format(totalFreeAndPurgeable))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: true, vertical: false)

                    Button(action: {
                        appState.showHiddenSpaceSheet = true
                    }) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11))
                            .foregroundColor(.purple)
                    }
                    .buttonStyle(.plain)
                    .help("Inspect Purgeable Space & APFS Snapshots")
                }
                .padding(.horizontal, 18)
                .contentShape(Rectangle())
                .onTapGesture {
                    appState.showHiddenSpaceSheet = true
                }
            }
            .padding(.bottom, 20)
        }
    }

    // MARK: - Collector Bottom Tray (Select to Delete)
    private var collectorBottomTray: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "trash.circle.fill")
                    .foregroundColor(.red)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(appState.collectedNodes.count) items collected")
                        .font(.system(size: 12, weight: .bold))
                    Text(ByteFormatter.format(totalCollectedSize))
                        .font(.system(size: 10))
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
            .controlSize(.small)

            Button(action: {
                appState.requestCollectorCleanConfirmation()
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "trash.fill")
                    Text("Delete (\(ByteFormatter.format(totalCollectedSize)))")
                        .fontWeight(.semibold)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(0.35), lineWidth: 0.5)
        )
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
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
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Scanning & Empty States
    private var scanningProgressView: some View {
        VStack(spacing: 18) {
            ProgressView()
                .scaleEffect(1.2)
            Text("Scanning Storage Drive...")
                .font(.title3.bold())

            if let progress = appState.explorerProgress {
                VStack(spacing: 5) {
                    Text("\(progress.filesScanned) files scanned (\(ByteFormatter.format(progress.bytesProcessed)))")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Text(progress.currentPath)
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.7))
                        .lineLimit(1)
                        .frame(maxWidth: 400)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyExplorerView: some View {
        VStack(spacing: 22) {
            Image(systemName: "internaldrive.fill")
                .font(.system(size: 52))
                .foregroundColor(.accentColor)

            VStack(spacing: 6) {
                Text("Complete Mac & Drive Visualizer")
                    .font(.title2.bold())
                Text("Analyze any drive, pendrive, or root system storage with 1-click select to delete.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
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
                .frame(maxWidth: 340)

            // Secondary Quick Options
            HStack(spacing: 10) {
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
        .padding(28)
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
