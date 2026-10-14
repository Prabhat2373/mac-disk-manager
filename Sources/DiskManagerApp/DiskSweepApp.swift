import SwiftUI
import AppKit

@main
struct DiskSweepApp: App {
    var body: some Scene {
        WindowGroup {
            MainContentView()
                .frame(minWidth: 920, minHeight: 600)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            SidebarCommands()
        }
    }
}
