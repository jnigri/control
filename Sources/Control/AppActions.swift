import AppKit

// Keep the actual instance instead of looking it up by name or PID again after a click.
struct RunningApp {
    let path: String
    let bundle: String?
    let pid: pid_t
    let requestQuit: (_ force: Bool) -> Bool

    static func snapshot() -> [RunningApp] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, app != NSRunningApplication.current,
                  !app.isTerminated, let url = app.bundleURL else { return nil }
            return RunningApp(path: url.path, bundle: app.bundleIdentifier,
                              pid: app.processIdentifier) { force in
                guard !app.isTerminated else { return false }
                return force ? app.forceTerminate() : app.terminate()
            }
        }
    }
}

// Only send value types to the matching queue. Path distinguishes separate copies of an app.
struct RunningApps {
    let items: [SearchItem]
    private let paths: Set<String>
    private let bundles: Set<String>

    init(_ apps: [RunningApp]) {
        paths = Set(apps.map(\.path))
        bundles = Set(apps.compactMap(\.bundle))
        items = paths.map(SearchItem.init(path:))
    }

    func contains(_ target: Destination) -> Bool {
        switch target {
        case .app(let path): paths.contains(path)
        case .configured(let action): action.kind == .app && bundles.contains(action.target)
        default: false
        }
    }
}

extension SearchItem {
    var isApplication: Bool {
        switch target {
        case .app: true
        case .configured(let action): action.kind == .app
        default: false
        }
    }
}

struct AppAction {
    enum Kind: String {
        case open = "Open", reveal = "Reveal in Finder", copy = "Copy Path"
        case quit = "Quit", force = "Force Quit"

        var symbol: String {
            switch self {
            case .open: "arrow.up.forward.app"
            case .reveal: "folder"
            case .copy: "doc.on.doc"
            case .quit: "power"
            case .force: "exclamationmark.octagon"
            }
        }
    }

    let kind: Kind
    let detail: String
    let perform: () -> Void

    /// The actions that match, best first. An empty query keeps the menu order.
    static func filter(_ actions: [AppAction], _ text: String) -> [AppAction] {
        // The "a " and "f " prefixes only mean something in the main search.
        let query = SearchQuery(text, scoped: false)
        let hits = actions.enumerated().compactMap { index, action in
            query.score(SearchItem("", action.kind.rawValue, "", .copy(""))).map { (index, $0, action) }
        }
        return hits.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.map(\.2)
    }

    static func menu(for row: SearchItem, running: [RunningApp],
                     choose: @escaping (SearchItem, Bool, Bool) -> Void,
                     quit: @escaping (RunningApp, Bool) -> Void) -> [AppAction] {
        let matches: [RunningApp]
        switch row.target {
        case .app(let path):
            let actual = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            matches = running.filter {
                $0.path == path || URL(fileURLWithPath: $0.path).resolvingSymlinksInPath().path == actual
            }
        case .configured(let action) where action.kind == .app:
            matches = running.filter { $0.bundle == action.target }
        default: return []
        }
        var items = [AppAction(kind: .open, detail: row.name) { choose(row, false, false) }]
        if row.target.path != nil {
            items.append(AppAction(kind: .reveal, detail: "⌘↩") { choose(row, true, false) })
            items.append(AppAction(kind: .copy, detail: "⌘⇧C") { choose(row, false, true) })
        }
        for app in matches {
            let name = (app.path as NSString).lastPathComponent as NSString
            let detail = name.deletingPathExtension + (matches.count > 1 ? " · PID \(app.pid)" : "")
            items.append(AppAction(kind: .quit, detail: detail) { quit(app, false) })
            items.append(AppAction(kind: .force, detail: detail) { quit(app, true) })
        }
        return items
    }
}
