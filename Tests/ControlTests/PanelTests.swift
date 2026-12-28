import AppKit
import Testing
@testable import Control

// Build the AppKit views without registering hotkeys, observing apps or managing any windows.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["CONTROL_PANEL_TEST"] == "1"))
struct PanelTests {
    @MainActor @Test func renderPanel() throws {
        _ = NSApplication.shared
        let panel = SearchPanel()
        let rows = [SearchItem(path: "/System/Applications/Calculator.app"),
                    SearchItem(path: "/Users/example/Projects/Control/README.md"),
                    SearchItem("window", "Control — main", "Ghostty    Desk 3", .window(32, 99)),
                    SearchItem("command", "Show desk 3", "Control    ⌥3", .command(.show("3")))]
        panel.present(rows, fresh: true)
        let content = try #require(panel.contentView)
        content.layoutSubtreeIfNeeded()
        let scroll = try #require(content.subviews.compactMap { $0 as? NSScrollView }.first)
        let table = try #require(scroll.documentView as? NSTableView)
        #expect(table.numberOfRows == 4)
        #expect(table.bounds.width > 500)
        let first = try #require(table.view(atColumn: 0, row: 0, makeIfNecessary: true))
        #expect(first.bounds.width > 500)
        if let location = ProcessInfo.processInfo.environment["CONTROL_PANEL_IMAGE"] {
            panel.effectiveAppearance.performAsCurrentDrawingAppearance {
                content.layer?.backgroundColor = Asimov.background.cgColor
            }
            let image = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: location))
        }
        panel.dismiss()
        #expect(panel.input.isEmpty)
        #expect(table.numberOfRows == 0)
    }
}
