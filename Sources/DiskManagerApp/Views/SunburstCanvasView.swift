import SwiftUI
import DiskManagerCore

public struct SunburstCanvasView: View {
    @ObservedObject var appState: AppState
    @State private var hoveredNode: FileNode?
    @State private var selectedNode: FileNode?

    private let ringWidth: CGFloat = 42.0
    private let innerRadius: CGFloat = 55.0

    public var body: some View {
        VStack(spacing: 0) {
            // Breadcrumbs Navigation Bar
            breadcrumbsBar

            Divider()

            if appState.isScanningExplorer {
                scanningProgressView
            } else if let root = appState.currentExplorationNode {
                HSplitView {
                    // Left: Interactive Sunburst Chart Canvas
                    VStack {
                        ZStack {
                            sunburstChart(root: root)

                            // Center Circle showing currently explored directory
                            centerSummaryView(root: root)
                        }
                        .frame(minWidth: 420, minHeight: 420)
                        .padding()

                        // Hover info bar
                        hoverDetailsBar
                    }
                    .frame(minWidth: 440)

                    // Right: Detailed Hierarchical List
                    childrenListView(root: root)
                        .frame(minWidth: 320, maxWidth: 500)
                }
            } else {
                emptyExplorerView
            }
        }
    }

    // MARK: - Breadcrumbs
    private var breadcrumbsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Image(systemName: "internaldrive")
                    .foregroundColor(.accentColor)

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
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Color(NSColor.controlBackgroundColor))
    }

    // MARK: - Sunburst Canvas Rendering
    private func sunburstChart(root: FileNode) -> some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            guard root.size > 0 else { return }

            // Render Ring 1: Direct Children
            drawRing(
                nodes: root.visualNodes(minFraction: 0.01),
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

            if arcSweep > 0.02 { // Skip micro arcs
                let path = sectorPath(
                    center: center,
                    innerRadius: rInner,
                    outerRadius: rOuter,
                    startAngle: currentStart,
                    endAngle: currentStart + arcSweep
                )

                let color = colorForNode(node, level: ringLevel)
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(.black.opacity(0.15)), lineWidth: 1.0)

                // Recursively draw grandchildren in next ring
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

    private func colorForNode(_ node: FileNode, level: Int) -> Color {
        let colors: [Color] = [
            Color.blue.opacity(0.85),
            Color.teal.opacity(0.85),
            Color.purple.opacity(0.85),
            Color.orange.opacity(0.85),
            Color.pink.opacity(0.85),
            Color.indigo.opacity(0.85),
            Color.mint.opacity(0.85),
            Color.yellow.opacity(0.85)
        ]
        let hash = abs(node.name.hashValue)
        let baseColor = colors[hash % colors.count]
        return level == 0 ? baseColor : baseColor.opacity(0.7)
    }

    // MARK: - Center Summary
    private func centerSummaryView(root: FileNode) -> some View {
        VStack(spacing: 4) {
            Text(hoveredNode?.formattedSize ?? root.formattedSize)
                .font(.system(size: 16, weight: .bold, design: .rounded))
            Text(hoveredNode?.name ?? root.name)
                .font(.caption)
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

    // MARK: - Children List View
    private func childrenListView(root: FileNode) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Items in \(root.name)")
                    .font(.headline)
                Spacer()
                Text("\(root.children.count) items")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(14)

            Divider()

            List(root.children) { child in
                HStack(spacing: 12) {
                    Image(systemName: child.isDirectory ? "folder.fill" : "doc.fill")
                        .foregroundColor(child.isDirectory ? .blue : .gray)
                        .font(.system(size: 18))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(child.name)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)

                        // Size proportion bar
                        let proportion = root.size > 0 ? Double(child.size) / Double(root.size) : 0
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.gray.opacity(0.15))
                                    .frame(height: 4)
                                Capsule()
                                    .fill(Color.accentColor)
                                    .frame(width: max(4, geo.size.width * CGFloat(proportion)), height: 4)
                            }
                        }
                        .frame(height: 4)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(child.formattedSize)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        if child.isDirectory {
                            Text("\(child.fileCount) items")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }

                    if child.isDirectory {
                        Button(action: {
                            appState.drillIntoNode(child)
                        }) {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .onHover { isHovered in
                    if isHovered {
                        hoveredNode = child
                    } else if hoveredNode?.id == child.id {
                        hoveredNode = nil
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    // MARK: - Scanning & Empty States
    private var scanningProgressView: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.3)
            Text("Scanning Disk Storage...")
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
                        .frame(maxWidth: 400)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyExplorerView: some View {
        VStack(spacing: 20) {
            Image(systemName: "chart.pie.fill")
                .font(.system(size: 54))
                .foregroundColor(.accentColor.opacity(0.8))

            Text("Explore Mac Storage Visually")
                .font(.title2.bold())

            Text("Map and discover what is taking up space on your Mac SSD with interactive visual sectors.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            HStack(spacing: 12) {
                Button("Scan User Home (~)") {
                    Task {
                        await appState.scanStorageExplorer(at: FileManager.default.homeDirectoryForCurrentUser)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Scan Applications") {
                    Task {
                        await appState.scanStorageExplorer(at: URL(fileURLWithPath: "/Applications"))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
