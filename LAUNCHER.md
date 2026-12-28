# A launcher for Control

Start with local files, folders and applications. The [roadmap](ROADMAP.md) tracks the
tasks and defines how to compare the first release with Spotlight.

## What search should feel like

| Type | Expected result | Return |
| --- | --- | --- |
| `gho` | Ghostty | Focus its window on the right desk or launch it |
| `control readme` | README.md in ~/Projects/control | Open the file |
| `f control` | Files and folders matching “control” | Open the selected item |
| `a gc` | Google Chrome | Focus or launch the app |

Show a short parent path beside a filename. Expand it enough to distinguish duplicates.
Keep the input ready while results update. Escape returns to the previous app without
moving the pointer or switching desks.

## Local search design

**Discovery.** Cache apps from the standard Applications folders separately from the file
index so app search is available immediately. Index filenames and paths under folders the
user selects. Keep the scope visible in Settings. Treat an app bundle as one result.
The first release searches names and paths only and works independently of Spotlight.

**Updates.** Keep scanning, index writes and icon loading out of the window manager's
refresh loop. Serve queries from the latest available snapshot. Watch configured roots for
changes and rescan affected folders after missed events. A partial scan must never replace a
complete index with an empty one because a folder was temporarily inaccessible.

**Ranking.** Prefer exact names, prefixes and word initials. Use fuzzy matches and parent
folders to narrow the results. An exact filename should outrank an incidental match in a
long path. Use selection history to break close ties. Preserve the selected item's identity
when the list refreshes. If it disappears, prevent Return from opening an unrelated item.

**Opening.** Reuse [find](Sources/Control/Command.swift) and [reveal](Sources/Control/Actions.swift)
when an app has a window. Otherwise ask [NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace)
to open it. Keep `control focus app` strict so scripts can rely on its exit status.
Run the focus lookup on selection only. It enumerates windows through Accessibility.

**Privacy.** Store the index and selection history locally, outside the settings and layout
history. Discard the query on dismissal or lock. [Export.swift](Sources/Control/Export.swift)
currently copies the entire config into bug reports. Export only approved fields before
adding folder lists or bindings to [Config.swift](Sources/Control/Config.swift).

## Integration with Control

- **Panel.** Use a keyboard-ready AppKit panel with the [menu bar's colors](Sources/Control/MenuBar.swift).
  Leave the existing Option + Slash panel intact. Keep Control's own panel out of window results.
- **Window search.** In the second milestone, add a row per window with its desk key.
  If Ghostty has shells on desks 1 and 3, choosing the one on desk 3 reveals it.
  The generic Ghostty row still follows the existing preference for a visible window.
- **Bindings.** Share action IDs between search and [Keys.swift](Sources/Control/Keys.swift).
  Replace the Shift flag with a modifier set. Retain registration handles for settings sync.
  [main.swift](Sources/Control/main.swift) currently registers keys before loading settings.
- **Scripts.** Keep configured executables separate from the socket command parser. Run
  [Apple Shortcuts](https://support.apple.com/guide/shortcuts-mac/apd455c82f02/mac)
  through the same asynchronous runner. A [Raycast command link](https://manual.raycast.com/action-panel)
  still requires Raycast during migration.
- **Auto Quit.** Track application deactivation in [Events.swift](Sources/Control/Events.swift).
  Use Control's visible desks to distinguish windows on another monitor from those parked
  offscreen. Leave media, recording and long-running job apps out of the initial rules.
  [Raycast's playback and recording exceptions](https://manual.raycast.com/auto-quit) are
  outside the estimate.
