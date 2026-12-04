//
//  MenuBarManager.swift
//  Ice
//

import Cocoa
import ServiceManagement

/// Manager for the state of the menu bar.
@MainActor
final class MenuBarManager: NSObject {
    /// The control item that shows the Ice icon.
    private var iceIcon: ControlItem?

    /// The control item that delimits the hidden section.
    private var hiddenControlItem: ControlItem?

    /// Manager for events received by the app.
    private(set) lazy var eventManager = EventManager(menuBarManager: self)

    /// Created only when search is first requested.
    private(set) lazy var itemManager = MenuBarItemManager(menuBarManager: self)

    /// Exists only while search is open.
    private var searchSession: MenuBarSearchSession?

    /// Whether the hidden section is hidden.
    var isHiddenSectionHidden: Bool {
        hiddenControlItem?.state != .showItems
    }

    /// A Boolean value that indicates whether all sections and the divider
    /// between them are already shown for a drag.
    var isShowingAllSectionsForDrag: Bool {
        guard let hiddenControlItem else {
            return true
        }
        return hiddenControlItem.state == .showItems && hiddenControlItem.isVisible
    }

    /// Performs the initial setup of the menu bar manager.
    func performSetup() {
        guard iceIcon == nil else {
            return
        }
        iceIcon = ControlItem(identifier: .iceIcon, menuBarManager: self)
        hiddenControlItem = ControlItem(identifier: .hidden, menuBarManager: self)
        eventManager.startAll()

        if !Accessibility.isTrusted {
            // Hiding and showing works without the permission. Rearranging
            // with search and the right-click menu start working once the
            // permission is granted, without a restart.
            Accessibility.requestTrust()
        }
    }

    /// Toggles the visibility of the hidden section.
    func toggleHiddenSection() {
        let state: ControlItem.HidingState = isHiddenSectionHidden ? .showItems : .hideItems
        hiddenControlItem?.state = state
        iceIcon?.state = state
    }

    /// Shows all sections and the divider between them, so that items can
    /// be dragged from one section to another.
    func showAllSectionsForDrag() {
        iceIcon?.state = .showItems
        hiddenControlItem?.state = .showItems
        hiddenControlItem?.isVisible = true
    }
}

// MARK: - Menu

extension MenuBarManager {
    /// Creates the menu shown under the Ice icon and in empty menu bar space.
    func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "Ice")

        let searchItem = NSMenuItem(
            title: "Search Menu Bar Items",
            action: #selector(showSearchPanel),
            keyEquivalent: ""
        )
        searchItem.target = self
        menu.addItem(searchItem)

        let toggleItem = NSMenuItem(
            title: "\(isHiddenSectionHidden ? "Show" : "Hide") the \(MenuBarItemManager.Section.hidden.displayString) Section",
            action: #selector(toggleHiddenSectionFromMenu),
            keyEquivalent: ""
        )
        toggleItem.target = self
        menu.addItem(toggleItem)

        menu.addItem(.separator())

        let loginItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        loginItem.target = self
        let status = SMAppService.mainApp.status
        loginItem.state = status == .enabled || status == .requiresApproval ? .on : .off
        menu.addItem(loginItem)

        if !Accessibility.isTrusted {
            let permissionItem = NSMenuItem(
                title: "Grant Accessibility Access…",
                action: #selector(requestAccessibilityPermission),
                keyEquivalent: ""
            )
            permissionItem.target = self
            menu.addItem(permissionItem)
        }

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Ice",
            action: #selector(NSApplication.terminate),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = .command
        menu.addItem(quitItem)

        return menu
    }

    /// Shows the right-click menu.
    func showRightClickMenu(at point: CGPoint) {
        makeMenu().popUp(positioning: nil, at: point, in: nil)
    }

    @objc private func toggleHiddenSectionFromMenu() {
        toggleHiddenSection()
    }

    @objc private func showSearchPanel() {
        searchSession?.stop()
        // The panel runs in its own process, which takes the memory used by
        // text input, app icons and window drawing with it when it quits.
        let session = MenuBarSearchSession(itemManager: itemManager) { [weak self] session in
            if let self, self.searchSession === session {
                self.searchSession = nil
            }
            // Hand the memory freed by the session and its menu back to the system.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                malloc_zone_pressure_relief(nil, 0)
            }
        }
        searchSession = session
        do {
            try session.start()
        } catch {
            searchSession = nil
            Logger.menuBarManager.error("Couldn't start search (error: \(error))")
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't Change Login Item"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc private func requestAccessibilityPermission() {
        Accessibility.requestTrust()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - Logger

private extension Logger {
    static let menuBarManager = Logger(category: "MenuBarManager")
}
