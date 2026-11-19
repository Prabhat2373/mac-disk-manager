import SwiftUI
import AppKit

@main
struct DiskSweepApp: App {
    var body: some Scene {
        WindowGroup("Otence Arc") {
            MainContentView()
                .frame(minWidth: 940, minHeight: 620)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
        }
    }
}
