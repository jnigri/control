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

    @Test func anEmptyQueryNeverListsSuggestions() {
        let usage = [sample[2].id: Usage(count: 12, last: Date())]
        for empty in ["", " ", "   \n"] {
            #expect(SearchQuery(empty).results([sample], usage: usage).isEmpty)
        }
        #expect(!SearchQuery("a ").results([sample], usage: usage).isEmpty)
        #expect(!SearchQuery("f ").results([sample], usage: usage).isEmpty)
    }

    @Test func runningAppsLeadPartialMatchesButRespectExactQueries() {
        let chrome = RunningApp(path: sample[0].id, bundle: "com.google.Chrome", pid: 42) { _ in false }
        let live = RunningApps([chrome])
        let prefix = SearchItem(path: "/Applications/Chronicle.app")
        let copy = SearchItem(path: "/Other/Google Chrome.app")
        let alias = LauncherAction(name: "New tab", kind: .command, target: "menu", alias: "chr").item
        let exact = SearchItem(path: "/tmp/chr")
        let group = [prefix, copy] + sample
        let query = SearchQuery("chr")
        let matches = query.results([group], usage: [:], running: live)
        #expect(matches.map(\.id) == [chrome.path, prefix.id, copy.id])
        #expect(matches.map(\.isRunning) == [true, false, false])
        #expect(query.results([group], usage: [:]).first?.id == prefix.id)
        let ranked = query.results([group, [alias, exact]], usage: [:], running: live)
        #expect(ranked.prefix(3).map(\.id) == [alias.id, exact.id, chrome.path])
        #expect(SearchQuery("f chr").results([group], usage: [:], running: live).isEmpty)
        #expect(SearchQuery("unrelated").results([group], usage: [:], running: live).isEmpty)
        #expect(SearchQuery("").results([group], usage: [:], running: live).isEmpty)
    }

    @Test func runningAppsOutsideTheIndexAndConfiguredByBundle() {
        let app = RunningApp(path: "/Other/Ghostty.app", bundle: "test.ghostty", pid: 22) { _ in false }
        let live = RunningApps([app, app])
        let prefix = SearchItem(path: "/Applications/Ghsty Studio.app")
        let alias = LauncherAction(name: "Terminal", kind: .app, target: "test.ghostty").item
        let rows = SearchQuery("ghsty").results([[prefix]], usage: [:], running: live, limit: 1)
        #expect(rows.map(\.id) == [app.path])
        let terminal = SearchQuery("a term").results([[alias]], usage: [:], running: live)
        #expect(terminal.first?.isRunning == true)
        #expect(SearchQuery("term").results([terminal], usage: [:]).first?.isRunning == false)
    }

    @Test func appNameAlsoFindsItsWindows() {
        let row = SearchItem("42", "Project", "Ghostty    Desk 2", .window(42, 3))
        let found = SearchQuery("ghostty").results([[row], sample], usage: [:])
        #expect(found.first?.id == sample[1].id)
        #expect(found.contains { $0.id == row.id })
        #expect(!row.remember)
    }

    @Test func readmeConfiguration() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let readme = try String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8)
        let example = try #require(readme.components(separatedBy: "```json").dropFirst().first)
        let data = Data(example.components(separatedBy: "```").first!.utf8)
        let value = try JSONDecoder().decode(Config.self, from: data)
        #expect(value.actions?.count == 7)
        #expect(try bindings(value).count == 3)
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

    @Test func scanAndRescan() throws {
        let dir = temporaryFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let root = SearchRoot(path: dir.path, excluded: ["private"])
        let fm = FileManager.default
        for path in ["one", ".cache", "node_modules", "private", "Example.app/Contents"] {
            let folder = dir.appendingPathComponent(path)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data().write(to: folder.appendingPathComponent("file.txt"))
        }
        let rows = try #require(root.scan())
        #expect(Set(rows.map(\.name)) == ["one","file.txt","Example"])
        #expect(root.affected(by: dir.path + "/one"))
        #expect(!root.affected(by: dir.path + "/private"))
        #expect(!root.affected(by: dir.path + "-other"))
        #expect(root.scan(cancelled: { true }) == nil)
        try fm.moveItem(at: dir.appendingPathComponent("one"), to: dir.appendingPathComponent("two"))
        #expect(root.scan()?.contains { $0.id.hasSuffix("/two/file.txt") } == true)
        try fm.removeItem(at: dir.appendingPathComponent("two"))
        #expect(root.scan()?.count == 1)
        #expect(SearchRoot(path: dir.path + "/missing").scan() == nil)
    }

    @Test func configuration() throws {
        let text = #"{"searchKey":"fn+space","actions":[{"name":"Safari","kind":"app","target":"com.apple.Safari","key":"hyper+s"}],"searchFolders":{"~/Projects":["private"]},"autoQuit":{"test":5}}"#
        let config = try JSONDecoder().decode(Config.self, from: Data(text.utf8))
        #expect(try bindings(config).count == 2)
        #expect(try Chord("hyper+s") == Chord("ctrl+cmd+shift+opt+s"))
        #expect(try Chord("fn+s") != Chord("hyper+s"))
        #expect(try Chord("Globe+s") == Chord("fn+s"))
        #expect(try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config)) == config)
        for key in ["s", "shift+s", "option+1", "opt+shift+space", "hyper+s", "wrong+a"] {
            var next = config
            next.searchKey = key
            #expect(throws: CommandError.self) { try next.validate() }
        }
        var invalid = config
        invalid.autoQuit = ["test": 0]
        #expect(throws: CommandError.self) { try invalid.validate() }
    }

    @Test func arithmetic() {
        #expect(Arithmetic.evaluate("(19.95 * 3) + 5") == "64.85")
        #expect(Arithmetic.evaluate("1+2*3") == "7")
        #expect(Arithmetic.evaluate("8/4/2") == "1")
        #expect(Arithmetic.evaluate("-.5 * 4") == "-2")
        for invalid in ["", "234", "1/0", "1+2x", "(2+3", "4..5+6", "5 +", "1 2+3", "1/(2-2)"] {
            #expect(Arithmetic.evaluate(invalid) == nil)
        }
    }

    @Test func searchesRequireAnExplicitPrefix() throws {
        #expect(specialResult("project", actions: []) == nil)
        let action = LauncherAction(name: "Docs", kind: .web, target: "https://example.com/?q={query}", alias: "docs")
        try action.validate()
        let row = try #require(specialResult("docs a/b & c#?", actions: [action]))
        #expect(row.target == .web(URL(string: "https://example.com/?q=a%2Fb%20%26%20c%23%3F")!))
        #expect(!row.remember)
        #expect(webURL(template: "file:///{query}", query: "x") == nil)
    }

    @Test func scriptsReceiveLiteralArguments() async {
        func run(_ value: LauncherAction) async -> String? {
            await withCheckedContinuation { continuation in
                ScriptRunner.run(value) { continuation.resume(returning: $0) }
            }
        }
        let literal = "quoted ' $HOME ; $(date)"
        let action = LauncherAction(name: "test", kind: .script, target: "/bin/test", arguments: [literal, "=", literal])
        #expect(await run(action) == nil)
        #expect(await run(LauncherAction(name: "missing", kind: .script, target: "/no/such/script")) != nil)
        #expect(await run(LauncherAction(name: "fails", kind: .script, target: "/usr/bin/false")) != nil)
        let slow = LauncherAction(name: "slow", kind: .script, target: "/bin/sleep", arguments: ["4"], timeout: 1)
        #expect(await run(slow) == "Timed out")
    }

    @Test func quitOnlyOnceAndNeverWhileVisible() {
        var schedule = QuitSchedule()
        let now = Date(), rules = ["test": 1]
        for pid: pid_t in 1...4 { schedule.left(pid, bundle: "test", minutes: 1, now: now) }
        schedule.left(5, bundle: "com.apple.finder", minutes: 1, now: now)
        schedule.pending[4] = nil
        #expect(schedule.takeDue(now: now, front: nil, visible: [], rules: rules).isEmpty)
        let later = now.addingTimeInterval(61)
        #expect(schedule.takeDue(now: later, front: 1, visible: [2], rules: rules) == [3])
        #expect(schedule.takeDue(now: later, front: nil, visible: [], rules: rules).isEmpty)
        #expect(Set(schedule.pending.keys) == [2])
        schedule.resume(rules, now: later.addingTimeInterval(300))
        #expect(schedule.takeDue(now: later.addingTimeInterval(301), front: nil, visible: [], rules: rules).isEmpty)
        schedule.resume([:], now: later)
        #expect(schedule.pending.isEmpty)
    }
}

