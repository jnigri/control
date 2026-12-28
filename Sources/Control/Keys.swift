import Carbon
import AppKit

// The fixed Option shortcuts remain available if a custom binding fails.
struct Shortcut {
    let code: Int
    let shift: Bool
    let command: Command

    init(_ code: Int, shift: Bool = false, _ command: Command) {
        self.code = code
        self.shift = shift
        self.command = command
    }
}

let shortcuts: [Shortcut] = {
    var keys = [
        Shortcut(kVK_Tab, .showPrevious),
        Shortcut(kVK_ANSI_Minus, .shrink),
        Shortcut(kVK_ANSI_Equal, .grow),
        Shortcut(kVK_Return, shift: true, .fullscreen),
        Shortcut(kVK_Space, shift: true, .float),
        Shortcut(kVK_ANSI_Slash, .menu),
    ]
    for key in deskKeys {
        keys.append(Shortcut(keyCodes[key]!, .show(key)))
        keys.append(Shortcut(keyCodes[key]!, shift: true, .send(key)))
    }
    for (code, direction) in [(kVK_ANSI_H, Direction.left), (kVK_ANSI_J, .down), (kVK_ANSI_K, .up), (kVK_ANSI_L, .right)] {
        keys.append(Shortcut(code, .focus(direction)))
        keys.append(Shortcut(code, shift: true, .swap(direction)))
    }
    return keys
}()

/// Key codes name physical keys, by their place on a U.S. keyboard.
private let keyCodes: [String: Int] = [
    "SPACE": kVK_Space, "TAB": kVK_Tab, "RETURN": kVK_Return, "SLASH": kVK_ANSI_Slash,
    "MINUS": kVK_ANSI_Minus, "EQUAL": kVK_ANSI_Equal, "COMMA": kVK_ANSI_Comma, "PERIOD": kVK_ANSI_Period,
    "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5,
    "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9, "0": kVK_ANSI_0,
    "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E,
    "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J,
    "K": kVK_ANSI_K, "L": kVK_ANSI_L, "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O,
    "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
    "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X, "Y": kVK_ANSI_Y,
    "Z": kVK_ANSI_Z,
]

struct Chord: Hashable {
    let code: Int
    let flags: Int
    static let globe = 1 << 20

    init(_ code: Int, _ flags: Int) { self.code = code; self.flags = flags }

    init(_ text: String) throws {
        let words = text.uppercased().components(separatedBy: "+")
        guard let last = words.last, let code = keyCodes[last], words.count > 1 else {
            throw CommandError("Invalid shortcut: \(text)")
        }
        var flags = 0
        for word in words.dropLast() {
            switch word {
            case "CMD": flags |= cmdKey
            case "CTRL": flags |= controlKey
            case "OPT", "OPTION": flags |= optionKey
            case "SHIFT": flags |= shiftKey
            case "HYPER": flags |= cmdKey | optionKey | shiftKey | controlKey
            case "FN", "GLOBE": flags |= Self.globe
            default: throw CommandError("Unknown modifier: \(word)")
            }
        }
        guard flags != shiftKey else { throw CommandError("Shortcut needs more than Shift") }
        self.init(code, flags)
    }

    var keyName: String? { keyCodes.first { $0.value == code }?.key }
    var usesGlobe: Bool { flags & Self.globe != 0 }
}

enum Binding {
    case search
    case command(Command)
    case action(LauncherAction)

    func perform() {
        guard !paused else { return }
        switch self {
        case .search: launcher.toggle()
        case .command(let command): launcher.close(); _ = try? command.run()
        case .action(let action): launcher.close(); launcher.execute(.configured(action))
        }
    }
}

extension Shortcut {
    var chord: Chord { Chord(code, optionKey | (shift ? shiftKey : 0)) }
}

