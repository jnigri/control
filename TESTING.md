# Checking by hand

`make test` covers Control's own logic against a pretend Mac. This list covers what only a real Mac
can show: that macOS and real apps behave the way the pretend Mac assumes. Go through it after a
change to `Events.swift` or `Accessibility.swift`, after a macOS update, or the first time you plug in a monitor.

Start with `make install`, and three windows side by side on a desk.

## Full screen videos

The tests assume two things: a full screen window says so (the Accessibility attribute `AXFullScreen`),
and during the animation in and out it already, or still, says so.

- [ ] Play a video in your browser and press the player's full screen button. The video fills the screen.
- [ ] Leave full screen. Every window is back in the tile it had.
- [ ] Same with the green button of a window.
- [ ] Same in each browser you use. They do it differently: some move the window to its own Space, some open a new window for the video, some just cover the screen.
- [ ] With a window in full screen, swipe to the desktop and back a few times (four fingers, or Control + arrows), then leave full screen. The layout is the same.
- [ ] During a full screen video, press Option + 2, then leave full screen. Desk 2 shows, and desk 1 still has its layout.

If the layout is lost, note which browser, and whether it was on the way in or the way out.

## Picking a window on another desk

The tests assume macOS tells Control when the focus moves, and that Control can take the focus
itself when it shows an empty desk.

