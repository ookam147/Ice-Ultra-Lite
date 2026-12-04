//
//  Configuration.swift
//  Ice
//

import Foundation

/// The fixed configuration of this build.
///
/// This build has no settings interface. Features that were turned off
/// in the configuration it was made from are not compiled in at all, and
/// the remaining values are constants.
enum Configuration {
    /// The bundle identifier of the app.
    static let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.jordanbaird.Ice"

    /// System symbol shown in the Ice icon while the hidden section is hidden.
    static let iceIconHiddenSymbol = "chevron.left"

    /// System symbol shown in the Ice icon while the hidden section is shown.
    static let iceIconVisibleSymbol = "chevron.right"

    /// Whether the divider between sections stays visible while the hidden
    /// section is shown.
    static let showSectionDividers = false

    /// Time interval to temporarily show an item opened from search.
    static let tempShowInterval: TimeInterval = 15
}