func bindings(_ settings: Config) throws -> [Chord: Binding] {
    var result = [Chord: Binding]()
    func add(_ text: String, _ binding: Binding) throws {
        let chord = try Chord(text)
        guard !shortcuts.contains(where: { $0.chord == chord }), result[chord] == nil else {
            throw CommandError("Duplicate shortcut: \(text)")
        }
        result[chord] = binding
    }
    for action in settings.actions ?? [] {
        if let key = action.key { try add(key, .action(action)) }
    }
    for (bundle, key) in (settings.appShortcuts ?? [:]).sorted(by: { $0.key < $1.key }) {
        try add(key, .action(LauncherAction(name: bundle, kind: .app, target: bundle, key: key)))
    }
    // An existing action on Command-Space predates the new default. Let it keep its key.
    if !settings.launcherKey.isEmpty {
        let chord = try Chord(settings.launcherKey)
        if settings.searchKey != nil || result[chord] == nil { try add(settings.launcherKey, .search) }
    }
    return result
}

struct SearchShortcut: Equatable {
    static let primary = Chord(kVK_Space, cmdKey)
    static let choices = ["cmd+space", "cmd+shift+space", "ctrl+cmd+shift+space"]
    var active: String?
    var conflict = false

    var title: String {
        guard let active else { return "Menu only" }
        return active.lowercased().components(separatedBy: "+").map { part in
            switch part {
            case "cmd": "⌘"
            case "ctrl": "⌃"
            case "opt", "option": "⌥"
            case "shift": "⇧"
            case "space": "Space"
            case "hyper": "⌃⌥⇧⌘"
            default: part.uppercased()
            }
        }.joined()
    }

    static func select(occupied: Set<Chord>, claim: (Chord) -> Bool) -> SearchShortcut {
        for name in choices {
            guard let chord = try? Chord(name), !occupied.contains(chord), claim(chord) else { continue }
            return SearchShortcut(active: name, conflict: chord != primary)
        }
        return SearchShortcut(active: nil, conflict: true)
    }
}

private(set) var searchShortcut = SearchShortcut()

/// macOS can reserve a key even if a normal Carbon registration would succeed.
private func reservedShortcuts() -> Set<Chord> {
    var array: Unmanaged<CFArray>?
    guard CopySymbolicHotKeys(&array) == noErr,
          let items = array?.takeRetainedValue() as? [[String: Any]] else { return [] }
    return Set(items.compactMap { item in
        guard item[kHISymbolicHotKeyEnabled] as? Bool == true,
              let code = item[kHISymbolicHotKeyCode] as? Int,
              let flags = item[kHISymbolicHotKeyModifiers] as? Int else { return nil }
        return Chord(code, flags)
    })
}

/// While a shortcut is being recorded, the keys Control already listens to go there instead.
var recordChord: ((Chord) -> Void)?

private func fire(_ chord: Chord, _ binding: Binding) {
    if let recordChord { recordChord(chord) } else { binding.perform() }
}

func isBound(_ chord: Chord) -> Bool { registered[chord] != nil || globeActions[chord] != nil }

func isReserved(_ chord: Chord) -> Bool { !isBound(chord) && reservedShortcuts().contains(chord) }

private var registered = [Chord: (UInt32, EventHotKeyRef)]()
private var handlers = [UInt32: (Chord, Binding)]()
private var nextKeyID: UInt32 = 0
private var globeTap: CFMachPort?
private var globeActions = [Chord: Binding]()
private var consumed = Set<Int>()

private func register(_ chord: Chord, exclusive: Bool = false) throws -> (UInt32, EventHotKeyRef) {
    nextKeyID += 1
    var ref: EventHotKeyRef?
    let status = RegisterEventHotKey(UInt32(chord.code), UInt32(chord.flags),
                                     EventHotKeyID(signature: 0, id: nextKeyID), GetEventDispatcherTarget(),
                                     exclusive ? UInt32(kEventHotKeyExclusive) : 0, &ref)
    guard status == noErr, let ref else { throw CommandError("Shortcut unavailable (Carbon \(status))") }
    return (nextKeyID, ref)
}

