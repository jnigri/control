import AppKit

/// A borderless rounded panel that takes the keyboard without activating Control.
class CardPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    init(size: NSSize, radius: CGFloat) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        let card = NSView(frame: contentView!.bounds)
        card.wantsLayer = true
        card.layer?.cornerRadius = radius
        card.layer?.masksToBounds = true
        contentView = card
    }

    // Layer colors do not follow the appearance on their own.
    func paint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            contentView?.layer?.backgroundColor = Asimov.background.cgColor
            contentView?.layer?.borderColor = Asimov.muted.withAlphaComponent(0.35).cgColor
        }
    }
}

/// The actions of one app, in a small window over the search results. Typing filters them.
final class ActionPanel: CardPanel, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    private static let width: CGFloat = 300
    private static let fieldHeight: CGFloat = 42
    private static let padding: CGFloat = 6
    private static let maxRows = 8
    private static let recorderHeight: CGFloat = 132
    private let field = NSTextField()
    private let line = NSBox()
    private let scroll = NSScrollView()
    private let table = NSTableView()
    private var all = [AppAction]()
    private(set) var shown = [AppAction]()
    private var index = 0
    var isOpen: Bool { !all.isEmpty }
    /// Takes the new keys. Returns why they cannot be used.
    private var save: ((Chord) -> String?)?
    private let recorder = NSView()
    private let recorderTitle = label("", size: 12, color: Asimov.muted)
    private let recorderKeys = label("", size: 22, color: Asimov.accent)
    private let recorderNote = label("", size: 12, color: Asimov.muted)
    var isRecording: Bool { save != nil }
    var canKill: Bool { all.contains { $0.kind == .force } }
    var back: () -> Void = {}
    /// The window has another size or content: put it back in its corner.
    var changed: () -> Void = {}

    init() {
        super.init(size: NSSize(width: Self.width, height: Self.fieldHeight), radius: 12)
        delegate = self
        let card = contentView!
        card.layer?.borderWidth = 1
        // The field sits at the bottom, so it stays still while the list above it shrinks.
        field.frame = NSRect(x: 16, y: 11, width: Self.width - 32, height: 20)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 14)
        field.textColor = Asimov.text
        field.placeholderString = "Search actions"
        field.setAccessibilityLabel("Search actions")
        field.delegate = self
        field.isAutomaticTextCompletionEnabled = false
        card.addSubview(field)
        line.boxType = .separator
        line.frame = NSRect(x: 0, y: Self.fieldHeight - 1, width: Self.width, height: 1)
        card.addSubview(line)
        scroll.frame = NSRect(x: Self.padding, y: Self.fieldHeight + Self.padding,
                              width: Self.width - 2 * Self.padding, height: 0)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let column = NSTableColumn(identifier: .init("action"))
        column.width = scroll.frame.width
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 34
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
        recorder.frame = NSRect(x: 0, y: 0, width: Self.width, height: Self.recorderHeight)
        recorder.isHidden = true
        for (view, y, height) in [(recorderTitle, 98, 18), (recorderKeys, 56, 30), (recorderNote, 14, 32)]
            as [(NSTextField, CGFloat, CGFloat)] {
            view.frame = NSRect(x: 14, y: y, width: Self.width - 28, height: height)
            view.alignment = .center
            view.lineBreakMode = .byTruncatingMiddle
            recorder.addSubview(view)
        }
        recorderNote.maximumNumberOfLines = 2
        recorderNote.lineBreakMode = .byWordWrapping
        card.addSubview(recorder)
    }

    func open(_ actions: [AppAction]) {
        all = actions
        field.stringValue = ""
        paint()
        filter()
        makeFirstResponder(field)
    }

    func dismiss() {
        guard isOpen else { return }
        stopRecording()
        all = []
        shown = []
        table.reloadData()
        parent?.removeChildWindow(self)
        orderOut(nil)
    }

    /// Bottom right, above the footer. With few results the list hangs lower instead of covering the search bar.
    func place(over rect: NSRect, below bar: CGFloat, above footer: CGFloat) {
        let y = min(rect.minY + footer, rect.maxY - bar - (isRecording ? Self.recorderHeight : height(all.count)))
        setFrameOrigin(NSPoint(x: rect.maxX - Self.width - 10, y: y))
    }

    /// Ask for a shortcut in place of the list. Escape goes back to the list.
    func record(for name: String, save: @escaping (Chord) -> String?) {
        guard isOpen else { return }
        self.save = save
        recordChord = { [weak self] in self?.take($0) }
        makeFirstResponder(nil)
        recorderTitle.stringValue = "Shortcut for " + name
        prompt(Chord.symbols(0), "Include ⌘, ⌃, ⌥ or fn")
        for view in [field, line, scroll] { view.isHidden = true }
        recorder.isHidden = false
        setFrame(NSRect(origin: frame.origin, size: NSSize(width: Self.width, height: Self.recorderHeight)), display: false)
        changed()
    }

    private func stopRecording() {
        guard isRecording else { return }
        save = nil
        recordChord = nil
        recorder.isHidden = true
        field.isHidden = false
        filter()
        makeFirstResponder(field)
        changed()
    }

    private func prompt(_ keys: String, _ note: String? = nil, problem: Bool = false) {
        recorderKeys.stringValue = keys.isEmpty ? "Press keys…" : keys
        guard let note else { return }
        recorderNote.stringValue = note
        recorderNote.textColor = problem ? Asimov.accent : Asimov.muted
    }

    private func take(_ chord: Chord) {
        guard let save else { return }
        guard chord.hasModifier else {
            prompt(chord.title, "Include ⌘, ⌃, ⌥ or fn", problem: true)
            return
        }
        if let problem = save(chord) { prompt(chord.title, problem, problem: true) } else { back() }
    }

    private func listHeight(_ count: Int) -> CGFloat {
        CGFloat(min(count, Self.maxRows)) * (table.rowHeight + table.intercellSpacing.height)
    }

    private func height(_ count: Int) -> CGFloat {
        Self.fieldHeight + (count == 0 ? 0 : listHeight(count) + 2 * Self.padding)
    }

    private func filter() {
        shown = AppAction.filter(all, field.stringValue)
        index = 0
        // Resizing can synchronously ask for rows, so the table must know the new count first.
        table.reloadData()
        // An origin at the bottom keeps the field in place.
        setFrame(NSRect(origin: frame.origin, size: NSSize(width: Self.width, height: height(shown.count))),
                 display: false)
        scroll.frame.size.height = listHeight(shown.count)
        scroll.isHidden = shown.isEmpty
        line.isHidden = shown.isEmpty
        redraw()
    }

    private func redraw() {
        table.reloadData()
        if !shown.isEmpty { table.scrollRowToVisible(index) }
    }

    func controlTextDidChange(_ obj: Notification) { filter() }

    func windowDidResignKey(_ notification: Notification) {
        // The next key window is only known once this event is over.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOpen, !self.isKeyWindow else { return }
            if self.parent?.isKeyWindow == true { self.back() } else { launcher.close() }
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if isRecording {
            switch event.type {
            case .keyDown:
                if event.isARepeat { return }
                if event.keyCode == 53 { stopRecording() }
                else if let chord = Chord(event) { take(chord) }
                else { prompt("", "Use a letter, a digit or basic punctuation", problem: true) }
                return
            case .flagsChanged:
                let held = Chord.symbols(Chord.flags(event.modifierFlags))
                // Letting go of the keys leaves a refused shortcut on screen, with the reason.
                if !held.isEmpty { prompt(held) }
                return
            default: break
            }
        }
        if event.type == .keyDown, (field.currentEditor() as? NSTextView)?.hasMarkedText() != true {
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            switch event.keyCode {
            case 53: back(); return
            case 40 where flags == .command:
                if !event.isARepeat { back() }
                return
            case 125, 126:
                index = max(0, min(shown.count - 1, index + (event.keyCode == 125 ? 1 : -1)))
                redraw()
                return
            case 36, 76:
                if flags.contains(.command) { run(all.first { $0.kind == .reveal }) }
                else { run(shown.indices.contains(index) ? shown[index] : nil) }
                return
            case 8 where flags == [.command, .shift]: run(all.first { $0.kind == .copy }); return
            default: break
            }
            // This accessory app has no Edit menu to route Select All to the field editor.
            if flags == .command, event.charactersIgnoringModifiers?.lowercased() == "a" {
                field.selectText(nil)
                return
            }
        }
        super.sendEvent(event)
    }

    private func run(_ action: AppAction?) {
        if let action { action.perform() } else { NSSound.beep() }
    }

    @objc private func clicked() {
        if shown.indices.contains(table.clickedRow) { run(shown[table.clickedRow]) }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let action = shown[row], active = row == index, force = action.kind == .force
        let view = NSTableCellView(frame: NSRect(x: 0, y: 0, width: tableColumn?.width ?? 288, height: 34))
        view.wantsLayer = true
        view.layer?.cornerRadius = 7
        if active {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                view.layer?.backgroundColor = Asimov.raised.cgColor
            }
        }
        let icon = NSImageView(frame: NSRect(x: 10, y: 8, width: 18, height: 18))
        icon.image = NSImage(systemSymbolName: action.kind.symbol, accessibilityDescription: nil)
        icon.contentTintColor = force ? .systemRed : (active ? Asimov.accent : Asimov.muted)
        view.addSubview(icon)
        let name = label(action.kind.rawValue, size: 13, color: force ? .systemRed : Asimov.text)
        let nameWidth = ceil(name.intrinsicContentSize.width) + 4
        name.frame = NSRect(x: 38, y: 8, width: nameWidth, height: 18)
        view.addSubview(name)
        let detail = label(action.detail, size: 11, color: Asimov.muted)
        let x = name.frame.maxX + 10
        detail.frame = NSRect(x: x, y: 9, width: max(0, view.bounds.width - x - 10), height: 16)
        detail.alignment = .right
        detail.lineBreakMode = .byTruncatingMiddle
        detail.toolTip = action.detail
        view.addSubview(detail)
        view.setAccessibilityLabel(action.kind.rawValue + " " + action.detail)
        return view
    }
}
