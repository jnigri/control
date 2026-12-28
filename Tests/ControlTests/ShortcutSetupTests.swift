import AppKit
import Testing
@testable import Control

struct ShortcutSetupTests {
    @Test func defaultAndOverrides() throws {
        #expect(Config().launcherKey == "cmd+space")
        let defaults = try bindings(Config())
        #expect(defaults[SearchShortcut.primary] != nil)
        var settings = Config()
        settings.searchKey = ""
        #expect(try bindings(settings).isEmpty)
        settings.searchKey = "fn+space"
        #expect(try bindings(settings)[Chord("fn+space")] != nil)
        settings.searchKey = nil
        settings.actions = [LauncherAction(name: "Work", kind: .command, target: "show 2", key: "cmd+space")]
        let keys = try bindings(settings)
        guard case .action = keys[SearchShortcut.primary] else { Issue.record("Lost existing shortcut"); return }
    }

    @Test func conflictRecovery() throws {
        let primary = SearchShortcut.primary
        let backup = try Chord("cmd+shift+space")
        var attempted = [Chord]()
        let reserved = SearchShortcut.select(occupied: [primary]) { attempted.append($0); return true }
        #expect(attempted == [backup])
        #expect(reserved.conflict && reserved.title == "⌘⇧Space")
        let raycast = SearchShortcut.select(occupied: []) { $0 != primary }
        #expect(raycast == reserved)
        let second = SearchShortcut.select(occupied: [backup]) { $0 != primary }
        #expect(second.conflict && second.title == "⌃⌘⇧Space")
        let none = SearchShortcut.select(occupied: []) { _ in false }
        #expect(none.active == nil && none.conflict)
        let retried = SearchShortcut.select(occupied: []) { _ in true }
        #expect(!retried.conflict && retried.title == "⌘Space")
    }

    @MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["CONTROL_PANEL_TEST"] == "1"))
    func setupStates() throws {
        _ = NSApplication.shared
        let setup = ShortcutSetup()
        for state in [SearchShortcut(active: "cmd+shift+space", conflict: true),
                      SearchShortcut(active: "cmd+space"), SearchShortcut(active: nil, conflict: true)] {
            let view = setup.content(for: state, raycast: true)
            let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
            window.backgroundColor = Asimov.background
            window.contentView = view
            window.setContentSize(view.fittingSize)
            view.layoutSubtreeIfNeeded()
            #expect(view.bounds.width == 490)
            #expect(view.bounds.height > 150 && view.bounds.height < 500)
            if let dir = ProcessInfo.processInfo.environment["CONTROL_SETUP_IMAGES"] {
                let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: image)
                let file = URL(fileURLWithPath: dir).appendingPathComponent((state.active ?? "none") + ".png")
                try image.representation(using: .png, properties: [:])?.write(to: file)
            }
        }
    }
}
