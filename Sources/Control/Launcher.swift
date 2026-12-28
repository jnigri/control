import AppKit

let launcher = Launcher()

func focusExistingApp(_ bundle: String) -> Bool {
    guard !paused, let window = find(.app(bundle)) else { return false }
    reveal(window)
    return true
}

func focusSelectedWindow(_ number: CGWindowID, owner: pid_t) -> Bool {
    guard !paused, let window = orderedDesks().flatMap(\.windows).first(where: {
        pid(of: $0) == owner && mac.number(of: $0) == number
    }), !mac.isMinimized(window) else { return false }
    reveal(window)
    return true
}

private func commandsForSearch() -> [SearchItem] {
    var rows = [SearchItem]()
    for key in shortcuts {
        guard let id = key.command.logName else { continue }
        let name: String
        switch key.command {
        case .show(let desk): name = "Show desk " + desk
        case .send(let desk): name = "Send window to desk " + desk
        case .menu: name = "Show desks"
        case .showPrevious: name = "Previous desk"
        case .float: name = "Toggle floating"
        case .fullscreen: name = "Toggle full screen"
        default: name = id.capitalized
        }
        rows.append(SearchItem("control:" + id, name, "Control    " + key.display, .command(key.command)))
    }
    return rows
}

final class Launcher {
    let catalog = Catalog()
    private lazy var panel = SearchPanel()
    private var commands = [SearchItem]()
    private var windows = [SearchItem]()
    private var runningApps = RunningApps([])
    private let matching = OperationQueue()
    private let titles = OperationQueue()
    private let historyKey = "launcherSelections"
    private var usage = [String: Usage]()
    private var generation = 0
    private var session = 0
    private var active = false
    private var lastQuery: String?

    init() {
        matching.maxConcurrentOperationCount = 1
        matching.qualityOfService = .userInitiated
        titles.maxConcurrentOperationCount = 1
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let saved = try? JSONDecoder().decode([String: Usage].self, from: data) { usage = saved }
        catalog.changed = { [weak self] in
            self?.search()
            if settingsWindow.window?.isVisible == true { settingsWindow.updateLauncher() }
        }
    }

    func configure() {
        commands = commandsForSearch() + (config.actions ?? []).filter { $0.kind != .web }.map(\.item)
        catalog.configure(config.searchFolders ?? [:])
        search()
    }

    func resetHistory() {
        usage = [:]
        UserDefaults.standard.removeObject(forKey: historyKey)
        search()
    }

    func toggle() {
        guard !paused else { return }
        if active { close(); return }
        menuBar.close()
        active = true
        session += 1
        panel.show()
        appsChanged()
        loadWindows()
    }

    func appsChanged() {
        guard active else { return }
        runningApps = RunningApps(RunningApp.snapshot())
        search()
    }

    func close() {
        guard active else { return }
        active = false
        session += 1
        generation += 1
        lastQuery = nil
        matching.cancelAllOperations()
        titles.cancelAllOperations()
        windows = []
        runningApps = RunningApps([])
        panel.dismiss()
    }