- [ ] Put an app's only window on desk 1, show desk 2. Command + Tab to the app: desk 1 shows, with the window.
- [ ] Same with a click on the app in the Dock.
- [ ] Show an empty desk, then click the Dock icon of the app you were just in. Its desk shows.
- [ ] With two windows of one app on desks 1 and 2, press Command + ` in one: the other's desk shows.
- [ ] With windows of one app on desks 1 and 2, close the one on desk 2. Desk 2 stays.
- [ ] Quit an app whose only window is on the desk you are on. That desk stays.

## Pointer

The tests assume moving the pointer works and does not get in the way of the mouse.

- [ ] With the default **Top** selected, Command + Tab to another app. The pointer lands near the top edge, centered horizontally, and moves freely right after.
- [ ] Select **Center** in Settings → Pointer. Switch apps again. The pointer lands in the middle of the window.
- [ ] Turn pointer movement off. The position selector is disabled and switching apps leaves the pointer alone. Turn it back on and check that **Center** is still selected.
- [ ] Click a window of another app. The pointer stays where you clicked.
- [ ] Option + L to a window of another app. The pointer follows.
- [ ] Option + L to another window of the same app (two terminal windows). The pointer follows.
- [ ] Show an empty desk. The pointer goes to the middle of the screen.
- [ ] With the pointer in the left one of two tiles, show a desk with one window. The pointer goes to the selected position in that window.
- [ ] Option + Shift + Enter (Return), twice. The window fills the desk, then returns to its tile. The pointer follows both times.
- [ ] With Rex focused, Command + Shift + Enter zooms a pane inside Rex. Option + Shift + Enter zooms the whole Rex window in Control. Option + Shift + F leaves the tiles alone.
- [ ] With a tile zoomed, Command + Tab to another tiled app on the same desk. Both tiles are visible again.
- [ ] Click another app in the Dock. The pointer jumps to its window.
- [ ] Close a window. The pointer stays where it was.

## Mouse

The tests assume apps report moves and resizes of their windows while the mouse button is down.

- [ ] Drag the edge between two tiles and let go. The neighbor takes the new size.
- [ ] While dragging, the window follows the pointer: nothing pulls it back before you let go.
- [ ] Drag a window by its title bar onto another tile. They trade places.
- [ ] Drag a window a little and drop it on its own tile. It snaps back.
- [ ] Select text with the mouse while another app opens a window. Nothing trades places.
- [ ] Try the first three with a terminal, which only takes sizes that fit whole lines of text.

## Lock and sleep

- [ ] Lock the screen (Control + Command + Q), wait ten seconds, unlock. Nothing moved, on any desk.
- [ ] Let the display sleep, wake it. Same.
- [ ] Sleep the Mac, wake it. Same.
- [ ] After any of these, the log has no `repark` line every time something happens: hidden windows stay in the corner where macOS put them.

## Layouts

- [ ] The clock button at the bottom of the panel turns it to "Go back to". The arrow at the top turns it back to the desks. The panel opens on the desks each time.
- [ ] Right after a reboot, "Go back to" says what it will hold.
- [ ] Wait 5 seconds, send a window to another desk. The panel lists the layout before, with the time and how many windows and desks it had.
- [ ] Send three windows away within a second or two. Only the layout before the first one is listed.
- [ ] Switching desks lists nothing.
- [ ] Pick the layout: every window goes back to its desk and its place, and the desk on screen stays.
- [ ] The panel now lists "before going back to …" first. Pick it: the windows go back to where you had sent them.
- [ ] Close a window, open another, then go back to an older layout. The closed one is left out, the new one stays on its desk.
- [ ] Quit Control and open it again. The list is still there.

## A second monitor

- [ ] Plug it in. The menu bar shows a second, empty map. No hidden window shows up on the new monitor (look along its edges: one point at most).
- [ ] Option + 0 gives the focus to a window on it. The main monitor keeps its desk.
- [ ] Option + Shift + 0 sends the focused window to it. Open another window. It joins the window you sent.
- [ ] With a window on desk 1, press Option + 1 from the other monitor. Focus returns to desk 1. Option + Shift + 0 and Option + Shift + 1 move it there and back.
- [ ] Option + Shift + H or L moves the focused window to it, and back.
- [ ] Drag a window to it. Drop one on a tile there: it splits that tile.
- [ ] Drag a dialog to it, then change desk on the main monitor. The dialog stays.
- [ ] Option + H or L moves the focus across monitors.
- [ ] With the focus on the main monitor, launch an app that last had its window on the other one. Its window tiles on the main monitor. Same the other way round.
- [ ] Send a window from one monitor to the other and back, with monitors of different sizes. It fills its tile each time: no gap on any side.
- [ ] Unplug it. Its windows are out of sight, and Option + 0 shows them on the main monitor.
- [ ] Plug it back. They are back on it, in the same layout.
- [ ] Plug in a third monitor. It shows desk 9. Unplug and plug both: each one gets its own desk back.
- [ ] With windows on both monitors, sleep the Mac and wake it. Both layouts are the same.
- [ ] Close the laptop lid with the monitor plugged in, then open it again. Nothing is lost.
- [ ] Play a full screen video on one monitor. With "Displays have separate Spaces" on (System Settings, Desktop & Dock), the other monitor keeps tiling. With it off, macOS blanks the other monitor; after the video both layouts are the same.
- [ ] Try the monitor on the left, on the right, and above or below (System Settings, Displays, Arrange). Each time, change desk and check that hidden windows stay hidden.

## Settings and the debug log

- [ ] Click the menu bar item. The panel ends with a gear and a power button. Each one lights up under the pointer.
- [ ] Press Option + Slash. The same panel opens, and the focused app keeps the focus. Press it again: it closes. Open it again and click another app: it closes.
- [ ] The power button quits Control, and hidden windows come back.
- [ ] The gear opens the settings window, in front of the other windows. It is not tiled.
- [ ] Tick "Write a debug log". `~/.config/control/config.json` says `"log" : true`, and `control.log` appears in the folder, starting with a `start` and a `snapshot` line.
- [ ] Choose another folder. The file says so, and a new `control.log` starts there.
- [ ] Set `"log": false` in the file by hand, then click "Sync settings". The box is no longer ticked, and the log stops growing.
- [ ] Set it back to `true`, quit Control and open it again. The log grows again.
- [ ] Break the file (remove a quote), click "Sync settings". The window says the file could not be read, and the file is as you left it.
- [ ] With the log on: open, move, resize, drag and close windows, change desk, lock, sleep and wake, plug a monitor. Each one gives a few lines, and a quiet Mac gives none.
- [ ] `grep` the log for the title of a window that was open all along. Nothing.
- [ ] "Export log…" and `control export`: a zip lands in the folder you chose and on the Desktop. Each holds `control.log`, `info.txt`, `snapshot.json` and `config.json`.

## Command line

- [ ] `control ls` lists the desks and their windows with titles, and `control windows` the same, tab-separated.
- [ ] `control focus app <an app on another desk>`. That desk shows, and the window has the focus: typing goes to it.
- [ ] `control focus window <number>` for a window on another monitor. The desk on the main monitor stays.
- [ ] Run `sleep 5; control show 2` in a terminal and lock the screen right away. After unlocking, the terminal says the screen is locked, and nothing moved.
- [ ] Quit Control, then run `control ls`. It says Control is not running.

## Restart

- [ ] With windows on several desks, run `make install`. Every window is back on its desk.
- [ ] With a dialog on a desk you are not looking at, run `pkill -9 Control`, then open Control again. Every window can be reached, and the dialog shows when you go to its desk.
- [ ] Restart the Mac with "Reopen windows when logging back in". Each app lands on the desk its oldest window had.

## Launcher

Run the optional offscreen AppKit and live directory-event checks with
`CONTROL_PANEL_TEST=1 make test`. They use example rows and temporary folders. To include
the synthetic 50,000-item ranking benchmark in a release run with Command Line Tools, use

```sh
CONTROL_PANEL_TEST=1 CONTROL_BENCHMARK=1 swift test -c release \
  -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

