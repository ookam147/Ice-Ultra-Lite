//
//  Main.swift
//  Ice
//

import Cocoa

@main
enum Main {
    @MainActor
    static func main() {
        // Writing to a search process that has already quit must fail with
        // an error instead of terminating the app.
        signal(SIGPIPE, SIG_IGN)
        if CommandLine.arguments.contains(MenuBarSearchMessage.argument) {
            MenuBarSearchApp.run()
        }
        let delegate = AppDelegate()
        let app = NSApplication.shared
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