    // Snapshot desk membership on the main thread. A slow app must not hold up the field.
    private func loadWindows() {
        let version = session, system = mac
        let desks = orderedDesks().map { ($0.name, $0.windows) }
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak operation, weak self] in
            var rows = [SearchItem]()
            for (desk, windows) in desks {
                for window in windows {
                    if operation?.isCancelled != false { return }
                    let owner = pid(of: window)
                    guard owner != getpid(), let number = system.number(of: window) else { continue }
                    let app = system.appName(of: window) ?? "Window"
                    let title = system.title(of: window)
                    rows.append(SearchItem("window:\(owner):\(number)", title.isEmpty ? app : title,
                                           app + "    Desk " + desk, .window(number, owner)))
                }
            }
            let snapshot = rows
            DispatchQueue.main.async {
                guard let self, self.session == version else { return }
                self.windows = snapshot
                self.search()
            }
        }
        titles.addOperation(operation)
    }

    func search() {
        guard active else { return }
        generation += 1
        let version = generation, input = panel.input
        matching.cancelAllOperations()
        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            lastQuery = nil
            panel.clearResults()
            return
        }
        let groups = catalog.groups + [windows, commands], counts = usage, running = runningApps
        let special = specialResult(input, actions: config.actions ?? [])
        let fresh = lastQuery != input
        if fresh {
            lastQuery = nil
            panel.beginQuery()
        }
        let operation = BlockOperation()
        operation.addExecutionBlock { [weak operation, weak self] in
            let rows = special.map { [$0] } ?? SearchQuery(input).results(groups, usage: counts, running: running) {
                operation?.isCancelled != false
            }
            DispatchQueue.main.async {
                guard let self, self.generation == version, self.active else { return }
                self.lastQuery = input
                self.panel.present(rows, fresh: fresh)
            }
        }
        matching.addOperation(operation)
    }

    func actions(for row: SearchItem) -> [AppAction] {
        let key = row.bundle.map { bundle in
            AppAction.Key(title: row.shortcutTitle, record: { [weak self] in
                self?.panel.actionPanel.record(for: row.name) { setAppShortcut($0, for: bundle) }
            }, remove: { [weak self] in
                if let problem = setAppShortcut(nil, for: bundle) { self?.close(); self?.failure(problem) }
                else { self?.panel.actionPanel.back() }
            })
        }
        return AppAction.menu(for: row, running: RunningApp.snapshot(), key: key, choose: choose) { [weak self] app, force in
            guard let self, self.active, !paused else { return }
            self.close()
            if !app.requestQuit(force) { self.failure("The app already exited or macOS declined the request.") }
        }
    }

    func choose(_ row: SearchItem, revealInFinder: Bool = false, copyPath: Bool = false) {
        guard !paused else { return }
        close()
        if let path = row.target.path {
            if copyPath { execute(.copy(path)); return }
            if revealInFinder {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                return
            }
        }
        if row.remember {
            usage[row.id, default: Usage()].count += 1
            usage[row.id]?.last = Date()
            if usage.count > 500, let oldest = usage.min(by: { $0.value.last < $1.value.last })?.key {
                usage[oldest] = nil
            }
            UserDefaults.standard.set(try? JSONEncoder().encode(usage), forKey: historyKey)
        }
        execute(row.target)
    }

    func execute(_ target: Destination) {
        guard !paused else { return }
        let workspace = NSWorkspace.shared
        switch target {
        case .configured(let action):
            switch action.kind {
            case .command: if let command = action.command { execute(.command(command)) }
            case .script, .shortcut:
                ScriptRunner.run(action) { [weak self] message in
                    if let message { self?.failure(action.name + " · " + message) }
                }
            case .url: if let url = URL(string: action.target) { execute(.web(url)) }
            case .path: execute(.file((action.target as NSString).expandingTildeInPath))
            case .app:
                guard let url = workspace.urlForApplication(withBundleIdentifier: action.target) else {
                    failure("Application not found"); return
                }
                execute(.app(url.path))
            case .web: break
            }
        case .command(let command):
            do { try command.run() } catch { failure("Command unavailable") }
        case .app(let path):
            let url = URL(fileURLWithPath: path)
            if let bundle = Bundle(url: url)?.bundleIdentifier, focusExistingApp(bundle) { return }
            workspace.openApplication(at: url, configuration: .init()) { _, error in
                if error != nil { DispatchQueue.main.async { self.failure("Could not open application") } }
            }
        case .file(let path):
            if !workspace.open(URL(fileURLWithPath: path)) { failure("Could not open item") }
        case .window(let number, let owner):
            if !focusSelectedWindow(number, owner: owner) { NSSound.beep() }
        case .web(let url):
            if !workspace.open(url) { failure("Could not open URL") }
        case .copy(let value):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
        }
    }

    private func failure(_ text: String) {
        guard !paused else { return }
        let alert = NSAlert()
        alert.messageText = text
        alert.runModal()
    }
}
