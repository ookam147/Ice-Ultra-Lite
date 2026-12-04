//
//  EventMonitor.swift
//  Ice
//

import Cocoa

/// A type that monitors for events both inside and outside the scope
/// of the current process.
@MainActor
final class EventMonitor {
    private let mask: NSEvent.EventTypeMask
    private let handler: @MainActor (NSEvent) -> Void
    private var local: Any?
    private var global: Any?

    /// Creates an event monitor with the given event type mask and handler.
    init(mask: NSEvent.EventTypeMask, handler: @escaping @MainActor (_ event: NSEvent) -> Void) {
        self.mask = mask
        self.handler = handler
    }

    /// Starts monitoring for events.
    func start() {
        guard local == nil, global == nil else {
            return
        }
        let handler = handler
        local = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            MainActor.assumeIsolated { handler(event) }
            return event
        }
        global = NSEvent.addGlobalMonitorForEvents(matching: mask) { event in
            MainActor.assumeIsolated { handler(event) }
        }
    }

    /// Stops monitoring for events.
    func stop() {
        if let local {
            NSEvent.removeMonitor(local)
        }
        if let global {
            NSEvent.removeMonitor(global)
        }
        local = nil
        global = nil
    }
}
