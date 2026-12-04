//
//  ControlItem.swift
//  Ice
//

import Cocoa

/// A status item that controls a section in the menu bar.
@MainActor
final class ControlItem: NSObject {
    /// Possible identifiers for control items.
    enum Identifier: String {
        case iceIcon = "SItem"
        case hidden = "HItem"
    }

    /// Possible hiding states for control items.
    enum HidingState {
        case hideItems, showItems
    }

    /// Possible lengths for control items.
    private enum Lengths {
        static let standard: CGFloat = NSStatusItem.variableLength
        static let expanded: CGFloat = 10_000
    }

    /// The control item's hiding state.
    var state = HidingState.hideItems {
        didSet {
            updateStatusItem()
        }
    }

    /// A Boolean value that indicates whether the control item is visible.
    var isVisible = true {
        didSet {
            updateLength()
        }
    }

    /// The control item's identifier.
    let identifier: Identifier

    private weak var menuBarManager: MenuBarManager?

    /// The control item's underlying status item.
    private let statusItem: NSStatusItem

    /// A horizontal constraint for the control item's content view.
    private let constraint: NSLayoutConstraint?

    private var constraintObservation: NSKeyValueObservation?

    /// A Boolean value that indicates whether the control item serves as
    /// a divider between sections.
    var isSectionDivider: Bool {
        identifier != .iceIcon
    }

    /// Creates a control item with the given identifier.
    init(identifier: Identifier, menuBarManager: MenuBarManager) {
        let autosaveName = identifier.rawValue

        // If the status item doesn't have a preferred position, set it
        // according to the identifier.
        let positionKey = "NSStatusItem Preferred Position \(autosaveName)"
        if UserDefaults.standard.object(forKey: positionKey) == nil {
            switch identifier {
            case .iceIcon:
                UserDefaults.standard.set(0, forKey: positionKey)
            case .hidden:
                UserDefaults.standard.set(1, forKey: positionKey)
            }
        }

        self.statusItem = NSStatusBar.system.statusItem(withLength: 0)
        self.statusItem.autosaveName = autosaveName
        self.identifier = identifier
        self.menuBarManager = menuBarManager

        // This could break in a new macOS release, but we need this constraint in order to be
        // able to hide the control item while the hidden section is shown. The control item
        // needs to always be present to act as a delimiter between sections, so instead of
        // removing it, the constraint that prevents status items from having a length of zero
        // is deactivated and the content view is resized.
        if
            let button = statusItem.button,
            let constraints = button.window?.contentView?.constraintsAffectingLayout(for: .horizontal),
            let constraint = constraints.first(where: { $0.secondItem === button.superview })
        {
            self.constraint = constraint
        } else {
            self.constraint = nil
        }

        super.init()

        if let button = statusItem.button {
            button.target = self
            button.action = #selector(performAction)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        constraintObservation = constraint?.observe(\.isActive) { [weak self] constraint, _ in
            MainActor.assumeIsolated {
                guard let self, self.isVisible != constraint.isActive else {
                    return
                }
                self.isVisible = constraint.isActive
            }
        }

        updateStatusItem()
    }

    /// Updates the appearance of the status item using the current hiding state.
    private func updateStatusItem() {
        guard let button = statusItem.button else {
            return
        }
        switch identifier {
        case .iceIcon:
            // Enable the cell, as it may have been previously disabled.
            button.cell?.isEnabled = true
            button.image = switch state {
            case .hideItems: Images.iceIconHidden
            case .showItems: Images.iceIconVisible
            }
            isVisible = true
        case .hidden:
            switch state {
            case .hideItems:
                // Prevent the cell from highlighting while expanded.
                button.cell?.isEnabled = false
                // Cell still sometimes briefly flashes on expansion unless manually unhighlighted.
                button.isHighlighted = false
                button.image = nil
                // While expanded, the button is thousands of points wide but
                // shows nothing. Hiding it keeps the window from rendering
                // and holding a backing store of that size.
                button.isHidden = true
                isVisible = true
            case .showItems:
                button.isHidden = false
                // Enable the cell, as it may have been previously disabled.
                button.cell?.isEnabled = true
                button.image = Images.divider
                isVisible = Configuration.showSectionDividers
            }
        }
    }

    /// Updates the length of the status item using the current visibility
    /// and hiding state.
    private func updateLength() {
        if isVisible {
            statusItem.length = switch identifier {
            case .iceIcon: Lengths.standard
            case .hidden:
                switch state {
                case .hideItems: Lengths.expanded
                case .showItems: Lengths.standard
                }
            }
            constraint?.isActive = true
        } else {
            statusItem.length = 0
            constraint?.isActive = false
            if let window = statusItem.button?.window {
                var size = window.frame.size
                size.width = 1
                window.setContentSize(size)
            }
        }
    }

    /// Performs the control item's action.
    @objc private func performAction() {
        guard
            let menuBarManager,
            let event = NSApp.currentEvent
        else {
            return
        }
        switch event.type {
        case .leftMouseDown, .leftMouseUp:
            if NSEvent.modifierFlags == .control {
                statusItem.showMenu(menuBarManager.makeMenu())
            } else if NSEvent.modifierFlags != .option {
                // Option-click toggles the always-hidden section, which
                // does not exist in this build.
                menuBarManager.toggleHiddenSection()
            }
        case .rightMouseUp:
            statusItem.showMenu(menuBarManager.makeMenu())
        default:
            break
        }
    }
}

// MARK: - Images

private extension ControlItem {
    /// The images used by control items, created on first use.
    enum Images {
        static let iceIconHidden = symbol(Configuration.iceIconHiddenSymbol)

        static let iceIconVisible = symbol(Configuration.iceIconVisibleSymbol)

        /// A chevron shown in the section divider.
        static let divider: NSImage = {
            let lineWidth: CGFloat = 2
            let image = NSImage(size: CGSize(width: 12, height: 12), flipped: false) { bounds in
                let insetBounds = bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
                let path = NSBezierPath()
                path.move(to: CGPoint(x: (insetBounds.midX + insetBounds.maxX) / 2, y: insetBounds.maxY))
                path.line(to: CGPoint(x: (insetBounds.minX + insetBounds.midX) / 2, y: insetBounds.midY))
                path.line(to: CGPoint(x: (insetBounds.midX + insetBounds.maxX) / 2, y: insetBounds.minY))
                path.lineWidth = lineWidth
                path.lineCapStyle = .butt
                NSColor.black.setStroke()
                path.stroke()
                return true
            }
            image.isTemplate = true
            return image
        }()

        private static func symbol(_ name: String) -> NSImage? {
            let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            image?.isTemplate = true
            return image
        }
    }
}
