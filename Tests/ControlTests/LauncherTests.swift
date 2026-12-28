import Foundation
import Testing
@testable import Control

@Suite struct LauncherTests {
    private let sample = [
        "/Applications/Google Chrome.app", "/Applications/Ghostty.app", "/Users/test/Projects/control/README.md",
        "/Users/test/Projects/other/README.md", "/Users/test/Projects/Control", "/tmp/Café.txt", "/tmp/Ghostty notes"
    ].map(SearchItem.init(path:))

    @Test func ranking() {
        func first(_ query: String) -> String? { SearchQuery(query).results([sample], usage: [:]).first?.id }
        #expect(first("gc") == sample[0].id)
        #expect(first("control readme") == sample[2].id)
        #expect(first("CoNtRol") == sample[4].id)
        #expect(first("CAFE") == sample[5].id)
        #expect(first("ghsty") == sample[1].id)
        #expect(first("f ghostty") == sample[6].id)
        #expect(first("a ghostty") == sample[1].id)
        #expect(first("a cafe") == nil)
        #expect(first("f gc") == nil)
    }

    @Test func appNameAlsoFindsItsWindows() {
        let row = SearchItem("42", "Project", "Ghostty    Desk 2", .window(42, 3))
        let found = SearchQuery("ghostty").results([[row], sample], usage: [:])
        #expect(found.first?.id == sample[1].id)
        #expect(found.contains { $0.id == row.id })
        #expect(!row.remember)
    }

    @Test func historyBreaksTiesOnly() {
        let recent = Usage(count: 12, last: Date())
        let usage = [sample[3].id: recent, sample[6].id: recent]
        #expect(SearchQuery("readme").results([sample], usage: usage).first?.id == sample[3].id)
        #expect(SearchQuery("ghostty").results([sample], usage: usage).first?.id == sample[1].id)
        let custom = LauncherAction(name: "Float window", kind: .command, target: "float", alias: "gho")
        #expect(SearchQuery("gho").results([sample,[custom.item]], usage: usage).first?.id == custom.item.id)
        #expect(SearchQuery("gho").results([sample], usage: [:], cancelled: { true }).isEmpty)
    }

    @Test func lateResultsCannotStealSelection() {
        var selection = Selection()
        selection.replace(sample, newQuery: true)
        selection.move(1)
        selection.replace(Array(sample.reversed()), newQuery: false)
        #expect(selection.current?.id == sample[1].id)
        selection.replace([sample[0]], newQuery: false)
        #expect(selection.current == nil)
        selection.move(1)
        #expect(selection.current?.id == sample[0].id)
    }
}

extension LauncherTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CONTROL_BENCHMARK"] == "1"))
    func searchBenchmark() {
        let items = (0..<50000).map { SearchItem(path: "/Projects/repo-\($0 % 100)/Sources/InspectionPanel\($0).swift") }
        let queries = ["i", "in", "ins", "panel", "xyz", "repo-31 inspect", "ip", "inspnl", "f panel", "swift"]
        var times = [Double]()
        for _ in 0..<3 {
            for query in queries {
                let start = Date()
                let result = SearchQuery(query).results([items], usage: [:])
                times.append(Date().timeIntervalSince(start) * 1000)
                #expect(result.isEmpty == (query == "xyz"))
            }
        }
        print("Ranking 50000 items in milliseconds, median \(times.sorted()[15]), p95 \(times.sorted()[28])")
    }
}
