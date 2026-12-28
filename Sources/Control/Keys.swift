import Carbon

// Global shortcuts, through the Carbon hot key API. It needs no extra permission,
// and macOS swallows the key, so the focused app never sees it.

private var commands: [UInt32: Command] = [:]

/// Option is common to every shortcut. Keep the table separate from Carbon registration
/// so the tests can check the actual physical keys without claiming them.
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

/// Install one handler for all shortcuts. It looks up the command by the shortcut's id.
func listenForKeys() {
    for (index, key) in shortcuts.enumerated() {
        let id = UInt32(index + 1)
        let modifiers = optionKey | (key.shift ? shiftKey : 0)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(key.code), UInt32(modifiers), EventHotKeyID(signature: 0, id: id),
                                         GetEventDispatcherTarget(), 0, &ref)
        if status == noErr {
            commands[id] = key.command
        } else {
            print("Cannot register shortcut for \(key.command) (Carbon error \(status)).")
        }
    }
    var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
        var id = EventHotKeyID()
        GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                          nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
        _ = try? commands[id.id]?.run()
        return noErr
    }, 1, &pressed, nil, nil)
}

/// Key codes name physical keys, by their place on a U.S. keyboard.
private let keyCodes: [String: Int] = [
    "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4, "5": kVK_ANSI_5,
    "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9, "0": kVK_ANSI_0,
    "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E,
    "F": kVK_ANSI_F, "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J,
    "K": kVK_ANSI_K, "L": kVK_ANSI_L, "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O,
    "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R, "S": kVK_ANSI_S, "T": kVK_ANSI_T,
    "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X, "Y": kVK_ANSI_Y,
    "Z": kVK_ANSI_Z,
]
