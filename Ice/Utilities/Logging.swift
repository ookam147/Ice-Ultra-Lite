//
//  Logging.swift
//  Ice
//

import OSLog

/// A type that encapsulates logging behavior for Ice.
struct Logger {
    /// The unified logger at the base of this logger.
    private let base: os.Logger

    /// Creates a logger for Ice using the specified category.
    init(category: String) {
        self.base = os.Logger(subsystem: Configuration.bundleIdentifier, category: category)
    }

    /// Informative messages are not recorded in this build, so their
    /// strings are never constructed.
    func info(_ message: @autoclosure () -> String) { }

    /// Debug messages are not recorded in this build, so their strings
    /// are never constructed.
    func debug(_ message: @autoclosure () -> String) { }

    /// Logs the given error message to the logger.
    func error(_ message: String) {
        base.error("\(message, privacy: .public)")
    }

    /// Logs the given warning message to the logger.
    func warning(_ message: String) {
        base.warning("\(message, privacy: .public)")
    }
}
