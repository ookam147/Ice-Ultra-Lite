//
//  MenuBarSearchPanel.swift
//  Ice
//

import Cocoa

/// A panel that contains the menu bar search interface.
///
/// A panel only lives while search is open. Its views, rows and icons
/// are released when it closes.
final class MenuBarSearchPanel: NSPanel {
    private enum Row {
        case header(String)
        case item(MenuBarItem, title: String)

        var identity: MenuBarSearchIdentity? {
            if case .item(let item, _) = self {
                return item.searchIdentity
            }
            return nil
        }
    }

    private enum CellIdentifier {
        static let header = NSUserInterfaceItemIdentifier("Header")
        static let item = NSUserInterfaceItemIdentifier("Item")
        static let row = NSUserInterfaceItemIdentifier("Row")
    }

    /// The default screen to show the panel on.
    static var defaultScreen: NSScreen? {
        NSScreen.screenWithMouse ?? NSScreen.main
    }

    private let itemManager: MenuBarItemManager
    private let onClose: () -> Void

    private let searchField = NSSearchField()
    private let tableView = NSTableView()
    private let emptyLabel = NSTextField(wrappingLabelWithString: "没有匹配的菜单栏项目\n无法识别名称的系统项目不会显示在搜索中。")
    private let openButton = NSButton(title: "打开所选项目", target: nil, action: nil)

    private var rows = [Row]()
    private var icons = [pid_t: NSImage]()
    private var isClosed = false

    /// Monitor for mouse down events outside the panel.
    private lazy var mouseDownMonitor = EventMonitor(
        mask: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { [weak self] event in
        guard let self, event.window !== self, !self.itemManager.isMovingItem else {
            return
        }
        self.close()
    }

    /// Overridden to always be `true`.
    override var canBecomeKey: Bool { true }

    private var selectedIdentity: MenuBarSearchIdentity? {
        rows.indices.contains(tableView.selectedRow) ? rows[tableView.selectedRow].identity : nil
    }

    /// Creates a menu bar search panel.
    ///
    /// - Parameters:
    ///   - itemManager: The manager that provides and opens menu bar items.
    ///   - onClose: A closure to perform when the panel closes.
    init(itemManager: MenuBarItemManager, onClose: @escaping () -> Void) {
        self.itemManager = itemManager
        self.onClose = onClose
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel, .utilityWindow, .hudWindow],
            backing: .buffered,
            defer: true
        )
        self.isReleasedWhenClosed = false
        self.titlebarAppearsTransparent = true
        self.isMovableByWindowBackground = false
        self.animationBehavior = .none
        self.isFloatingPanel = true
        self.level = .floating
        self.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle, .moveToActiveSpace]
        self.appearance = NSApp.effectiveAppearance
        configureContent()
    }

    private func configureContent() {
        searchField.placeholderString = "搜索菜单栏项目…"
        searchField.font = .preferredFont(forTextStyle: .title3)
        searchField.controlSize = .large
        searchField.delegate = self

        let column = NSTableColumn(identifier: CellIdentifier.item)
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.style = .inset
        tableView.backgroundColor = .clear
        tableView.rowHeight = 32
        tableView.intercellSpacing = CGSize(width: 0, height: 2)
        tableView.floatsGroupRows = false
        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(rowClicked)

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false

        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.isHidden = true

        openButton.target = self
        openButton.action = #selector(openSelection)
        openButton.keyEquivalent = "\r"

        let topDivider = NSBox()
        topDivider.boxType = .separator
        let bottomDivider = NSBox()
        bottomDivider.boxType = .separator

        let content = NSView()
        for view in [searchField, topDivider, scrollView, emptyLabel, bottomDivider, openButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            searchField.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),

            topDivider.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 16),
            topDivider.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            topDivider.trailingAnchor.constraint(equalTo: content.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: topDivider.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomDivider.topAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -40),

            bottomDivider.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bottomDivider.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bottomDivider.bottomAnchor.constraint(equalTo: openButton.topAnchor, constant: -10),

            openButton.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            openButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -10),
        ])
        contentView = content
    }

    /// Shows the search panel on the given screen.
    func show(on screen: NSScreen) {
        setFrameTopLeftPoint(CGPoint(
            x: screen.frame.midX - frame.width / 2,
            y: screen.frame.midY + (frame.height / 2) + (screen.frame.height / 8)
        ))
        reloadRows()
        makeKeyAndOrderFront(nil)
        makeFirstResponder(searchField)

        mouseDownMonitor.start()

        // Close the panel when the active space changes, or when the screen parameters change.
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(self, selector: #selector(closeForNotification), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(closeForNotification), name: NSApplication.didChangeScreenParametersNotification, object: nil)

        // Menu bar items come and go with their applications.
        workspaceCenter.addObserver(self, selector: #selector(applicationsChanged), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        workspaceCenter.addObserver(self, selector: #selector(applicationsChanged), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
    }

    /// Dismisses the search panel.
    override func close() {
        guard !isClosed else {
            return
        }
        isClosed = true
        mouseDownMonitor.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        super.close()
        onClose()
    }

    override func cancelOperation(_ sender: Any?) {
        close()
    }

    @objc private func closeForNotification() {
        close()
    }

    @objc private func applicationsChanged() {
        // Give the application's menu bar items time to appear or disappear.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, !self.isClosed else {
                return
            }
            self.reloadRows()
        }
    }
}

// MARK: - Rows

