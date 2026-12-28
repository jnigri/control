import AppKit
import Carbon
import Testing
@testable import Control

@Suite struct AppShortcutTests {
    @Test func chordsReadBackAsTheyAreWritten() throws {
        for text in ["cmd+s", "ctrl+opt+g", "hyper+space", "fn+1", "fn+hyper+a", "opt+shift+cmd+slash"] {
            #expect(try Chord(text).text == text)
        }
        #expect(try Chord("cmd+shift+opt+ctrl+s").text == "hyper+s")
        #expect(try Chord("shift+cmd+ctrl+comma").title == "⌃⇧⌘,")
        #expect(try Chord("fn+opt+space").title == "fn ⌥Space")
        #expect(!Chord(kVK_ANSI_S, shiftKey).hasModifier && !Chord(kVK_ANSI_S, 0).hasModifier)
        #expect(Chord(kVK_ANSI_S, Chord.globe).hasModifier)
    }

    @Test func oneShortcutPerApp() throws {
        var config = Config()
        config.actions = [LauncherAction(name: "Browser", kind: .app, target: "safari", alias: "b", key: "hyper+s"),
                          LauncherAction(name: "Docs", kind: .url, target: "https://example.com", key: "hyper+d")]
        #expect(config.shortcut(for: "safari") == "hyper+s")
        config.setShortcut("ctrl+opt+s", for: "safari")
        #expect(config.shortcut(for: "safari") == "ctrl+opt+s")
        #expect(config.actions?.map(\.key) == [nil, "hyper+d"])
        #expect(config.actions?.first?.alias == "b")
        try config.validate()
        guard case .action(let action) = try bindings(config)[Chord("ctrl+opt+s")] else { Issue.record("Not bound"); return }
        #expect(action.kind == .app && action.target == "safari")
        #expect(try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config)) == config)
        config.setShortcut(nil, for: "safari")
        #expect(config.shortcut(for: "safari") == nil && config.appShortcuts == nil)
    }

    @Test func aTakenShortcutNamesItsOwner() throws {
        var config = Config()
        config.actions = [LauncherAction(name: "Docs", kind: .url, target: "https://example.com", key: "hyper+d")]
        config.setShortcut("ctrl+opt+s", for: "no.such.app")
        func owner(_ key: String, search: String? = nil) throws -> String? {
            try config.owner(of: Chord(key), except: "mine", search: search)
        }
        #expect(try owner("opt+3") == "Control’s own keys")
        #expect(try owner("cmd+space") == "Search")
        #expect(try owner("cmd+shift+space", search: "cmd+shift+space") == "Search")
        #expect(try owner("hyper+d") == "Docs")
        #expect(try owner("opt+ctrl+s") == "no.such.app")
        #expect(try owner("ctrl+opt+x") == nil)
        #expect(try config.owner(of: Chord("ctrl+opt+s"), except: "no.such.app") == nil)
        config.setShortcut("hyper+d", for: "mine")
        #expect(throws: CommandError.self) { try config.validate() }
    }

    @Test func theMenuOffersTheShortcut() {
        let row = SearchItem(path: "/Applications/Example.app")
        func kinds(_ title: String?) -> [AppAction.Kind] {
            AppAction.menu(for: row, running: [], key: .init(title: title, record: {}, remove: {}),
                           choose: { _, _, _ in }, quit: { _, _ in }).map(\.kind)
        }
        #expect(kinds(nil) == [.open, .reveal, .copy, .record])
        #expect(kinds("⌃⌥G") == [.open, .reveal, .copy, .record, .unbind])
    }
}

extension PanelTests {
    @MainActor @Test func recordingAShortcut() throws {
        _ = NSApplication.shared
        let panel = SearchPanel(), popup = panel.actionPanel
        var saved = [String](), problem: String? = "⌃⌥G is used by Docs."
        panel.actionsForItem = { row in
            let key = AppAction.Key(title: nil, record: {
                popup.record(for: row.name) { saved.append($0.text); return problem }
            }, remove: {})
            return AppAction.menu(for: row, running: [], key: key, choose: { _, _, _ in Issue.record("Unexpected open") },
                                  quit: { _, _ in })
        }
        func press(_ code: Int, _ flags: NSEvent.ModifierFlags = []) throws {
            let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                                                     timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                                                     characters: "", charactersIgnoringModifiers: "",
                                                     isARepeat: false, keyCode: UInt16(code)))
            (popup.isOpen ? popup : panel).sendEvent(event)
        }
        panel.present([SearchItem(path: "/System/Applications/Calculator.app")], fresh: true)
        try press(kVK_ANSI_K, .command)
        for _ in 0..<3 { try press(kVK_DownArrow) }
        try press(kVK_Return)
        #expect(popup.isRecording && recordChord != nil)
        #expect(popup.frame.maxY <= panel.frame.maxY - 64)
        // Escape only leaves the recorder.
        try press(kVK_Escape)
        #expect(!popup.isRecording && popup.isOpen && recordChord == nil)
        #expect(popup.shown.count == 4 && popup.firstResponder is NSTextView)
        for _ in 0..<3 { try press(kVK_DownArrow) }
        try press(kVK_Return)
        // Not shortcuts: a bare letter, Shift with one, a key without a name.
        try press(kVK_ANSI_G)
        try press(kVK_ANSI_G, .shift)
        try press(kVK_F5, .command)
        #expect(saved.isEmpty && popup.isRecording)
        try press(kVK_ANSI_G, [.control, .option])
        #expect(saved == ["ctrl+opt+g"] && popup.isRecording)
        if let folder = ProcessInfo.processInfo.environment["CONTROL_RECORDER_IMAGE"] {
            let content = try #require(popup.contentView)
            let image = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder))
        }
        problem = nil
        // A key Control already listens to arrives through the recorder hook, not the window.
        recordChord?(try Chord("hyper+g"))
        #expect(saved == ["ctrl+opt+g", "hyper+g"])
        #expect(!popup.isOpen && recordChord == nil)
        panel.dismiss()
    }
}