func listenForKeys() {
    var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                          nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
        if let (chord, binding) = handlers[id.id] { fire(chord, binding) }
        return noErr
    }, 1, &pressed, nil, nil)
    for key in shortcuts {
        if let (id, _) = try? register(key.chord) { handlers[id] = (key.chord, .command(key.command)) }
        else { print("Cannot register shortcut for \(key.command)") }
    }
}

// Claim new keys before releasing old ones. Reassigning an existing chord needs no OS call.
func updateBindings(_ settings: Config) throws {
    var next = try bindings(settings)
    var resolved = SearchShortcut(active: settings.launcherKey.isEmpty ? nil : settings.launcherKey)
    var added = [Chord: (UInt32, EventHotKeyRef)]()
    if (try? Chord(settings.launcherKey)) == SearchShortcut.primary {
        if case .search = next[SearchShortcut.primary] { next[SearchShortcut.primary] = nil }
        let reserved = reservedShortcuts().subtracting(registered.keys)
        resolved = SearchShortcut.select(occupied: reserved.union(next.keys)) { chord in
            if registered[chord] != nil { return true }
            guard let ref = try? register(chord, exclusive: true) else { return false }
            added[chord] = ref
            return true
        }
        if let name = resolved.active { next[try Chord(name)] = .search }
    }
    do {
        for (chord, action) in next where !chord.usesGlobe && registered[chord] == nil && added[chord] == nil {
            do {
                if case .search = action { added[chord] = try register(chord, exclusive: true) }
                else { added[chord] = try register(chord) }
            } catch {
                var name = settings.launcherKey
                if case .action(let value) = action { name = value.key ?? value.name }
                throw CommandError("Shortcut unavailable: \(name). Previous shortcuts are still active.")
            }
        }
        let globe = next.filter { $0.key.usesGlobe }
        if !globe.isEmpty && globeTap == nil { try installGlobeTap() }
        globeActions = globe
        if globe.isEmpty, let tap = globeTap {
            CFMachPortInvalidate(tap)
            globeTap = nil
            consumed.removeAll()
        }
    } catch {
        for (_, ref) in added.values { UnregisterEventHotKey(ref) }
        throw error
    }
    for (chord, (id, ref)) in registered where next[chord] == nil {
        UnregisterEventHotKey(ref)
        registered[chord] = nil
        handlers[id] = nil
    }
    searchShortcut = resolved
    registered.merge(added) { _, new in new }
    for (chord, (id, _)) in registered { handlers[id] = next[chord].map { (chord, $0) } }
}

// Only installed for direct Fn bindings. Leave all other keys, including Globe itself, alone.
private func installGlobeTap() throws {
    let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
    guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                      eventsOfInterest: CGEventMask(mask), callback: { _, type, event, _ in
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            consumed.removeAll()
            if let tap = globeTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        if type == .keyUp { return consumed.remove(code) == nil ? pass : nil }
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return consumed.contains(code) ? nil : pass }
        consumed.remove(code)
        guard !paused, event.flags.contains(.maskSecondaryFn) else { return pass }
        var flags = Chord.globe
        if event.flags.contains(.maskControl) { flags |= controlKey }
        if event.flags.contains(.maskAlternate) { flags |= optionKey }
        if event.flags.contains(.maskShift) { flags |= shiftKey }
        if event.flags.contains(.maskCommand) { flags |= cmdKey }
        let chord = Chord(code, flags)
        guard let binding = globeActions[chord] else { return pass }
        consumed.insert(code)
        DispatchQueue.main.async { fire(chord, binding) }
        return nil
    }, userInfo: nil) else { throw CommandError("Cannot register Globe keys. Check Accessibility permission.") }
    globeTap = tap
    CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
}

extension Shortcut {
    var display: String {
        let name = keyCodes.first { $0.value == code }?.key ?? ""
        return "⌥" + (shift ? "⇧" : "") + name
    }
}
