//
//  AppDelegate.swift
//  Ice
//

import Cocoa

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarManager: MenuBarManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two instances would fight over the same status items and their
        // stored positions.
        let instances = NSRunningApplication.runningApplications(withBundleIdentifier: Configuration.bundleIdentifier)
        if instances.contains(where: { $0 != .current }) {
            NSApp.terminate(nil)
            return
        }

        // Allow the app to set the cursor in the background.
        Bridging.setConnectionProperty(true, forKey: "SetsCursorInBackground")

        let menuBarManager = MenuBarManager()
        menuBarManager.performSetup()
        self.menuBarManager = menuBarManager

        // Hand the memory used during launch back to the system.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
