import AppKit

struct LauncherAction: Codable, Equatable {
    enum Kind: String, Codable { case app, path, url, command, script, shortcut, web }
    let name: String
    let kind: Kind
    let target: String
    var alias: String?
    var key: String?
    var arguments: [String]?
    var directory: String?
    var timeout: Int?

    var item: SearchItem {
        SearchItem("custom:" + name, name, [alias, key].compactMap { $0 }.joined(separator: "   "),
                   .configured(self), alias: alias ?? "")
    }

    var command: Command? {
        guard kind == .command, let value = try? Command(target.split(separator: " ").map(String.init)) else { return nil }
        switch value {
        case .export, .windows, .list: return nil
        default: return value
        }
    }

    func validate() throws {
        func invalid(_ reason: String) -> CommandError { CommandError("\(name): \(reason)") }
        guard !name.isEmpty, !target.isEmpty else { throw invalid("empty name or target") }
        switch kind {
        case .command: if command == nil { throw invalid("unknown Control command") }
        case .script, .path:
            guard (target as NSString).expandingTildeInPath.hasPrefix("/") else { throw invalid("use an absolute path") }
        case .web:
            guard let alias, !alias.isEmpty, !alias.contains(" "), !["a", "f"].contains(alias.lowercased()),
                  key == nil, target.contains("{query}"), webURL(template: target, query: "test") != nil
            else { throw invalid("web needs a prefix and an HTTP(S) URL with {query}") }
        case .url: if URL(string: target)?.scheme == nil { throw invalid("invalid URL") }
        default: break
        }
        if let timeout, !(1...3600).contains(timeout) { throw invalid("timeout must be 1–3600 seconds") }
        if let directory, !(directory as NSString).expandingTildeInPath.hasPrefix("/") {
            throw invalid("use an absolute working directory")
        }
    }
}

func webURL(template: String, query: String) -> URL? {
    guard !query.isEmpty, let encoded = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
          let url = URL(string: template.replacingOccurrences(of: "{query}", with: encoded)),
          ["https","http"].contains(url.scheme?.lowercased()), url.host != nil else { return nil }
    return url
}
