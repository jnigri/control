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

func specialResult(_ input: String, actions: [LauncherAction]) -> SearchItem? {
    if let split = input.firstIndex(of: " ") {
        let prefix = input[..<split].lowercased()
        let query = input[input.index(after: split)...].trimmingCharacters(in: .whitespaces)
        let action = actions.first { $0.kind == .web && $0.alias?.lowercased() == prefix }
        let template = action?.target ?? (prefix == "g" ? "https://www.google.com/search?q={query}" : "")
        if let url = webURL(template: template, query: query) {
            return SearchItem("web", query, action?.name ?? "Search Google", .web(url))
        }
    }
    if let result = Arithmetic.evaluate(input) {
        return SearchItem("math", result, "Copy answer", .copy(result))
    }
    return nil
}

/// A bounded decimal expression grammar. No evaluation of source code.
struct Arithmetic {
    private var input: ArraySlice<Character>

    static func evaluate(_ raw: String) -> String? {
        guard raw.utf8.count <= 256, raw.contains(where: { "+-*/".contains($0) }) else { return nil }
        var parser = Arithmetic(input: Array(raw)[...])
        guard let value = parser.expression(), parser.next == nil, !value.isNaN else { return nil }
        return NSDecimalNumber(decimal: value).stringValue
    }

    private var next: Character? {
        mutating get {
            while input.first?.isWhitespace == true { input.removeFirst() }
            return input.first
        }
    }

    private mutating func expression(_ minPriority: Int = 0) -> Decimal? {
        guard let first = next else { return nil }
        var value: Decimal
        switch first {
        case "(":
            input.removeFirst()
            guard let inside = expression(), next == ")" else { return nil }
            input.removeFirst()
            value = inside
        case "-", "+":
            input.removeFirst()
            guard let operand = expression(3) else { return nil }
            value = first == "-" ? -operand : operand
        default:
            let digits = input.prefix { $0.isASCII && ($0.isNumber || $0 == ".") }
            guard digits.contains(where: \.isNumber), digits.filter({ $0 == "." }).count <= 1,
                  let number = Decimal(string: String(digits), locale: Locale(identifier: "en_US_POSIX")) else { return nil }
            input.removeFirst(digits.count)
            value = number
        }
        while let op = next, "+-*/".contains(op) {
            let priority = "+-".contains(op) ? 1 : 2
            if priority < minPriority { break }
            input.removeFirst()
            guard let rhs = expression(priority + 1) else { return nil }
            switch op {
            case "+": value += rhs
            case "-": value -= rhs
            case "*": value *= rhs
            default:
                guard rhs != 0 else { return nil }
                value /= rhs
            }
            if value.isNaN { return nil }
        }
        return value
    }
}

enum ScriptRunner {
    static func run(_ action: LauncherAction, completion: @escaping (String?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let process = Process()
            let shortcut = action.kind == .shortcut
            let path = shortcut ? "/usr/bin/shortcuts" : (action.target as NSString).expandingTildeInPath
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = (shortcut ? ["run", action.target] : []) + (action.arguments ?? [])
            let cwd = ((action.directory ?? "~") as NSString).expandingTildeInPath
            process.currentDirectoryURL = URL(fileURLWithPath: cwd, isDirectory: true)
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            let finished = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in finished.signal() }
            let errorMessage: String?
            do {
                try process.run()
                if finished.wait(timeout: .now() + .seconds(action.timeout ?? 30)) == .timedOut {
                    if process.isRunning { process.terminate() }
                    errorMessage = "Timed out"
                } else {
                    errorMessage = process.terminationStatus == 0 ? nil : "Exited with status \(process.terminationStatus)"
                }
            } catch { errorMessage = "Could not start. Check the path and permissions." }
            DispatchQueue.main.async { completion(errorMessage) }
        }
    }
}
