import SwiftUI
import AppKit

public extension Color {
    static var appCardBackground: Color {
        Color(nsColor: NSColor.cardBackgroundColor)
    }
}

public extension NSColor {
    static var cardBackgroundColor: NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ?
            NSColor(white: 0.16, alpha: 1.0) : NSColor.white
        }
    }
}
