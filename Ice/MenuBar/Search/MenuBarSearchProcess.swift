//
//  MenuBarSearchProcess.swift
//  Ice
//

import Cocoa

// MARK: - MenuBarSearchSession

/// The Ice side of an open search.
///
/// Starts the search process, sends it the current menu bar items, and
/// opens the item that the user selects. Ice keeps reading and moving the
/// items itself, so the search process needs no permissions.
@MainActor
final class MenuBarSearchSession {
    private let itemManager: MenuBarItemManager
    private let onEnd: (MenuBarSearchSession) -> Void

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var buffer = Data()
    private var hasEnded = false

    /// Creates a search session that reads and opens items with the given manager.
    init(itemManager: MenuBarItemManager, onEnd: @escaping (MenuBarSearchSession) -> Void) {
        self.itemManager = itemManager
        self.onEnd = onEnd
    }

    /// Starts the search process and sends it the current menu bar items.
    func start() throws {
        guard let executableURL = Bundle.main.executableURL else {
            throw CocoaError(.executableNotLoadable)
        }
        process.executableURL = executableURL
        process.arguments = [MenuBarSearchMessage.argument]
        process.standardInput = input
        process.standardOutput = output
        process.qualityOfService = .userInteractive

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                // The handler is called repeatedly at the end of the file.
                handle.readabilityHandler = nil
            }
            DispatchQueue.main.async {
                self?.receive(data)
            }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                self?.end()
            }
        }

        // Send the items before launching, so that the first frame of the
        // panel already shows them.
        sendSnapshot()
        try process.run()

        // Menu bar items come and go with their applications.
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(self, selector: #selector(applicationsChanged), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        workspaceCenter.addObserver(self, selector: #selector(applicationsChanged), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
    }

    /// Closes the search process.
    func stop() {
        // The search process quits when its input ends.
        try? input.fileHandleForWriting.close()
    }

    private func end() {
        guard !hasEnded else {
            return
        }
        hasEnded = true
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        process.terminationHandler = nil
        output.fileHandleForReading.readabilityHandler = nil
        try? output.fileHandleForReading.close()
        try? input.fileHandleForWriting.close()
        onEnd(self)
    }

    private func sendSnapshot() {
        let sections = itemManager.sectionedItems()
        let snapshot = MenuBarSearchMessage.Snapshot(sections: MenuBarItemManager.Section.allCases.compactMap { section in
            let items = (sections[section] ?? []).reversed().compactMap { item in
                item.searchDisplayName.map { title in
                    MenuBarSearchMessage.Item(windowID: item.windowID, ownerPID: item.ownerPID, title: title)
                }
            }
            return items.isEmpty ? nil : MenuBarSearchMessage.Section(title: section.displayString, items: items)
        })
        guard let data = MenuBarSearchMessage.encode(snapshot) else {
            return
        }
        try? input.fileHandleForWriting.write(contentsOf: data)
    }

    @objc private func applicationsChanged() {
        // Give the application's menu bar items time to appear or disappear.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, !self.hasEnded else {
                return
            }
            self.sendSnapshot()
        }
    }

    private func receive(_ data: Data) {
        guard !data.isEmpty else {
            return
        }
        buffer.append(data)
        for selection in MenuBarSearchMessage.decodeLines(MenuBarSearchMessage.Selection.self, from: &buffer) {
            open(selection.identity)
        }
    }

    private func open(_ selection: MenuBarSearchIdentity) {
        let itemManager = itemManager
        Task { @MainActor in
            // The selection is sent at the end of the user's mouse-up event. Give
            // the search process enough time to dismiss its panel before
            // synthesizing a second click for another process's menu bar item.
            try? await Task.sleep(for: .milliseconds(120))
            guard
                let item = MenuBarItem(windowID: selection.windowID),
                item.searchIdentity == selection,
                item.searchDisplayName != nil,
                item.isCurrentlyInMenuBar
            else {
                return
            }
            itemManager.tempShowItem(item, clickWhenFinished: true, mouseButton: .left)
        }
    }
}

// MARK: - MenuBarSearchApp

/// The application delegate of the search process.
///
/// Shows the search panel with the items that Ice sends, reports the item
/// the user opens, and quits as soon as the panel closes.
@MainActor
final class MenuBarSearchApp: NSObject, NSApplicationDelegate {
    private var panel: MenuBarSearchPanel?
    private var buffer = Data()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let screen = MenuBarSearchPanel.defaultScreen else {
            NSApp.terminate(nil)
            return
        }
        let panel = MenuBarSearchPanel { identity in
            let selection = MenuBarSearchMessage.Selection(windowID: identity.windowID, ownerPID: identity.ownerPID)
            if let data = MenuBarSearchMessage.encode(selection) {
                try? FileHandle.standardOutput.write(contentsOf: data)
            }
        } onClose: {
            NSApp.terminate(nil)
        }
        self.panel = panel

        // Read the first snapshot before showing the panel. Ice writes it
        // before launching this process, so it is already waiting.
        while !receive(FileHandle.standardInput.availableData, isFirst: true) {}
        panel.show(on: screen)

        FileHandle.standardInput.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                // The handler is called repeatedly at the end of the file.
                handle.readabilityHandler = nil
            }
            DispatchQueue.main.async {
                guard let self else {
                    return
                }
                if data.isEmpty {
                    // Ice closed the search, or quit.
                    NSApp.terminate(nil)
                } else {
                    _ = self.receive(data, isFirst: false)
                }
            }
        }
    }

    /// Applies the snapshots in the data, and returns whether one was found.
    private func receive(_ data: Data, isFirst: Bool) -> Bool {
        if data.isEmpty {
            // Ice is gone before the first snapshot arrived.
            exit(0)
        }
        buffer.append(data)
        let snapshots = MenuBarSearchMessage.decodeLines(MenuBarSearchMessage.Snapshot.self, from: &buffer)
        guard let snapshot = snapshots.last else {
            return false
        }
        panel?.update(sections: snapshot.sections)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Runs the search process.
    static func run() -> Never {
        let delegate = MenuBarSearchApp()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
        exit(0)
    }
}
