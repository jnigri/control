<p align="center">
  <img src="Icon/logo.png" width="300" alt="Control logo: a teal isometric cube on a worn cream-edged tile">
</p>

<h1 align="center">Control</h1>

<p align="center">
  A tiling window manager and local launcher for macOS.<br>
  No required config file, no macOS Spaces, no System Integrity Protection changes.
</p>

---

- **Command + Space** opens [Search](#search). Find apps, files, windows on other desks and commands.
- Windows **tile on their own**: a new window splits the focused one, a closed one gives its space back.
- Every window lives on a **desk**. The main monitor shows one desk at a time. Each extra monitor **takes a desk for itself**: the first one desk 0, the next one 9, then 8, down to 2.
- Pick a window on another desk, with Command + Tab, the Dock or Command + `, and **its desk comes on screen**.
- Dialogs and fixed-size windows **float**.
- The **pointer follows** when you switch windows with a key, Command + Tab or the Dock. It jumps to the top center of the window by default. In Settings → Pointer, choose **Top** or **Center**, or turn this off. A key that moves or resizes the window (full screen, swap, send) takes the pointer along. An empty desk puts it in the middle of the desk. Clicking a window leaves it where you clicked.
- The **mouse** works too: drag an edge and the neighbors follow, drop a window on another to trade places, drop it on another monitor to move it there.
- An unplugged monitor leaves its desk behind: its key shows it on the main monitor. The monitor **gets it back**, in the same layout, when it returns.
- A window in macOS's own full screen mode (a video, the green button) is **left alone**, and so is everything behind it.
- Windows **go back to their desk** when Control restarts. After a reboot, each app's windows go to the desk of its oldest window. A window that an app lost track of for a while, after the Mac woke up, goes back to its desk too.
- Control **keeps the last 10 layouts**: each time a window opens, closes, changes desk, trades places or a split moves, the layout before goes into the history, if it stayed at least 5 seconds. Click the clock button in the menu bar panel to list them, and pick one by the time it was replaced, to put every window back on its desk, in its place. Windows closed since are left out, windows opened since stay where they are, and the desk on screen stays. Going back keeps the layout just before, so it can be undone the same way. The history lasts across restarts of Control, until the Mac restarts.
- The menu bar shows the current desk and a small map of each monitor: one box per tiled window, filled for a full screen window. Click it, or press Option + Slash, to see every desk and its apps.
- Scripts can do what the keys do, and more, with the **`control` command**: show a desk, or bring up a window wherever it is.

## Keys

| Key                       | Action                         |
| ------------------------- | ------------------------------ |
| Command + Space | Open or close Search |
| Option + desk key         | Show desk, or focus it if already visible |
| Option + Shift + desk key | Send window to desk            |
| Option + Tab              | Previous desk                  |
| Option + H/J/K/L          | Focus left/down/up/right       |
| Option + Shift + H/J/K/L  | Swap with neighbor, or move to the monitor that way |
| Option + Minus / Equal    | Shrink / grow                  |
| Option + Shift + Enter    | Fill the desk / restore the tile |
| Option + Shift + Space    | Toggle floating                |
| Option + Slash            | Open or close the menu bar panel: every desk and its apps |

Desk keys: 0–9 and every letter except F, H, J, K, L.

Use the main Return key for Enter. Option + Shift + Enter fills the desk without switching macOS Spaces.
Press it again to restore the tile. Picking another tiled window on that desk also restores the layout.

With a second monitor plugged in, desk 0 is on it: Option + 0 gives it the focus, and Option + Shift + 0
sends the focused window there. A third monitor takes desk 9, and so on: nine extra monitors at most.
Desk 1 is always for the main monitor.

## Search

Press **Command + Space** or click the magnifying glass in the menu bar panel.
If another app has ⌘Space, Control tries ⌘⇧Space, then ⌃⌘⇧Space. The first time this
happens, a setup window shows the active shortcut. Reopen it from **Settings → Open search →
Set up…**. The menu bar magnifying glass works even when all three keys are taken.

- **Spotlight** opens Keyboard Shortcuts. Select Spotlight in the sidebar and turn off
  “Show Spotlight search” or assign it a different shortcut.
- **Raycast** opens its preferences. In General, change Raycast Hotkey.
- Return to the setup window to retry, or click **Keep** to save the temporary shortcut.
  Control leaves the other apps’ settings alone.

Search opens as a single bar. Type to see matches, press **⌘A** to replace the query,
or clear it to collapse the results.

Applications, windows and Control commands are available immediately. To include files,
choose **Settings → Folders… → Add…** and select folders. The index is local and independent
of Spotlight. Control searches names and parent paths, skipping hidden and build folders.

- Type `gc` for Google Chrome, `control readme` for this project's README, or part of a window
  title. A window result shows its desk. Picking it takes you there.
- A green dot marks a running app. Running apps lead partial matches, while exact names
  and aliases stay first.
- Select an app and press **⌘K** to open a small window with its actions at the bottom right.
  Type to filter them (`rif` finds Reveal in Finder), then press Return. **Quit** requests a normal
  quit and **Kill** stops a running app immediately, which can lose unsaved work.
  Escape or ⌘K returns to the results as they were.
- To give an app a shortcut, press **⌘K** on it, choose **Set Shortcut…** and press the keys.
  They open the app, or go to its window on any desk, from anywhere. Search shows them next to
  the app. **Remove Shortcut** takes them away. Keys already used by Control, another app's
  shortcut or macOS are refused. Most ⌥ keys belong to desks, so try ⌃⌥, ⌃⌥⇧⌘ or fn. Auto Quit always uses a normal quit.
- Use `a ` to limit results to apps or `f ` for files and folders.
- Move with the arrows. Return opens a result, Command + Return reveals a file or app in
  Finder, and Command + Shift + C copies its path. Escape cancels.
- Type `(19.95 * 3) + 5` and press Return to copy `64.85`. Type `g swift packages` and
  press Return to search Google. Web search sends nothing while typing.
- **Reset ranking** clears local selection history. **Pause Auto Quit** and **Preview…**
  control idle timers, which are off until configured.

### Configure the launcher

Merge the fields you want into `~/.config/control/config.json`, then click **Sync** in
Settings. The following example includes a Globe binding, a Hyper binding and an optional
five-minute Auto Quit rule for Calculator. The script path and Apple Shortcut name are examples.

```json
{
  "searchKey": "cmd+space",
  "searchFolders": { "~/Projects": ["scratch"], "~/Downloads": [] },
  "actions": [
    { "name": "Safari", "kind": "app", "target": "com.apple.Safari", "key": "fn+s" },
    { "name": "Projects", "kind": "path", "target": "~/Projects", "key": "hyper+p" },
    { "name": "GitHub", "kind": "url", "target": "https://github.com", "alias": "gh" },
    { "name": "Work desk", "kind": "command", "target": "show 3", "alias": "work" },
    { "name": "Build", "kind": "script", "target": "~/bin/build", "arguments": ["--fast"], "directory": "~/Projects/control", "timeout": 120 },
    { "name": "Start focus", "kind": "shortcut", "target": "Start Focus" },
    { "name": "DuckDuckGo", "kind": "web", "target": "https://duckduckgo.com/?q={query}", "alias": "ddg" }
  ],
  "appShortcuts": { "com.apple.Notes": "ctrl+opt+n" },
  "autoQuit": { "com.apple.calculator": 5 },
  "keepVisible": true,
  "pauseAutoQuit": false
}
```

**Keys.** Use `cmd`, `ctrl`, `opt`, `shift`, `fn` (or `globe`) and `hyper` (⌃⌥⇧⌘)
with a physical US letter, digit, space, tab, return, slash, minus, equal, comma or period.
Direct Globe bindings enable a keyboard event tap that handles only configured combinations.
They leave Globe alone when tapped. If another tool turns Globe into Hyper, use `hyper`.
Some combinations are reserved by macOS. Check Settings after Sync for conflicts.
Set `searchKey` to an empty string for menu-only access. Custom choices override the default.

**App shortcuts.** Keys are app bundle identifiers, values are shortcuts. **Set Shortcut…** in
Search writes them here. An app has one: setting it also clears the key of an action for that app.

**Actions.** Give each a unique name. Aliases rank first. Web aliases take a query after a
space, such as `ddg swift`. Scripts must be trusted executables. They run with your permissions,
in your home folder by default, with literal arguments and a 30-second default timeout.
Output is discarded. Errors appear in Control. Apple Shortcuts run by name. Raycast extensions
need equivalent scripts, shortcuts or URLs.

**Folders and privacy.** Folder values list additional names to skip anywhere below that root.
The file list lives in `~/Library/Caches/ControlSearch/index.json`. Selection history in user
defaults holds up to 500 item identifiers, including paths. Queries and window titles are
discarded when the panel closes. The index, history and custom actions stay out of exports.

**Auto Quit.** Keys are app bundle identifiers, values are minutes away from the foreground.
Timers start when you leave an app. Returning cancels the timer, and waking or unpausing starts
a fresh grace period. By default an app with a managed window on any visible desk gets another
interval. Set `keepVisible` to false to allow quitting those apps too. Control requests a normal
quit once and respects save dialogs. Finder and Control are excluded. Avoid adding players,
recorders and apps running background work. Control cannot tell whether that work is active.

## Command line

The keys and the `control` command give the same commands to the running app.

```sh
control ls                           # the desks in use and their windows
control show 3                       # Option + 3
control focus app Ghostty            # a window of an app: its desk comes on screen, then the window gets focus
control focus title "~/code/my-app"   # the first window whose title contains this
control focus window 4211            # a window by number, from `control ls`
```

`make install` links it into `~/.local/bin`. A notification that brings you back to the terminal that sent it,
with [terminal-notifier](https://github.com/julienXX/terminal-notifier):

```sh
terminal-notifier -message "Build done" -execute "$HOME/.local/bin/control focus title '${PWD##*/}'"
```

Every command, the output formats, exit statuses and the socket other programs can talk to directly:
[COMMANDS.md](COMMANDS.md).

## Install

Needs macOS 14+ and Xcode or the Command Line Tools.

```sh
make install
```

This builds Control.app, quits the running copy, copies the new one to `/Applications`, links the
`control` command into `~/.local/bin` and opens the app.

With [mise](https://mise.jdx.dev), run `mise trust` once, then `mise run install`. `mise tasks` lists the others.

Allow the **Accessibility** permission when asked, then open Control again. It starts at login from then on.

Each rebuild needs the permission again, unless you make a signing certificate once
(Keychain Access → Certificate Assistant → Create a Certificate…, name it `Control Signing`, type **Code Signing**).
The build uses it when it finds it. To use a certificate with another name:

```sh
SIGN_IDENTITY="Your Certificate Name" make install
```

To quit: menu bar → the power button. Hidden windows come back on screen first.

## Settings

Menu bar → the gear opens the settings window. What it shows is kept in `~/.config/control/config.json`:

```json
{
  "centerPointer" : true,
  "log" : false,
  "logFolder" : "~/Library/Logs/Control",
  "pointerPosition" : "top"
}
```

- `centerPointer`: the pointer follows the focus (see above). Off, Control never moves the pointer.
- `pointerPosition` selects `"top"` (the default, 16 points below the top edge) or `"center"` for focused windows.
- `log`, `logFolder`: the debug log, below.

The file is the source of truth. Control reads it when it starts. After changing it by hand, click
**Sync settings** in the window (or restart Control) to use what it says. A file that cannot be read
changes nothing, and is never overwritten: the window says what is wrong with it.

The layout and the built-in desk keys are set in code. Edit `Sources/Control/Settings.swift` and rebuild:

```swift
let gap: CGFloat = 8
let resizeStep: CGFloat = 0.05
let deskKeys = "1234567890ABCDEGIMNOPQRSTUVWXYZ".map(String.init)
let monitorDeskKeys = "098765432".map(String.init)
```

## Debug log

When windows end up in the wrong place, the debug log says how they got there. It is off until you
switch it on in the settings window. Then Control writes one line for each thing that happens:

- what macOS reports: sleep and wake, lock and unlock, monitors, apps and windows opening and closing,
- what Control does about it: which desk a window joins and why, which windows it keeps or lets go,
- where each window is: the frame Control asked for and the one the window took.

**Written:** times, window numbers, process numbers, bundle identifiers (like `com.apple.Safari`), window
positions and sizes, monitors, desk keys, the names of Control's own commands.

**Never written:** window titles, app names, the text given to `control focus title` or `control focus app`,
any key you type, file paths.

The log stays on your Mac: `control.log` in the log folder, readable by you only, 4 megabytes at most
(older lines go away). Control sends nothing anywhere.

To report a bug, switch the log on, wait for the bug to happen again, then click **Export log…** in the
settings window, or run:

```sh
control export            # a zip on the Desktop
control export ~/Downloads
```

The zip holds the log, a picture of where every window is right now, a filtered `config.json` with pointer and logging toggles, and the versions
of Control and macOS. They are plain text files: open the zip and read them before you send it.
Each line of the log is one JSON object, so `grep` and `jq` work on it:

```sh
grep '"e":"adopt"' ~/Library/Logs/Control/control.log
```

## Tests

```sh
make test
```

The tests run Control against a pretend Mac (`Tests/ControlTests/FakeMac.swift`): monitors and windows are
plain values, so no real window moves and no permission is needed. They cover the layout, desks, keys,
mouse drags, monitors coming and going, full screen videos, the lock screen, restarts and the command line, and they play
long random sessions to look for a state that breaks the rules.

What only a real Mac can show is in [TESTING.md](TESTING.md): a short list to go through by hand.

## Known limits

- Option + letter no longer types special characters (like Option + E for é).
- Apps with a minimum size (Finder) can stick out of a small tile.
- Hidden windows are parked just past a bottom corner of a monitor, with one point left on screen. Control picks a corner with no other monitor behind it, but that one point can show.
- Option + the key of an empty desk on an extra monitor only moves the pointer there: there is no window to give the focus to.
- A window that changes its own size (the green button with Option, a double click on the title bar) keeps that size until the next change.
