import Foundation
import CoreGraphics

enum Destination: Equatable {
    case file(String), app(String), window(CGWindowID, pid_t)
    case command(Command)
    indirect case configured(LauncherAction)
    case copy(String), web(URL)

    var path: String? {
        switch self {
        case .file(let path), .app(let path): path
        default: nil
        }
    }
}

struct SearchItem {
    let id: String
    let name: String
    let detail: String
    let target: Destination
    let alias: String
    let key: String
    let initials: String
    let parent: String
    var isRunning = false

    init(_ id: String, _ name: String, _ detail: String, _ target: Destination, alias: String = "") {
        self.id = id
        self.name = name
        self.detail = detail
        self.target = target
        self.alias = folded(alias)
        key = folded(name)
        initials = key.split { !$0.isLetter && !$0.isNumber }.compactMap(\.first).map(String.init).joined()
        switch target {
        case .file, .app, .window: parent = folded(detail)
        default: parent = ""
        }
    }

    init(path: String) {
        let value = path as NSString
        let isApp = value.pathExtension.lowercased() == "app"
        let name = value.lastPathComponent as NSString
        let parent = (value.deletingLastPathComponent as NSString).abbreviatingWithTildeInPath
        self.init(path, isApp ? name.deletingPathExtension : name as String, parent, isApp ? .app(path) : .file(path))
    }

    var remember: Bool {
        switch target {
        case .window, .copy, .web: false
        default: true
        }
    }
}

private func folded(_ text: String) -> String {
    text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil).lowercased()
}

struct Usage: Codable {
    var count = 0
    var last = Date.distantPast
}

struct SearchQuery {
    enum Scope { case all, files, apps }
    let scope: Scope
    let text: String
    let tokens: [String]

    init(_ raw: String, scoped: Bool = true) {
        let input = folded(raw)
        scope = !scoped ? .all : input.hasPrefix("a ") ? .apps : input.hasPrefix("f ") ? .files : .all
        text = input.dropFirst(scope == .all ? 0 : 2).trimmingCharacters(in: .whitespacesAndNewlines)
        tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    // Only fall back to a path match when another token matches the name.
    func score(_ item: SearchItem) -> Int? {
        let app = item.isApplication
        switch scope {
        case .files: guard case .file = item.target else { return nil }
        case .apps: guard app else { return nil }
        case .all: break
        }
        if text.isEmpty { return 0 }
        // Partial matches stay below 1000, leaving the next band for running apps.
        if item.alias == text { return 2200 }
        let name = item.key
        if name == text { return 2100 }
        if name.hasPrefix(text) { return app ? 955 : 950 }
        if item.initials == text { return 930 }
        if !item.alias.isEmpty && item.alias.hasPrefix(text) { return 900 }
        if case .window = item.target, item.parent.hasPrefix(text) { return 740 }
        var best = 0
        for word in tokens {
            if name.hasPrefix(word) { best = max(best, 850) }
            else if name.contains(word) { best = max(best, 750) }
            else if tokens.count > 1 && item.parent.contains(word) { continue }
            else if word.count > 1, let gap = gap(word, in: name) { best = max(best, 650 - min(gap, 100)) }
            else { return nil }
        }
        return best == 0 ? nil : best + (app ? 1 : 0)
    }

    private func gap(_ word: String, in name: String) -> Int? {
        // Match whole characters for non-ASCII text.
        if word.utf8.contains(where: { $0 > 127 }) {
            var rest = word[...]
            var skipped = 0
            for character in name {
                if character == rest.first {
                    rest.removeFirst()
                    if rest.isEmpty { return skipped }
                } else { skipped += 1 }
            }
            return nil
        }
        var index = word.utf8.startIndex
        var distance = 0
        for byte in name.utf8 {
            if byte == word.utf8[index] {
                word.utf8.formIndex(after: &index)
                if index == word.utf8.endIndex { return distance }
            } else { distance += 1 }
        }
        return nil
    }

    func results(_ groups: [[SearchItem]], usage: [String: Usage], running: RunningApps = RunningApps([]),
                 now: Date = Date(), limit: Int = 50, cancelled: () -> Bool = { false }) -> [SearchItem] {
        struct Hit {
            let item: SearchItem
            let score: Int
            let preference: Double
            func beats(_ other: Hit) -> Bool {
                if score != other.score { return score > other.score }
                if item.isRunning != other.item.isRunning { return item.isRunning }
                if preference != other.preference { return preference > other.preference }
                if item.key.utf8.count != other.item.key.utf8.count { return item.key.utf8.count < other.item.key.utf8.count }
                if item.key != other.item.key { return item.key < other.item.key }
                return item.id < other.item.id
            }
        }
        var hits = [Hit]()
        var included = Set<String>()
        guard limit > 0, scope != .all || !text.isEmpty else { return [] }
        // Include running apps outside the indexed roots, even if they have no windows.
        for group in [running.items] + groups {
            for (i, entry) in group.enumerated() {
                if i % 256 == 0 && cancelled() { return [] }
                guard var value = score(entry) else { continue }
                var item = entry
                item.isRunning = running.contains(item.target)
                if item.isRunning && value < 1000 { value += 1000 }
                if hits.count == limit && value < hits.last!.score { continue }
                var preference = 0.0
                if let use = usage[item.id] {
                    preference = log1p(Double(use.count)) + 3 / (1 + max(0, now.timeIntervalSince(use.last)) / 86400)
                }
                let candidate = Hit(item: item, score: value, preference: preference)
                if hits.count == limit && !candidate.beats(hits.last!) { continue }
                // Two nested search roots may both include this URL.
                guard included.insert(item.id).inserted else { continue }
                let position = hits.firstIndex { candidate.beats($0) } ?? hits.count
                hits.insert(candidate, at: position)
                if hits.count > limit { included.remove(hits.removeLast().item.id) }
            }
        }
        return hits.map(\.item)
    }
}

// A refresh of the same query may move a row. Never accept its replacement by accident.
struct Selection {
    var items = [SearchItem]()
    var index: Int?
    var current: SearchItem? { index.map { items[$0] } }

    mutating func replace(_ rows: [SearchItem], newQuery: Bool) {
        let old = current?.id
        if newQuery || items.isEmpty { index = rows.indices.first }
        else { index = rows.firstIndex { $0.id == old } }
        items = rows
    }

    mutating func move(_ step: Int) {
        guard !items.isEmpty else { return }
        index = max(0, min(items.count - 1, (index ?? (step > 0 ? -1 : items.count)) + step))
    }
}
