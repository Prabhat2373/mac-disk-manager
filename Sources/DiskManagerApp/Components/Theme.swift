import SwiftUI
import AppKit

public extension Color {
    static var appCardBackground: Color {
        Color(nsColor: NSColor.controlBackgroundColor)
    }

    static var appWindowBackground: Color {
        Color(nsColor: NSColor.windowBackgroundColor)
    }

    static var appHairlineSeparator: Color {
        Color(nsColor: NSColor.separatorColor).opacity(0.35)
    }
}

public extension NSColor {
    static var cardBackgroundColor: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ?
            NSColor(white: 0.14, alpha: 1.0) : NSColor.white
        }
    }
}

// MARK: - Apple macOS System Settings Icon Badge
public struct OtenceArcLogoView: View {
    public let size: CGFloat
    public let cornerRadius: CGFloat

    public init(size: CGFloat = 64, cornerRadius: CGFloat = 14) {
        self.size = size
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        if let logo = loadLogoImage() {
            Image(nsImage: logo)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .shadow(color: Color.blue.opacity(0.3), radius: size * 0.1, y: size * 0.05)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.2, green: 0.85, blue: 0.55), Color(red: 0.1, green: 0.5, blue: 0.95)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size, height: size)

                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.45, weight: .bold))
                    .foregroundColor(.white)
            }
        }
    }

    private func loadLogoImage() -> NSImage? {
        if let bundleURL = Bundle.main.url(forResource: "AppLogo", withExtension: "png"),
           let img = NSImage(contentsOf: bundleURL) {
            return img
        }
        let localPath = "/Users/prabhattambe/Documents/disk manager/assets/logo.png"
        if FileManager.default.fileExists(atPath: localPath),
           let img = NSImage(contentsOfFile: localPath) {
            return img
        }
        return nil
    }
}

public struct AppleSidebarBadge: View {
    public let systemName: String
    public let gradient: [Color]
    public let size: CGFloat
    public let cornerRadius: CGFloat

    public init(
        systemName: String,
        gradient: [Color],
        size: CGFloat = 22,
        cornerRadius: CGFloat = 6
    ) {
        self.systemName = systemName
        self.gradient = gradient
        self.size = size
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(LinearGradient(colors: gradient, startPoint: .top, endPoint: .bottom))
                .frame(width: size, height: size)
                .shadow(color: gradient.first?.opacity(0.25) ?? .clear, radius: 2, y: 1)

            Image(systemName: systemName)
                .font(.system(size: max(10, size * 0.48), weight: .bold))
                .foregroundColor(.white)
        }
    }
}

// MARK: - Apple Card View Modifier
public struct AppleCardModifier: ViewModifier {
    public let cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = 10) {
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color(NSColor.controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color(NSColor.separatorColor).opacity(0.35), lineWidth: 0.5)
            )
    }
}

public extension View {
    func appleCardStyle(cornerRadius: CGFloat = 10) -> some View {
        modifier(AppleCardModifier(cornerRadius: cornerRadius))
    }
}

// MARK: - Visual Effect Blur Background
public struct VisualEffectBackground: NSViewRepresentable {
    public let material: NSVisualEffectView.Material
    public let blendingMode: NSVisualEffectView.BlendingMode

    public init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    ) {
        self.material = material
        self.blendingMode = blendingMode
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
