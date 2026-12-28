import AppKit
import Testing
@testable import Control

// Build the AppKit views without registering hotkeys, observing apps or managing any windows.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["CONTROL_PANEL_TEST"] == "1"))
struct PanelTests {
    @MainActor @Test func selectAllReplacesTheEntireQuery() throws {
        _ = NSApplication.shared
        let panel = SearchPanel()
        let field = try #require(panel.contentView?.subviews.compactMap { $0 as? NSTextField }.first)
        field.stringValue = "Résumé 📄"
        panel.makeFirstResponder(field)
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 2, length: 0))
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                                                 timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                                                 characters: "a", charactersIgnoringModifiers: "a",
                                                 isARepeat: false, keyCode: 0))
        panel.sendEvent(event)
        #expect(editor.selectedRange() == NSRange(location: 0, length: field.stringValue.utf16.count))
        editor.insertText("Ghostty", replacementRange: editor.selectedRange())
        #expect(panel.input == "Ghostty")
        panel.dismiss()
    }

    @MainActor @Test func renderPanel() throws {
        _ = NSApplication.shared
        let panel = SearchPanel()
        var calculator = SearchItem(path: "/System/Applications/Calculator.app")
        calculator.isRunning = true
        let rows = [calculator,
                    SearchItem(path: "/Users/example/Projects/Control/README.md"),
                    SearchItem("window", "Control — main", "Ghostty    Desk 3", .window(32, 99)),
                    SearchItem("command", "Show desk 3", "Control    ⌥3", .command(.show("3")))]
        let content = try #require(panel.contentView)
        let scroll = try #require(content.subviews.compactMap { $0 as? NSScrollView }.first)
        let table = try #require(scroll.documentView as? NSTableView)
        let fields = content.subviews.compactMap { $0 as? NSTextField }
        let field = try #require(fields.first)
        let bar = panel.frame
        let fieldTop = bar.minY + field.frame.maxY
        #expect(bar.height <= 70)
        #expect(scroll.isHidden && fields.filter { !$0.isHidden }.count == 1)
        try render(panel, suffix: "-empty.png")
        field.stringValue = "c"
        panel.present(rows, fresh: true)
        content.layoutSubtreeIfNeeded()
        #expect(!scroll.isHidden)
        #expect(panel.frame.maxY == bar.maxY)
        #expect(panel.frame.minY + field.frame.maxY == fieldTop)
        #expect(table.numberOfRows == 4)
        #expect(table.bounds.width > 500)
        let first = try #require(table.view(atColumn: 0, row: 0, makeIfNecessary: true))
        #expect(first.bounds.width > 500)
        #expect(first.accessibilityLabel()?.contains("Running") == true)
        #expect(first.subviews.contains { $0.toolTip == "Running" })
        let second = try #require(table.view(atColumn: 0, row: 1, makeIfNecessary: true))
        #expect(!second.subviews.contains { $0.toolTip == "Running" })
        try render(panel)
        let partial = panel.frame.height
        panel.present(rows + rows, fresh: true)
        let full = panel.frame.height
        #expect(full > partial)
        panel.present(rows + rows + rows, fresh: true)
        #expect(panel.frame.height == full)
        panel.present([], fresh: true)
        #expect(scroll.isHidden && fields.contains { !$0.isHidden && $0.stringValue == "No matches" })
        panel.clearResults()
        #expect(panel.frame == bar)
        #expect(scroll.isHidden && fields.filter { !$0.isHidden }.count == 1)
        panel.dismiss()
        #expect(panel.input.isEmpty)
        #expect(table.numberOfRows == 0)
    }

    @MainActor private func render(_ panel: SearchPanel, suffix: String = "") throws {
        if let location = ProcessInfo.processInfo.environment["CONTROL_PANEL_IMAGE"] {
            let content = try #require(panel.contentView)
            panel.effectiveAppearance.performAsCurrentDrawingAppearance {
                content.layer?.backgroundColor = Asimov.background.cgColor
            }
            let image = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: location + suffix))
        }
    }
}