With Xcode selected, omit the two `-Xswiftc` pairs. The benchmark measures ranking time,
excluding app discovery, icon loading, screen drawing and opening the result.

- [ ] Start on the default search shortcut while Raycast owns its usual shortcut. Open
  from the menu bar too. Escape or click outside. Check focus, desk and pointer stay put.
- [ ] Open search with prior selections in history. Only the search bar should appear.
  Type a query, press ⌘A and type a replacement. Clear the query during search and
  verify the bar stays in place and no results reappear.
- [ ] Add a folder with Settings → Folders. Check creation, rename, move and deletion while
  typing. Search in a second language with a composition window. Verify an inaccessible
  directory is reported and removal drops its results.
- [ ] Use `a ` and `f `, Return, Command + Return and Command + Shift + C. Check that
  typing followed immediately by arrows and Return chooses the intended result.
- [ ] Pick a specific window on a hidden desk. Return with Option + Tab. Repeat across
  monitors and with macOS full screen. Try Float from search on the original window.
- [ ] With the current launcher shortcut unchanged, assign a spare key to a test app.
  Check duplicate, reserved and unavailable shortcuts. Sync after each edit. Verify a
  failed registration keeps working bindings in place.
- [ ] Quit Raycast for the Globe test. Check direct Fn and remapped Hyper separately.
  Try an ordinary letter, Globe alone, brightness, arrows, sleep and lock. Search must
  clear on lock. No command should run twice.
- [ ] Run a harmless script and an Apple Shortcut by key and name. Try a failing script.
  Confirm the error is visible and tiling still works during a slow command.
- [ ] Type a calculation, copy its answer and paste it into a document. Type a web query,
  cancel and verify no browser opens. Repeat and press Return. Verify escaping of & and #.
- [ ] Pick one disposable test app. Configure a one-minute timer, leave the app, inspect
  Preview, then pause and resume. Try the app on another monitor, behind a hidden desk
  and with an unsaved document. Cancel the save prompt. Control must respect that choice.
- [ ] Follow the [Spotlight comparison](ROADMAP.md#release-check-against-spotlight) before
  switching the main shortcut. Record results locally, outside the repository.
- [ ] Search for a partial name shared by two apps. Launch one and repeat the query.
  Check it moves up and has a green dot. Quit it and check the dot disappears.
- [ ] Search for a disposable app with no unsaved work. Press ⌘K. A small window
  opens at the bottom right with the results still behind it. Only a running app should show
  Quit and Kill. Type `ki` to keep only Kill. Escape, or a click on the results,
  goes back with the query intact and ready to type in. Reopen actions
  and click Kill. Check that the selected instance closes and no other app does.
- [ ] Press ⌘K on an app, choose Set Shortcut… and press ⌃⌥ with a letter. Search shows it next to
  the app. Press it with the app closed, then with its window on a hidden desk. Record it again
  with ⌥3, ⌘Space and another app's shortcut: each is refused, by name, and does nothing else.
  Try an fn shortcut. Remove the shortcut and check that the keys reach the app in front again.
- [ ] With no searchKey override and ⌘Space free, verify it opens and closes Control.
  With Spotlight or Raycast using it, check the conflict window offers a working fallback.
  Check the menu-only case with both fallback keys taken. Verify the setup button is
  reachable in Settings and the magnifying glass still opens search.
- [ ] Open Keyboard Shortcuts or Raycast preferences from setup. Free ⌘Space, then return.
  Control should claim it, release the temporary shortcut and show the success screen.
  Repeat with Keep and verify the chosen backup persists after restart.
