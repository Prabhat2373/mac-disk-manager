import SwiftUI
import AppKit
import DiskManagerCore

// Swift Package executables (swift run) do not always receive the same
// foreground activation as applications launched from an .app bundle.
@MainActor
private final class OtenceArcAppDelegate: NSObject, NSApplicationDelegate {
    private var needsForegroundActivation = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        let isUnbundled = Bundle.main.bundleURL.pathExtension != "app"
        needsForegroundActivation = isUnbundled || NSApp.activationPolicy() != .regular
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if needsForegroundActivation {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

@main
struct OtenceArc: App {
    @NSApplicationDelegateAdaptor(OtenceArcAppDelegate.self) private var appDelegate

    init() {
        if Bundle.main.bundleURL.pathExtension != "app" {
            AppPreferencesMigration.migrateUnbundledAppPreferences()
        }
    }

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
