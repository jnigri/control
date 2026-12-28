import Foundation
import CoreServices

struct SearchRoot: Codable, Hashable {
    let path: String
    var excluded: [String] = []
    var appsOnly = false

    static func roots(_ folders: [String: [String]]) -> [SearchRoot] {
        let applications = ["/Applications", "/System/Applications", "/System/Library/CoreServices", "~/Applications"]
        var result = applications.map { SearchRoot(path: ($0 as NSString).expandingTildeInPath, appsOnly: true) }
        for (name, excluded) in folders.sorted(by: { $0.key < $1.key }) {
            result.append(SearchRoot(path: (name as NSString).standardizingPath, excluded: excluded.sorted()))
        }
        return result
    }

    private static let ignored: Set<String> = ["node_modules", "build", "dist", "DerivedData", "Caches",
                                                "target", "vendor", "__pycache__", "Pods", "ControlSearch"]
    func ignores(_ name: String) -> Bool {
        name.hasPrefix(".") || Self.ignored.contains(name) || excluded.contains(name)
    }

    func affected(by change: String) -> Bool {
        if path == change || path.hasPrefix(change + "/") { return true }
        let base = path == "/" ? "/" : path + "/"
        guard change.hasPrefix(base) else { return false }
        return !change.dropFirst(base.count).split(separator: "/").contains { ignores(String($0)) }
    }

    /// nil means the scan was incomplete. Keep the last complete snapshot in that case.
    func scan(cancelled: () -> Bool = { false }, partial: ([SearchItem]) -> Void = { _ in }) -> [SearchItem]? {
        let files = FileManager.default
        guard files.isReadableFile(atPath: path) else { return nil }
        var failed = false
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey]
        guard let walker = files.enumerator(at: URL(fileURLWithPath: path, isDirectory: true),
                                            includingPropertiesForKeys: Array(keys),
                                            options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                            errorHandler: { _, error in
            if (error as NSError).code != NSFileReadNoSuchFileError { failed = true }
            return true
        }) else { return nil }
        var result = [SearchItem]()
        for case let url as URL in walker {
            if cancelled() { return nil }
            guard let info = try? url.resourceValues(forKeys: keys) else {
                if files.fileExists(atPath: url.path) { failed = true }
                continue
            }
            if ignores(url.lastPathComponent) {
                if info.isDirectory == true { walker.skipDescendants() }
                continue
            }
            let app = url.pathExtension.lowercased() == "app"
            if info.isDirectory == true && (app || info.isPackage == true || info.isSymbolicLink == true) {
                walker.skipDescendants()
            }
            if appsOnly && !app { continue }
            result.append(SearchItem(path: url.path))
            if result.count == 500 || result.count % 25000 == 0 { partial(result) }
        }
        if failed { partial(result); return nil }
        return result
    }
}

private struct CachedRoot: Codable {
    let root: SearchRoot
    let paths: [String]
}

final class Catalog {
    private let queue = OperationQueue()
    private let cache: URL
    private var generation = 0
    private var stream: FSEventStreamRef?
    private var roots = [SearchRoot]()
    // FSEvents reports physical paths, even when the configured root is a symlink.
    private var physical = [SearchRoot: SearchRoot]()
    private var pending = Set<SearchRoot>()
    private var busy = Set<SearchRoot>()
    private var complete = Set<SearchRoot>()
    private var inaccessible = Set<SearchRoot>()
    private var timer: Timer?
    private(set) var snapshots = [SearchRoot: [SearchItem]]()
    var changed: () -> Void = {}

    init(cache: URL = URL.cachesDirectory.appendingPathComponent("ControlSearch/index.json")) {
        self.cache = cache
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
    }

    var groups: [[SearchItem]] { roots.compactMap { snapshots[$0] } }
    var status: String {
        let count = groups.reduce(0) { $0 + $1.count }
        let errors = inaccessible.filter { !$0.appsOnly }.map(\.path).sorted()
        let summary = busy.isEmpty ? "\(count) entries" : "Indexing… \(count) entries"
        return errors.isEmpty ? summary : summary + " · Can't fully read " + errors.joined(separator: ", ")
    }