extension PanelTests {
    @MainActor @Test func appActionsStayOnTheSelectedInstance() throws {
        _ = NSApplication.shared
        let panel = SearchPanel()
        var requests = [Bool]()
        let app = RunningApp(path: "/Applications/Example.app", bundle: "example", pid: 12) { force in
            requests.append(force)
            return true
        }
        panel.actionsForItem = { row in
            AppAction.menu(for: row, running: [app], choose: { _, _, _ in Issue.record("Unexpected open") },
                           quit: { target, force in _ = target.requestQuit(force) })
        }
        func press(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws {
            let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                     timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                                                     characters: "", charactersIgnoringModifiers: "",
                                                     isARepeat: false, keyCode: code))
            // The action window has the keyboard while it is open.
            let target: NSWindow = panel.actionPanel.isOpen ? panel.actionPanel : panel
            target.sendEvent(event)
        }
        let popup = panel.actionPanel
        func type(_ text: String) throws {
            let editor = try #require(popup.firstResponder as? NSTextView)
            editor.insertText(text, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        }
        let scroll = try #require(panel.contentView?.subviews.compactMap { $0 as? NSScrollView }.first)
        let table = try #require(scroll.documentView as? NSTableView)
        let row = SearchItem(path: app.path)
        panel.beginQuery()
        try press(40, .command)
        panel.present([row], fresh: true)
        // The results stay as they were, under a window at the bottom right.
        #expect(popup.isOpen && popup.shown.count == 5)
        #expect(table.numberOfRows == 1)
        #expect(popup.frame.maxX < panel.frame.maxX && popup.frame.midX > panel.frame.midX)
        #expect(popup.frame.maxY <= panel.frame.maxY - 64)
        let open = popup.frame
        try type("fq")
        #expect(popup.shown.map(\.kind) == [.force])
        #expect(popup.frame.minY == open.minY && popup.frame.height < open.height)
        try type("zzz")
        #expect(popup.shown.isEmpty)
        try press(125)
        try press(53)
        #expect(!popup.isOpen && table.numberOfRows == 1)
        try press(40, .command)
        #expect(popup.shown.count == 5)
        try press(40, .command)
        #expect(!popup.isOpen)
        try press(40, .command)
        // A refresh behind the window must not change which app it acts on.
        panel.present([SearchItem(path: "/Applications/Other.app")], fresh: false)
        #expect(popup.shown.count == 5)
        for _ in 0..<4 { try press(125) }
        #expect(requests.isEmpty)
        try press(36)
        #expect(requests == [true])
        panel.dismiss()
    }
}

@Suite struct AppActionTests {
    @Test func actionsMatchTheApplication() {
        let row = SearchItem(path: "/Applications/Example.app")
        let instance = RunningApp(path: row.id, bundle: "example", pid: 101) { _ in true }
        let copy = RunningApp(path: "/Other/Example.app", bundle: "example", pid: 102) { _ in true }
        var requests = [pid_t]()
        func menu(_ item: SearchItem, _ apps: [RunningApp]) -> [AppAction] {
            AppAction.menu(for: item, running: apps, choose: { _, _, _ in }, quit: { app, force in
                requests.append(force ? -app.pid : app.pid)
            })
        }
        #expect(menu(row, []).map(\.kind) == [.open, .reveal, .copy])
        #expect(menu(SearchItem(path: "/tmp/example.txt"), [instance]).isEmpty)
        let actions = menu(row, [copy, instance])
        #expect(actions.map(\.kind) == [.open, .reveal, .copy, .quit, .force])
        actions.first { $0.kind == .quit }?.perform()
        actions.first { $0.kind == .force }?.perform()
        #expect(requests == [101, -101])
        func find(_ text: String) -> [AppAction.Kind] { AppAction.filter(actions, text).map(\.kind) }
        #expect(find("") == actions.map(\.kind))
        #expect(find("quit") == [.quit, .force])
        #expect(find("FQ") == [.force])
        #expect(find("f q") == [.force])
        #expect(find("cpth") == [.copy])
        #expect(find("finder") == [.reveal])
        #expect(find("zzz").isEmpty)
        let alias = LauncherAction(name: "Alias", kind: .app, target: "example").item
        let instances = menu(alias, [instance, copy]).filter { $0.kind == .force }
        #expect(instances.map(\.detail) == ["Example · PID 101", "Example · PID 102"])
    }
}
