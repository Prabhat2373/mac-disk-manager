import SwiftUI
import DiskManagerCore
import AppKit

public struct SunburstCanvasView: View {
    @ObservedObject var appState: AppState
    @State private var hoveredNode: FileNode?
    @State private var selectedNode: FileNode?

    private let ringWidth: CGFloat = 44.0
    private let innerRadius: CGFloat = 60.0

    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            topControlBar

            Divider()

            if appState.isScanningExplorer {
                scanningProgressView
            } else if let root = appState.currentExplorationNode {
                HSplitView {
                    // Left: Interactive Sunburst Chart Canvas
                    VStack(spacing: 0) {
                        ZStack {
                            sunburstChart(root: root)

                            // Center Circle showing currently explored directory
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
                        .frame(minWidth: 320, maxWidth: 440)
                        .background(Color(NSColor.windowBackgroundColor))
                }
            } else {
                emptyExplorerView
            }
        }
    }

    // MARK: - Top Control Bar
    private var topControlBar: some View {
        HStack(spacing: 12) {
            // Breadcrumbs Navigation
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Image(systemName: "internaldrive.fill")
                        .foregroundColor(.accentColor)

                    if appState.breadcrumbTrail.isEmpty {
                        Text("Storage Explorer")
                            .font(.system(size: 13, weight: .semibold))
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

            // Rescan Menu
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

    // MARK: - Center Summary
    private func centerSummaryView(root: FileNode) -> some View {
        VStack(spacing: 3) {
            Text(hoveredNode?.formattedSize ?? root.formattedSize)
                .font(.system(size: 15, weight: .bold, design: .rounded))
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
                VStack(spacing: 12) {
                    ForEach(root.children) { child in
                        let isHiddenSpace = child.name.contains("hidden space")
                        let isSmallerObjects = child.name.contains("smaller objects")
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
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 2)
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
                    }
                }
                .padding(.bottom, 16)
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
            Text("Scanning Entire Mac Storage...")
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
                Text("Complete Mac Storage Visualizer")
                    .font(.title2.bold())
                Text("Analyze 100% of your disk capacity from root (/), including hidden files, system data, and APFS snapshots.")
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