    func configure(_ folders: [String: [String]]) {
        configure(roots: SearchRoot.roots(folders))
    }

    func configure(roots newRoots: [SearchRoot]) {
        guard roots != newRoots else { return }
        generation += 1
        queue.cancelAllOperations()
        stopWatching()
        busy = []
        complete = []
        inaccessible = []
        pending = []
        roots = newRoots
        snapshots = [:]
        if newRoots.isEmpty {
            save()
            changed()
            return
        }
        watch()
        let version = generation, file = cache
        queue.addOperation { [weak self] in
            guard let data = try? Data(contentsOf: file),
                  let cache = try? JSONDecoder().decode([CachedRoot].self, from: data) else { return }
            for entry in cache where newRoots.contains(entry.root) {
                let items = entry.paths.map(SearchItem.init(path:))
                DispatchQueue.main.async {
                    guard let self, self.generation == version else { return }
                    self.snapshots[entry.root] = items
                    self.complete.insert(entry.root)
                    self.changed()
                }
            }
        }
        refresh()
    }

    func refresh() { schedule(roots) }

    private func schedule(_ requested: [SearchRoot]) {
        let version = generation
        for root in requested {
            if busy.contains(root) { pending.insert(root); continue }
            busy.insert(root)
            let task = BlockOperation()
            task.addExecutionBlock { [weak self, weak task] in
                let rows = root.scan(cancelled: { task?.isCancelled != false }) { partial in
                    DispatchQueue.main.async {
                        guard let self, self.generation == version, !self.complete.contains(root) else { return }
                        self.snapshots[root] = partial
                        self.changed()
                    }
                }
                DispatchQueue.main.async {
                    guard let self, self.generation == version else { return }
                    self.busy.remove(root)
                    if let rows {
                        self.snapshots[root] = rows
                        self.complete.insert(root)
                        self.inaccessible.remove(root)
                    } else { self.inaccessible.insert(root) }
                    self.changed()
                    if self.pending.remove(root) != nil { self.schedule([root]) }
                    else if self.busy.isEmpty { self.save() }
                }
            }
            queue.addOperation(task)
        }
    }

    private func save() {
        let data = snapshots.filter { complete.contains($0.key) }, file = cache
        queue.addOperation {
            let entries = data.map { CachedRoot(root: $0.key, paths: $0.value.map(\.id)) }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                     attributes: [.posixPermissions: 0o700])
            try? JSONEncoder().encode(entries).write(to: file, options: .atomic)
        }
    }

    // Directory events are coalesced. At most one follow-up scan per busy root.
    private func filesChanged(_ paths: [String]) {
        pending.formUnion(roots.filter { root in
            let watched = physical[root] ?? root
            return paths.contains { watched.affected(by: $0) || root.affected(by: $0) }
        })
        guard timer == nil, !pending.isEmpty else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.timer = nil
            let ready = self.pending.subtracting(self.busy)
            self.pending.subtract(ready)
            self.schedule(Array(ready))
        }
    }

    private func watch() {
        physical = [:]
        for root in roots {
            if let resolved = realpath(root.path, nil) {
                physical[root] = SearchRoot(path: String(cString: resolved), excluded: root.excluded, appsOnly: root.appsOnly)
                free(resolved)
            }
        }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, info, count, raw, flags, _ in
            guard let info else { return }
            let catalog = Unmanaged<Catalog>.fromOpaque(info).takeUnretainedValue()
            let paths = raw.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            let dropped = UInt32(kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped)
            if (0..<count).contains(where: { flags[$0] & dropped != 0 }) { catalog.refresh() }
            else { catalog.filesChanged((0..<count).map { String(cString: paths[$0]) }) }
        }, &context, roots.map(\.path) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
        0.6, FSEventStreamCreateFlags(kFSEventStreamCreateFlagIgnoreSelf | kFSEventStreamCreateFlagWatchRoot))
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            if FSEventStreamStart(stream) { return }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    private func stopWatching() {
        timer?.invalidate()
        timer = nil
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }

    deinit { stopWatching() }
}