extension MenuBarSearchPanel {
    private func reloadRows() {
        let previousSelection = selectedIdentity
        let query = searchField.stringValue
        let sections = itemManager.sectionedItems()

        var seen = Set<MenuBarSearchIdentity>()
        var newRows = [Row]()
        for section in MenuBarItemManager.Section.allCases {
            var sectionRows = [Row]()
            for item in (sections[section] ?? []).reversed() {
                guard
                    let title = item.searchDisplayName,
                    MenuBarSearchPolicy.matches(title, query: query),
                    seen.insert(item.searchIdentity).inserted
                else {
                    continue
                }
                sectionRows.append(.item(item, title: title))
            }
            if !sectionRows.isEmpty {
                newRows.append(.header(section.displayString))
                newRows.append(contentsOf: sectionRows)
            }
        }

        rows = newRows
        tableView.reloadData()
        emptyLabel.isHidden = !newRows.isEmpty

        let selection = MenuBarSearchPolicy.selection(
            keeping: previousSelection,
            available: newRows.compactMap(\.identity)
        )
        select(selection)
    }

    private func select(_ identity: MenuBarSearchIdentity?) {
        if let identity, let index = rows.firstIndex(where: { $0.identity == identity }) {
            tableView.selectRowIndexes([index], byExtendingSelection: false)
            tableView.scrollRowToVisible(index)
        } else {
            tableView.deselectAll(nil)
        }
        openButton.isEnabled = selectedIdentity != nil
    }

    private func moveSelection(by offset: Int) {
        let identities = rows.compactMap(\.identity)
        guard !identities.isEmpty else {
            return
        }
        let index = selectedIdentity.flatMap { identities.firstIndex(of: $0) }
        let nextIndex = index.map { min(max($0 + offset, 0), identities.count - 1) } ?? 0
        select(identities[nextIndex])
    }

    private func icon(for item: MenuBarItem) -> NSImage? {
        if let icon = icons[item.ownerPID] {
            return icon
        }
        let icon = item.owningApplication?.icon ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)
        icons[item.ownerPID] = icon
        return icon
    }

    @objc private func rowClicked() {
        guard rows.indices.contains(tableView.clickedRow), rows[tableView.clickedRow].identity != nil else {
            return
        }
        openSelection()
    }

    @objc private func openSelection() {
        guard let selection = selectedIdentity else {
            return
        }
        let itemManager = itemManager
        close()
        Task { @MainActor in
            // A row action runs at the end of the user's mouse-up event. Give AppKit
            // enough time to dismiss the nonactivating panel before synthesizing a
            // second click for another process's menu bar item.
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

// MARK: - MenuBarSearchPanel: NSSearchFieldDelegate

extension MenuBarSearchPanel: NSSearchFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        reloadRows()
    }

    // Commands are not sent while the input method is composing text, so
    // these keys remain available to it.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
        case #selector(NSResponder.insertNewline(_:)):
            openSelection()
        case #selector(NSResponder.cancelOperation(_:)):
            close()
        default:
            return false
        }
        return true
    }
}

// MARK: - MenuBarSearchPanel: NSTableViewDataSource, NSTableViewDelegate

extension MenuBarSearchPanel: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        rows[row].identity == nil
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        rows[row].identity != nil
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        rows[row].identity == nil ? 22 : 32
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rowView = tableView.makeView(withIdentifier: CellIdentifier.row, owner: nil) as? HoverRowView ?? {
            let rowView = HoverRowView()
            rowView.identifier = CellIdentifier.row
            return rowView
        }()
        rowView.isHoverEnabled = rows[row].identity != nil
        return rowView
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .header(let title):
            let cell = tableView.makeView(withIdentifier: CellIdentifier.header, owner: nil) as? NSTableCellView
                ?? Self.makeCell(identifier: CellIdentifier.header, hasImage: false)
            cell.textField?.stringValue = title
            return cell
        case .item(let item, let title):
            let cell = tableView.makeView(withIdentifier: CellIdentifier.item, owner: nil) as? NSTableCellView
                ?? Self.makeCell(identifier: CellIdentifier.item, hasImage: true)
            cell.textField?.stringValue = title
            cell.imageView?.image = icon(for: item)
            return cell
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        openButton.isEnabled = selectedIdentity != nil
    }

    private static func makeCell(identifier: NSUserInterfaceItemIdentifier, hasImage: Bool) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier

        let textField = NSTextField(labelWithString: "")
        textField.lineBreakMode = .byTruncatingTail
        textField.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(textField)
        cell.textField = textField

        var constraints = [
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            textField.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -8),
        ]
        if hasImage {
            let imageView = NSImageView()
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(imageView)
            cell.imageView = imageView
            constraints += [
                imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
                imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                imageView.widthAnchor.constraint(equalToConstant: 24),
                imageView.heightAnchor.constraint(equalToConstant: 24),
                textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 10),
            ]
        } else {
            textField.font = .preferredFont(forTextStyle: .subheadline)
            textField.textColor = .secondaryLabelColor
            constraints.append(textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8))
        }
        NSLayoutConstraint.activate(constraints)
        return cell
    }
}

// MARK: - HoverRowView

/// A row view that shows a background while the mouse pointer is over it.
private final class HoverRowView: NSTableRowView {
    var isHoverEnabled = true {
        didSet {
            if !isHoverEnabled {
                isHovered = false
            }
        }
    }

    private var isHovered = false {
        didSet {
            if isHovered != oldValue {
                needsDisplay = true
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self
        ))
        // Rows are reused and move under a stationary mouse pointer while scrolling.
        if let window {
            let location = convert(window.mouseLocationOutsideOfEventStream, from: nil)
            isHovered = isHoverEnabled && bounds.contains(location)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = isHoverEnabled
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        guard isHovered, !isSelected else {
            return
        }
        NSColor.controlAccentColor.withAlphaComponent(0.13).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 10, dy: 0), xRadius: 7, yRadius: 7).fill()
    }
}
