//
//  EventManager.swift
//  Ice
//

import Cocoa

/// Manager for the event monitors maintained by the app.
///
/// Only events that can occur with this build's configuration are
/// monitored. There is no mouse movement or scroll wheel monitoring.
@MainActor
final class EventManager {
    private weak var menuBarManager: MenuBarManager?

    /// Monitor for right mouse down events.
    private lazy var rightMouseDownMonitor = EventMonitor(mask: .rightMouseDown) { [weak self] _ in
        self?.handleShowRightClickMenu()
    }

    /// Monitor for mouse dragged events.
    private lazy var mouseDraggedMonitor = EventMonitor(mask: .leftMouseDragged) { [weak self] event in
        self?.handleLeftMouseDragged(with: event)
    }

    init(menuBarManager: MenuBarManager) {
        self.menuBarManager = menuBarManager
    }

    /// Starts all monitors.
    func startAll() {
        rightMouseDownMonitor.start()
        mouseDraggedMonitor.start()
    }

    /// Stops all monitors.
    func stopAll() {
        rightMouseDownMonitor.stop()
        mouseDraggedMonitor.stop()
    }
}

// MARK: - Handlers

extension EventManager {
    private func handleShowRightClickMenu() {
        guard
            let menuBarManager,
            isMouseInsideEmptyMenuBarSpace,
            let mouseLocation = MouseCursor.locationAppKit
        else {
            return
        }
        menuBarManager.showRightClickMenu(at: mouseLocation)
    }

    private func handleLeftMouseDragged(with event: NSEvent) {
        guard
            let menuBarManager,
            event.modifierFlags.contains(.command),
            !menuBarManager.isShowingAllSectionsForDrag,
            isMouseInsideMenuBar
        else {
            return
        }
        menuBarManager.showAllSectionsForDrag()
    }
}

// MARK: - Helpers

extension EventManager {
    /// A Boolean value that indicates whether the menu bar is either always hidden
    /// by the system, or automatically hidden and shown by the system based on the
    /// location of the mouse.
    private var isMenuBarHiddenBySystem: Bool {
        let options = NSApp.currentSystemPresentationOptions
        return options.contains(.hideMenuBar) || options.contains(.autoHideMenuBar)
    }

    /// A Boolean value that indicates whether the active space is fullscreen.
    private var isActiveSpaceFullscreen: Bool {
        Bridging.isSpaceFullscreen(Bridging.activeSpaceID)
    }

    /// Returns the best screen to use for event manager calculations.
    private func bestScreen(isFullscreen: Bool) -> NSScreen? {
        if isFullscreen {
            return NSScreen.screenWithMouse ?? NSScreen.main
        } else {
            return NSScreen.main
        }
    }

    /// A Boolean value that indicates whether the mouse pointer is within
    /// the bounds of the menu bar.
    var isMouseInsideMenuBar: Bool {
        let isFullscreen = isActiveSpaceFullscreen
        guard let screen = bestScreen(isFullscreen: isFullscreen) else {
            return false
        }
        if isMenuBarHiddenBySystem || isFullscreen {
            if
                let mouseLocation = MouseCursor.locationCoreGraphics,
                let menuBarWindow = WindowInfo.getMenuBarWindow(for: screen.displayID)
            {
                return menuBarWindow.frame.contains(mouseLocation)
            }
        } else if let mouseLocation = MouseCursor.locationAppKit {
            return mouseLocation.y > screen.visibleFrame.maxY && mouseLocation.y <= screen.frame.maxY
        }
        return false
    }

    /// A Boolean value that indicates whether the mouse pointer is within
    /// the bounds of the current application menu.
    private var isMouseInsideApplicationMenu: Bool {
        guard
            let mouseLocation = MouseCursor.locationCoreGraphics,
            let screen = bestScreen(isFullscreen: isActiveSpaceFullscreen),
            var applicationMenuFrame = Accessibility.applicationMenuFrame(for: screen.displayID)
        else {
            return false
        }
        applicationMenuFrame.size.width += applicationMenuFrame.origin.x - screen.frame.origin.x
        applicationMenuFrame.origin.x = screen.frame.origin.x
        return applicationMenuFrame.contains(mouseLocation)
    }

    /// A Boolean value that indicates whether the mouse pointer is within
    /// the bounds of a menu bar item.
    private var isMouseInsideMenuBarItem: Bool {
        guard
            let screen = bestScreen(isFullscreen: isActiveSpaceFullscreen),
            let mouseLocation = MouseCursor.locationCoreGraphics
        else {
            return false
        }
        let menuBarItems = MenuBarItem.getMenuBarItems(on: screen.displayID, onScreenOnly: true, activeSpaceOnly: true)
        return menuBarItems.contains { $0.frame.contains(mouseLocation) }
    }

    /// A Boolean value that indicates whether the mouse pointer is within
    /// the bounds of the screen's notch, if it has one.
    private var isMouseInsideNotch: Bool {
        guard
            let screen = bestScreen(isFullscreen: isActiveSpaceFullscreen),
            let mouseLocation = MouseCursor.locationAppKit,
            let frameOfNotch = screen.frameOfNotch
        else {
            return false
        }
        return frameOfNotch.contains(mouseLocation)
    }

    /// A Boolean value that indicates whether the mouse pointer is within
    /// the bounds of an empty space in the menu bar.
    private var isMouseInsideEmptyMenuBarSpace: Bool {
        isMouseInsideMenuBar &&
        !isMouseInsideApplicationMenu &&
        !isMouseInsideMenuBarItem &&
        !isMouseInsideNotch
    }
}
