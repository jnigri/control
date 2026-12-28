import AppKit

let shortcutSetup = ShortcutSetup()

/// Keep the user's choice while a conflicting app still owns it. A temporary shortcut
/// becomes permanent only when the user explicitly chooses to keep it.
final class ShortcutSetup: NSObject, NSWindowDelegate {
    private static let shownKey = "didExplainCommandSpaceConflict"
    private let keyboardURL = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts")!
    private let raycastURL = URL(string: "raycast://preferences")!
    private var window: NSWindow?
    private var checkOnReturn = false

    func offerIfNeeded() {
        guard searchShortcut.conflict, !paused, !UserDefaults.standard.bool(forKey: Self.shownKey) else { return }
        UserDefaults.standard.set(true, forKey: Self.shownKey)
        show()
    }

    func show() {
        launcher.close()
        if window == nil {
            let frame = NSRect(x: 0, y: 0, width: 490, height: 350)
            let panel = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .fullSizeContentView],
                                 backing: .buffered, defer: false)
            panel.title = "Search Shortcut"
            panel.titlebarAppearsTransparent = true
            panel.isMovableByWindowBackground = true
            panel.backgroundColor = Asimov.background
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            panel.center()
            window = panel
        }
        checkOnReturn = false
        render()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard checkOnReturn else { return }
        checkOnReturn = false
        if searchShortcut.conflict { retry() }
    }

    private func render(_ message: String? = nil) {
        guard let window else { return }
        let installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.raycast.macos") != nil
        let view = content(for: searchShortcut, raycast: installed, message: message ?? configError)
        window.contentView = view
        window.setContentSize(view.fittingSize)
    }

    private func open(_ url: URL) {
        checkOnReturn = true
        if !NSWorkspace.shared.open(url) {
            checkOnReturn = false
            render(url == keyboardURL ? "Open System Settings → Keyboard → Keyboard Shortcuts."
                                      : "Open Raycast and press ⌘, to change its hotkey.")
        }
    }

    private func retry() {
        if (try? Chord(config.launcherKey)) == SearchShortcut.primary {
            syncConfig()
        } else {
            changeConfig { $0.searchKey = "cmd+space" }
        }
        refresh()
        if searchShortcut.conflict && configError == nil {
            render("⌘Space is still in use. Check other launchers and input sources too.")
        } else { render() }
    }

    private func keep(_ name: String) {
        changeConfig { $0.searchKey = name }
        refresh()
        if configError == nil { window?.close() } else { render() }
    }

    private func refresh() {
        if settingsWindow.window?.isVisible == true { settingsWindow.update() }
        menuBar.update()
    }

    func content(for state: SearchShortcut, raycast: Bool, message: String? = nil) -> NSView {
        let ready = state.active.flatMap { try? Chord($0) } == SearchShortcut.primary
        let width: CGFloat = 438
        func spacer() -> NSView {
            let space = NSView()
            space.setContentHuggingPriority(.init(1), for: .horizontal)
            return space
        }
        func line(_ views: [NSView]) -> NSStackView {
            let stack = NSStackView(views: views)
            stack.alignment = .centerY
            stack.spacing = 10
            stack.widthAnchor.constraint(equalToConstant: width).isActive = true
            return stack
        }
        func note(_ text: String, color: NSColor = Asimov.muted) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.font = .systemFont(ofSize: 13)
            field.textColor = color
            field.preferredMaxLayoutWidth = width
            field.widthAnchor.constraint(equalToConstant: width).isActive = true
            return field
        }
        func step(_ symbol: String, _ name: String, _ instruction: String, _ url: URL) -> NSView {
            let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!)
            icon.symbolConfiguration = .init(pointSize: 19, weight: .medium)
            icon.contentTintColor = Asimov.text
            icon.widthAnchor.constraint(equalToConstant: 26).isActive = true
            let title = label(name, size: 14, color: Asimov.text)
            title.font = .systemFont(ofSize: 14, weight: .semibold)
            let description = NSTextField(wrappingLabelWithString: instruction)
            description.font = .systemFont(ofSize: 12)
            description.textColor = Asimov.muted
            description.preferredMaxLayoutWidth = 266
            description.widthAnchor.constraint(equalToConstant: 266).isActive = true
            let column = NSStackView(views: [title, description])
            column.orientation = .vertical
            column.alignment = .leading
            column.spacing = 3
            let open = TextButton("Open ↗") { [weak self] in self?.open(url) }
            open.setAccessibilityLabel("Open \(name) settings")
            let row = line([icon, column, spacer(), open])
            row.edgeInsets = NSEdgeInsets(top: 13, left: 12, bottom: 13, right: 12)
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 78).isActive = true
            return row
        }

        let caption = label("CURRENT SHORTCUT", size: 11, color: Asimov.muted, mono: true)
        let key = label(state.title, size: 15, color: Asimov.accent)
        key.font = .systemFont(ofSize: 15, weight: .semibold)
        let heading = label(ready ? "Search is ready" : "Use ⌘Space for Control", size: 25, color: Asimov.text)
        heading.font = .systemFont(ofSize: 25, weight: .semibold)
        var rows: [NSView] = [line([caption, spacer(), key]), heading]
        let takenByAction = config.actions?.first { action in
            guard let key = action.key else { return false }
            return (try? Chord(key)) == SearchShortcut.primary
        }
        if ready {
            rows.append(note("Press ⌘Space from any app to open search. Press it again or use Escape to close."))
        } else if state.conflict, let action = takenByAction {
            rows.append(note("“\(action.name)” already uses ⌘Space in Control. Change its key in config.json, then retry."))
        } else if state.conflict {
            let current = state.active == nil ? "Open search from the menu bar for now." :
                "Use \(state.title) for now."
            rows.append(note("⌘Space is already in use. \(current) Change it in the app that uses it. Control will retry when you return."))
            var steps = [step("keyboard", "Spotlight", "Choose Spotlight in the sidebar, then uncheck “Show Spotlight search”.", keyboardURL)]
            if raycast {
                steps.append(step("bolt", "Raycast", "In General, set Raycast Hotkey to another shortcut, such as ⌥Space.", raycastURL))
            }
            rows.append(Group(steps))
        } else {
            rows.append(note("Switch to ⌘Space to open search. Control will try a backup shortcut if another app already uses it."))
        }
        if let message { rows.append(note(message, color: Asimov.accent)) }
        var buttons: [NSView] = [spacer()]
        if ready {
            buttons.append(TextButton("Use ⌘⇧Space") { [weak self] in self?.keep("cmd+shift+space") })
            buttons.append(TextButton("Done", accent: true) { [weak self] in self?.window?.close() })
        } else {
            if state.conflict, let active = state.active {
                buttons.append(TextButton("Keep \(state.title)") { [weak self] in self?.keep(active) })
            } else {
                buttons.append(TextButton("Later") { [weak self] in self?.window?.close() })
            }
            buttons.append(TextButton(state.conflict ? "Retry ⌘Space" : "Use ⌘Space", accent: true) { [weak self] in self?.retry() })
        }
        rows.append(line(buttons))
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 42, left: 26, bottom: 24, right: 26)
        return stack
    }
}
