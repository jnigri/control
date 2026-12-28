import AppKit

/// A nonactivating panel can accept text while keeping the previous app frontmost.
final class SearchPanel: NSPanel, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    override var canBecomeKey: Bool { true }
    private let field = NSTextField()
    private let table = NSTableView()
    private let hint = label("", size: 12, color: Asimov.muted)
    private var selection = Selection()
    private var outside: Any?
    private var waiting = false
    private var queuedMovement = 0
    private var queued: (Bool, Bool)?
    var input: String { field.stringValue }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 640, height: 458),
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
        icon.frame = NSRect(x: 20, y: 416, width: 24, height: 24)
        card.addSubview(icon)
        field.frame = NSRect(x: 56, y: 411, width: 560, height: 32)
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
        let scroll = NSScrollView(frame: NSRect(x: 10, y: 38, width: 620, height: 360))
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
        card.addSubview(hint)
    }

    func show() {
        let area = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame
        if let area {
            setFrameOrigin(NSPoint(x: area.midX - frame.width / 2,
                                   y: area.minY + max(0, (area.height - frame.height) * 0.6)))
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
        selection = Selection()
        queued = nil
        queuedMovement = 0
        hint.stringValue = ""
        table.reloadData()
    }

    func windowDidResignKey(_ notification: Notification) { launcher.close() }
    func controlTextDidChange(_ obj: Notification) {
        queued = nil
        queuedMovement = 0
        launcher.search()
    }

    func beginQuery() { waiting = true }

    func present(_ items: [SearchItem], fresh: Bool) {
        selection.replace(items, newQuery: fresh)
        waiting = false
        if queuedMovement != 0 { selection.move(queuedMovement); queuedMovement = 0 }
        redraw()
        if let (reveal, copy) = queued {
            queued = nil
            accept(reveal, copy)
        }
    }

    private func redraw() {
        table.reloadData()
        if let index = selection.index { table.scrollRowToVisible(index) }
        if selection.items.isEmpty { hint.stringValue = "No matches" }
        else if selection.current?.target.path != nil {
            hint.stringValue = "↩  Open       ⌘↩  Reveal in Finder       ⌘⇧C  Copy path"
        } else { hint.stringValue = "↑ ↓  Select       ↩  Run       Esc  Close" }
    }

    private func accept(_ reveal: Bool, _ copy: Bool) {
        if waiting { queued = (reveal, copy); return }
        guard let row = selection.current, !(reveal || copy) || row.target.path != nil else { NSSound.beep(); return }
        launcher.choose(row, revealInFinder: reveal, copyPath: copy)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, (field.currentEditor() as? NSTextView)?.hasMarkedText() != true {
            let cmd = event.modifierFlags.contains(.command)
            switch event.keyCode {
            case 53: launcher.close(); return
            case 125, 126:
                let movement = event.keyCode == 125 ? 1 : -1
                if waiting { queuedMovement += movement }
                else { selection.move(movement); redraw() }
                return
            case 36, 76: accept(cmd, false); return
            case 8 where cmd && event.modifierFlags.contains(.shift): accept(false, true); return
            default: break
            }
        }
        super.sendEvent(event)
    }

    @objc private func clicked() {
        let index = table.clickedRow
        guard !waiting, selection.items.indices.contains(index) else { return }
        launcher.choose(selection.items[index])
    }

    func numberOfRows(in tableView: NSTableView) -> Int { selection.items.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row index: Int) -> NSView? {
        let item = selection.items[index]
        let active = selection.index == index
        let view = NSTableCellView(frame: NSRect(x: 0, y: 0, width: tableColumn?.width ?? 610, height: 43))
        view.wantsLayer = true
        view.layer?.cornerRadius = 8
        if active { view.layer?.backgroundColor = Asimov.raised.cgColor }
        let symbol: String
        switch item.target {
        case .window: symbol = "macwindow"
        case .web: symbol = "globe"
        case .copy: symbol = "equal"
        case .configured: symbol = "bolt"
        default: symbol = "command"
        }
        let icon = NSImageView(frame: NSRect(x: 12, y: 9, width: 25, height: 25))
        if let path = item.target.path {
            icon.image = NSWorkspace.shared.icon(forFile: path)
        } else {
            icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            icon.contentTintColor = active ? Asimov.accent : Asimov.muted
        }
        view.addSubview(icon)
        let detail = label(item.detail, size: 12, color: Asimov.muted)
        let name = label(item.name, size: 15, color: Asimov.text)
        let available = view.bounds.width - 74
        let width = min(available - min(available * 0.53, name.intrinsicContentSize.width + 14),
                        ceil(detail.intrinsicContentSize.width) + 18)
        detail.frame = NSRect(x: view.bounds.width - width - 14, y: 12, width: width, height: 18)
        detail.alignment = .right
        detail.lineBreakMode = .byTruncatingMiddle
        detail.toolTip = item.detail
        view.addSubview(detail)
        name.frame = NSRect(x: 48, y: 11, width: max(0, detail.frame.minX - 60), height: 21)
        name.lineBreakMode = .byTruncatingMiddle
        view.addSubview(name)
        view.setAccessibilityLabel(item.name + " " + item.detail)
        return view
    }
}
