//
//  MenuBarSearchPolicy.swift
//  Ice
//

import Foundation

/// A runtime identity, deliberately separate from the persisted MenuBarItemInfo.
struct MenuBarSearchIdentity: Hashable {
    let windowID: UInt32
    let ownerPID: Int32
}

/// Search rules that do not require screen recording or accessibility queries.
enum MenuBarSearchPolicy {
    static func displayName(namespace: String?, title: String?, applicationName: String) -> String? {
        switch namespace {
        case "com.apple.controlcenter":
            return controlCenterNames[title ?? ""]
        case "com.apple.systemuiserver":
            return systemUIServerNames[title ?? ""]
        case "com.apple.Passwords.MenuBarExtra":
            return "Passwords"
        case "com.apple.TextInputMenuAgent":
            return "Input Method"
        default:
            return applicationName
        }
    }

    static func matches(_ name: String, query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || name.localizedStandardContains(query)
    }

    static func selection(
        keeping current: MenuBarSearchIdentity?,
        available: [MenuBarSearchIdentity]
    ) -> MenuBarSearchIdentity? {
        if let current, available.contains(current) {
            return current
        }
        return available.first
    }

    private static let controlCenterNames = [
        "AccessibilityShortcuts": "Accessibility Shortcuts",
        "AudioVideoModule": "Audio & Video",
        "Battery": "Battery",
        "BentoBox": "Control Center",
        "Bluetooth": "Bluetooth",
        "Clock": "Clock",
        "Display": "Display",
        "Displays": "Displays",
        "FaceTime": "FaceTime",
        "FocusModes": "Focus",
        "KeyboardBrightness": "Keyboard Brightness",
        "MusicRecognition": "Music Recognition",
        "NowPlaying": "Now Playing",
        "ScreenMirroring": "Screen Mirroring",
        "Sound": "Sound",
        "StageManager": "Stage Manager",
        "UserSwitcher": "Fast User Switching",
        "Volume": "Sound",
        "WiFi": "Wi-Fi",
    ]

    private static let systemUIServerNames = [
        "Siri": "Siri",
        "TimeMachine.TMMenuExtraHost": "Time Machine",
        "TimeMachineMenuExtra.TMMenuExtraHost": "Time Machine",
    ]
}
