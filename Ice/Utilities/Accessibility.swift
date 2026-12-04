//
//  Accessibility.swift
//  Ice
//

import Cocoa

/// A namespace for the accessibility queries used by the app.
enum Accessibility {
    /// A Boolean value that indicates whether the app has the accessibility permission.
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Asks the system to show its accessibility permission prompt.
    static func requestTrust() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    /// Returns the frame of the application menu for the given display.
    static func applicationMenuFrame(for displayID: CGDirectDisplayID) -> CGRect? {
        let displayBounds = CGDisplayBounds(displayID)

        var element: AXUIElement?
        guard
            AXUIElementCopyElementAtPosition(
                AXUIElementCreateSystemWide(),
                Float(displayBounds.origin.x),
                Float(displayBounds.origin.y),
                &element
            ) == .success,
            let menuBar = element,
            attribute(kAXRoleAttribute, of: menuBar) as? String == kAXMenuBarRole,
            let children = attribute(kAXChildrenAttribute, of: menuBar) as? [AXUIElement]
        else {
            return nil
        }

        var applicationMenuFrame = CGRect.null
        for child in children where attribute(kAXEnabledAttribute, of: child) as? Bool == true {
            guard let value = attribute("AXFrame", of: child) else {
                continue
            }
            var frame = CGRect.zero
            // swiftlint:disable:next force_cast
            if CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetValue(value as! AXValue, .cgRect, &frame) {
                applicationMenuFrame = applicationMenuFrame.union(frame)
            }
        }

        if applicationMenuFrame.width <= 0 {
            return nil
        }

        // The Accessibility API returns the menu bar for the active screen, regardless of the
        // display origin used. This workaround prevents an incorrect frame from being returned
        // for inactive displays in multi-display setups where one display has a notch.
        if
            let mainScreen = NSScreen.main,
            let thisScreen = NSScreen.screens.first(where: { $0.displayID == displayID }),
            thisScreen != mainScreen,
            let notchedScreen = NSScreen.screens.first(where: { $0.hasNotch }),
            let leftArea = notchedScreen.auxiliaryTopLeftArea,
            applicationMenuFrame.width >= leftArea.maxX
        {
            return nil
        }

        return applicationMenuFrame
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
            return nil
        }
        return value
    }
}
