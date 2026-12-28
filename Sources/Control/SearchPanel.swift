import AppKit

/// A nonactivating panel can accept text while keeping the previous app frontmost.
final class SearchPanel: NSPanel, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    override var canBecomeKey: Bool { true }
    private static let barHeight: CGFloat = 64
    private static let footerHeight: CGFloat = 38
    private static let maxRows = 8
    private static let runningColor = color(light: 0x167951, dark: 0x5ac996)
    private let field = NSTextField()
    private let scroll = NSScrollView()
    private let table = NSTableView()
    private let hint = label("", size: 12, color: Asimov.muted)
    private var selection = Selection()
    private var outside: Any?
    private var waiting = false
    private var queuedMovement = 0
    private enum Request { case open, reveal, copy, actions }
    private var queued: Request?
    private var actions = [AppAction]()
    private var actionIndex = 0
    var actionsForItem: (SearchItem) -> [AppAction] = { launcher.actions(for: $0) }
    var input: String { field.stringValue }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 640, height: Self.barHeight),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        delegate = self
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        let card = NSView(frame: contentView!.bounds)
        card.wantsLayer = true
        card.layer?.cornerRadius = 16
        card.layer?.masksToBounds = true
        contentView = card
        let icon = NSImageView(image: NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)!)
        icon.contentTintColor = Asimov.accent
        icon.symbolConfiguration = .init(pointSize: 20, weight: .medium)
        icon.frame = NSRect(x: 20, y: 20, width: 24, height: 24)
        icon.autoresizingMask = .minYMargin
        card.addSubview(icon)
        field.frame = NSRect(x: 56, y: 15, width: 560, height: 32)
        field.autoresizingMask = .minYMargin
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 23, weight: .regular)
        field.textColor = Asimov.text
        field.placeholderString = "Search apps, files and windows"
        field.setAccessibilityLabel("Search")
        field.delegate = self
        field.isAutomaticTextCompletionEnabled = false
        card.addSubview(field)
        scroll.frame = NSRect(x: 10, y: Self.footerHeight, width: 620, height: 0)
        scroll.isHidden = true
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let column = NSTableColumn(identifier: .init("result"))
        column.width = 620
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 43
        table.intercellSpacing = NSSize(width: 0, height: 2)
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.style = .plain
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        scroll.documentView = table
        table.frame.size.width = scroll.contentSize.width
        card.addSubview(scroll)
        hint.frame = NSRect(x: 22, y: 10, width: 594, height: 18)
        hint.lineBreakMode = .byTruncatingMiddle
        hint.isHidden = true
        card.addSubview(hint)
    }

    private var rowPitch: CGFloat { table.rowHeight + table.intercellSpacing.height }

    // Keep the text insertion point still as results appear or disappear.
    private func resizeToRows(_ count: Int?) {
        let rows = min(count ?? 0, Self.maxRows)
        let listHeight = CGFloat(rows) * rowPitch
        let height = Self.barHeight + listHeight + (count == nil ? 0 : Self.footerHeight)
        if height != frame.height {
            var rect = frame
            rect.origin.y = rect.maxY - height
            rect.size.height = height
            setFrame(rect, display: false)
        }
        scroll.frame.size.height = listHeight
        scroll.isHidden = rows == 0
        hint.isHidden = count == nil
    }

    func show() {
        let area = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame
        if let area {
            let fullHeight = Self.barHeight + CGFloat(Self.maxRows) * rowPitch + Self.footerHeight
            let top = min(area.maxY, area.minY + max(fullHeight, area.height * 0.69))
            setFrameTopLeftPoint(NSPoint(x: area.midX - frame.width / 2, y: top))
        }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            contentView?.layer?.backgroundColor = Asimov.background.cgColor
        }
        makeKeyAndOrderFront(nil)
        makeFirstResponder(field)
        outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
            launcher.close()
        }
    }

    func dismiss() {
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
        orderOut(nil)
        field.stringValue = ""
        clearResults()
    }

    func clearResults() {
        selection = Selection()
        actions = []
        waiting = false
        queued = nil
        queuedMovement = 0
        hint.stringValue = ""
        table.reloadData()
        resizeToRows(nil)
    }

    func windowDidResignKey(_ notification: Notification) { launcher.close() }
    func controlTextDidChange(_ obj: Notification) {
        if !actions.isEmpty { actions = []; redraw() }
        queued = nil
        queuedMovement = 0
        launcher.search()
    }

    func beginQuery() { waiting = true }

    func present(_ items: [SearchItem], fresh: Bool) {
        selection.replace(items, newQuery: fresh)
        waiting = false
        if queuedMovement != 0 { selection.move(queuedMovement); queuedMovement = 0 }
        // Keep the action list pinned to the original app during background refreshes.
        if actions.isEmpty { redraw() }
        if let request = queued {
            queued = nil
            accept(request)
        }
    }

    private func redraw() {
        // Resizing the clip view can synchronously ask for newly visible rows.
        table.reloadData()
        resizeToRows(actions.isEmpty ? selection.items.count : actions.count)
        if !actions.isEmpty {
            table.scrollRowToVisible(actionIndex)
            hint.stringValue = "Esc  Back       ↩  Run       Force Quit discards unsaved work"
            if !actions.contains(where: { $0.kind == .force }) { hint.stringValue = "Esc  Back       ↩  Run" }
            return
        }
        if let index = selection.index { table.scrollRowToVisible(index) }
        if selection.items.isEmpty { hint.stringValue = "No matches" }
        else if selection.current?.isApplication == true {
            hint.stringValue = "↩  Open       ⌘K  Actions       Esc  Close"
        } else if selection.current?.target.path != nil {
            hint.stringValue = "↩  Open       ⌘↩  Reveal in Finder       ⌘⇧C  Copy path"
        } else { hint.stringValue = "↑ ↓  Select       ↩  Run       Esc  Close" }
    }

    private func accept(_ request: Request) {
        if !actions.isEmpty {
            switch request {
            case .actions: actions = []; redraw()
            case .open: actions[actionIndex].perform()
            case .reveal, .copy:
                let kind: AppAction.Kind = request == .reveal ? .reveal : .copy
                actions.first { $0.kind == kind }?.perform()
            }
            return
        }
        if waiting { queued = request; return }
        guard let row = selection.current else { NSSound.beep(); return }
        if request == .actions {
            guard row.isApplication else { NSSound.beep(); return }
            actions = actionsForItem(row)
            actionIndex = 0
            redraw()
            return
        }
        guard request == .open || row.target.path != nil else { NSSound.beep(); return }
        launcher.choose(row, revealInFinder: request == .reveal, copyPath: request == .copy)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, (field.currentEditor() as? NSTextView)?.hasMarkedText() != true {
            let cmd = event.modifierFlags.contains(.command)
            let commandOnly = event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command
            // This accessory app has no Edit menu to route Select All to the field editor.
            if commandOnly, event.charactersIgnoringModifiers?.lowercased() == "a" {
                field.selectText(nil)
                return
            }
            switch event.keyCode {
            case 53:
                if actions.isEmpty { launcher.close() } else { accept(.actions) }
                return
            case 40 where commandOnly:
                if !event.isARepeat { accept(.actions) }
                return
            case 125, 126:
                let movement = event.keyCode == 125 ? 1 : -1
                if !actions.isEmpty {
                    actionIndex = min(actions.count - 1, max(0, actionIndex + movement))
                    redraw()
                } else if waiting { queuedMovement += movement }
                else if !selection.items.isEmpty { selection.move(movement); redraw() }
                return
            case 36, 76: accept(cmd ? .reveal : .open); return
            case 8 where cmd && event.modifierFlags.contains(.shift): accept(.copy); return
            default: break
            }
        }
        super.sendEvent(event)
    }

    @objc private func clicked() {
        let index = table.clickedRow
        if !actions.isEmpty {
            if actions.indices.contains(index) { actions[index].perform() }
            return
        }
        guard !waiting, selection.items.indices.contains(index) else { return }
        launcher.choose(selection.items[index])
    }

    func numberOfRows(in tableView: NSTableView) -> Int { actions.isEmpty ? selection.items.count : actions.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row index: Int) -> NSView? {
        let action = actions.isEmpty ? nil : actions[index]
        let item = action == nil ? selection.items[index] : nil
        let active = action == nil ? selection.index == index : actionIndex == index
        let view = NSTableCellView(frame: NSRect(x: 0, y: 0, width: tableColumn?.width ?? 610, height: 43))
        view.wantsLayer = true
        view.layer?.cornerRadius = 8
        if active { view.layer?.backgroundColor = Asimov.raised.cgColor }
        let symbol: String
        switch item?.target {
        case .window: symbol = "macwindow"
        case .web: symbol = "globe"
        case .copy: symbol = "equal"
        case .configured: symbol = "bolt"
        default: symbol = "command"
        }
        let icon = NSImageView(frame: NSRect(x: 12, y: 9, width: 25, height: 25))
        if let path = item?.target.path {
            icon.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            icon.image = NSImage(systemSymbolName: action?.kind.symbol ?? symbol, accessibilityDescription: nil)
            icon.contentTintColor = action?.kind == .force ? .systemRed : (active ? Asimov.accent : Asimov.muted)
        }
        view.addSubview(icon)
        let detail = label(action?.detail ?? item?.detail ?? "", size: 12, color: Asimov.muted)
        let name = label(action?.kind.rawValue ?? item?.name ?? "", size: 15,
                         color: action?.kind == .force ? .systemRed : Asimov.text)
        let available = view.bounds.width - 74
        let width = min(available - min(available * 0.53, name.intrinsicContentSize.width + 14),
                        ceil(detail.intrinsicContentSize.width) + 18)
        detail.frame = NSRect(x: view.bounds.width - width - 14, y: 12, width: width, height: 18)
        detail.alignment = .right
        detail.lineBreakMode = .byTruncatingMiddle
        detail.toolTip = detail.stringValue
        view.addSubview(detail)
        let running = item?.isRunning == true
        let nameWidth = max(0, detail.frame.minX - 60 - (running ? 14 : 0))
        name.frame = NSRect(x: 48, y: 11, width: nameWidth, height: 21)
        name.lineBreakMode = .byTruncatingMiddle
        view.addSubview(name)
        if running {
            let x = name.frame.minX + min(nameWidth, ceil(name.intrinsicContentSize.width)) + 5
            let dot = NSView(frame: NSRect(x: x, y: 18, width: 7, height: 7))
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3.5
            dot.layer?.backgroundColor = Self.runningColor.cgColor
            dot.toolTip = "Running"
            view.addSubview(dot)
        }
        view.setAccessibilityLabel(name.stringValue + (running ? ", Running, " : " ") + detail.stringValue)
        return view
    }
}