extension ControlTests {
    @Test func launcherFocusAndStaleResults() {
        let first = fake.opens(1, app: "test")
        show("3")
        let second = fake.opens(2, app: "test")
        #expect(focusExistingApp("test"))
        #expect(fake.focused == second)
        #expect(!focusExistingApp("missing"))
        #expect(!focusSelectedWindow(1, owner: 2))
        #expect(focusSelectedWindow(1, owner: 1))
        #expect(current == "1" && previous == "3" && fake.focused == first)
        fake.closes(second)
        #expect(!focusSelectedWindow(2, owner: 2))
        #expect(current == "1")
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

extension LauncherTests {
    @Test func overlappingRootsAndTilde() {
        let root = SearchRoot.roots(["~/Projects": []]).last
        #expect(root?.path == NSHomeDirectory() + "/Projects")
        let rows = SearchQuery("readme").results([sample, sample], usage: [:])
        #expect(rows.count == 2)
    }

    @MainActor @Test func cacheAndReconciliation() async throws {
        let folder = temporaryFolder(), cacheFolder = temporaryFolder()
        defer { for url in [folder,cacheFolder] { try? FileManager.default.removeItem(at: url) } }
        let cache = cacheFolder.appendingPathComponent("test.json")
        let root = SearchRoot(path: folder.path)
        let first = folder.appendingPathComponent("one")
        try Data().write(to: first)
        try Data("broken cache".utf8).write(to: cache)
        let catalog = Catalog(cache: cache)
        func wait(_ condition: () -> Bool) async throws {
            for _ in 0..<200 {
                if condition() { return }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            Issue.record("Catalog did not settle")
        }
        catalog.configure(roots: [root])
        try await wait { (try? String(contentsOf: cache, encoding: .utf8).contains("/one")) == true }
        #expect(catalog.groups.first?.first?.name == "one")
        try FileManager.default.removeItem(at: folder)
        catalog.refresh()
        try await wait { catalog.status.contains("Can't fully read") }
        #expect(catalog.groups.first?.first?.name == "one")
        let restored = Catalog(cache: cache)
        restored.configure(roots: [root])
        try await wait { restored.groups.first?.first?.name == "one" }
        restored.configure(roots: [])
        #expect(restored.groups.isEmpty)
        catalog.configure(roots: [])
        try await wait { (try? String(contentsOf: cache, encoding: .utf8)) == "[]" }
    }

    @MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["CONTROL_PANEL_TEST"] == "1"))
    func directoryEvents() async throws {
        let dir = temporaryFolder(), cache = temporaryFolder()
        defer { for url in [dir,cache] { try? FileManager.default.removeItem(at: url) } }
        let catalog = Catalog(cache: cache.appendingPathComponent("index.json"))
        catalog.configure(roots: [SearchRoot(path: dir.path)])
        try await Task.sleep(nanoseconds: 300_000_000)
        let touch = Process()
        touch.executableURL = URL(fileURLWithPath: "/usr/bin/touch")
        touch.arguments = [dir.appendingPathComponent("appeared").path]
        try touch.run()
        for _ in 0..<120 {
            if catalog.groups.first?.first?.name == "appeared" { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        Issue.record("External file creation was not reflected in the index")
    }
}
