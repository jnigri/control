import AppKit
import Carbon

// Shortcuts for apps, recorded from the actions window (⌘K). They live in `appShortcuts` in config.json.

extension Config {
    /// The app's key, as written in the file. An action for the same app can hold one too.
    func shortcut(for bundle: String) -> String? {
        appShortcuts?[bundle] ?? actions?.first { $0.kind == .app && $0.target == bundle && $0.key != nil }?.key
    }

    /// One key per app: a new one also replaces the key of any action for the same app.
    mutating func setShortcut(_ key: String?, for bundle: String) {
        actions = actions?.map { action in
            guard action.kind == .app, action.target == bundle else { return action }
            var action = action
            action.key = nil
            return action
        }
        var keys = appShortcuts ?? [:]
        keys[bundle] = key
        appShortcuts = keys.isEmpty ? nil : keys
    }

    /// What already uses the chord, other than this app. Nil when it is free.
    func owner(of chord: Chord, except bundle: String, search: String? = nil) -> String? {
        if shortcuts.contains(where: { $0.chord == chord }) { return "Control’s own keys" }
        // The search key in use can be a temporary one that is not in the file.
        if let key = search ?? (launcherKey.isEmpty ? nil : launcherKey), (try? Chord(key)) == chord { return "Search" }
        if let action = actions?.first(where: { action in
            guard let key = action.key, !(action.kind == .app && action.target == bundle) else { return false }
            return (try? Chord(key)) == chord
        }) { return action.name }
        return appShortcuts?.first { $0.key != bundle && (try? Chord($0.value)) == chord }.map { appName($0.key) }
    }
}

func appName(_ bundle: String) -> String {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return bundle }
    return url.deletingPathExtension().lastPathComponent
}

/// Save the app's key and start using it. Nil removes it. Returns why it could not be done.
func setAppShortcut(_ chord: Chord?, for bundle: String) -> String? {
    if let chord {
        if let owner = config.owner(of: chord, except: bundle, search: searchShortcut.active) {
            return "\(chord.title) is used by \(owner)."
        }
        if isReserved(chord) { return "\(chord.title) is used by macOS." }
    }
    let before = config
    changeConfig { $0.setShortcut(chord?.text, for: bundle) }
    if config.shortcut(for: bundle) == chord?.text && (chord.map(isBound) ?? true) { return nil }
    // Do not leave a key in the file that macOS refused.
    let problem = configError ?? "This shortcut is unavailable."
    if config != before {
        changeConfig { $0.actions = before.actions; $0.appShortcuts = before.appShortcuts }
    }
    return problem
}

extension SearchItem {
    /// The bundle identifier, for an app.
    var bundle: String? {
        switch target {
        case .app(let path): Bundle(path: path)?.bundleIdentifier
        case .configured(let action) where action.kind == .app: action.target
        default: nil
        }
    }

    /// The app's key, to show next to it.
    var shortcutTitle: String? {
        guard isApplication, let bundle, let key = config.shortcut(for: bundle) else { return nil }
        return (try? Chord(key))?.title
    }
}

extension Chord {
    /// The keys held in an event. Nil for a key that config.json has no name for.
    init?(_ event: NSEvent) {
        self.init(Int(event.keyCode), Self.flags(event.modifierFlags))
        guard keyName != nil else { return nil }
    }

    static func flags(_ modifiers: NSEvent.ModifierFlags) -> Int {
        var flags = 0
        if modifiers.contains(.command) { flags |= cmdKey }
        if modifiers.contains(.option) { flags |= optionKey }
        if modifiers.contains(.control) { flags |= controlKey }
        if modifiers.contains(.shift) { flags |= shiftKey }
        if modifiers.contains(.function) { flags |= globe }
        return flags
    }

    /// Shift alone would take over a letter you type.
    var hasModifier: Bool { flags & ~shiftKey != 0 }

    /// The way config.json writes it.
    var text: String {
        let hyper = cmdKey | optionKey | controlKey | shiftKey
        var words = usesGlobe ? ["fn"] : []
        if flags & hyper == hyper { words.append("hyper") } else {
            for (flag, word) in [(controlKey, "ctrl"), (optionKey, "opt"), (shiftKey, "shift"), (cmdKey, "cmd")]
            where flags & flag != 0 { words.append(word) }
        }
        return (words + [(keyName ?? "").lowercased()]).joined(separator: "+")
    }

    static func symbols(_ flags: Int) -> String {
        [(globe, "fn "), (controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { flags & $0.0 != 0 }.map(\.1).joined()
    }

    var title: String {
        let signs = ["SLASH": "/", "MINUS": "-", "EQUAL": "=", "COMMA": ",", "PERIOD": ".",
                     "SPACE": "Space", "TAB": "⇥", "RETURN": "↩"]
        let name = keyName ?? ""
        return Self.symbols(flags) + (signs[name] ?? name)
    }
}
