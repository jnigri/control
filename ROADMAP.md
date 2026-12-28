# Control launcher roadmap

**First release: press a shortcut, type part of a local file, folder or app name, and open the
right result faster than with Spotlight.** Ship this on its own. Keep the existing desk keys,
Option + Slash panel and CLI working throughout.

All six milestones have code on the launcher branch. Checked tasks have implementation and
automated coverage or code review. Open tasks include hands-on verification, the comparison
with Spotlight and personal migration. See [setup](README.md#search), [design notes](LAUNCHER.md)
and [real Mac checks](TESTING.md#launcher).

| Milestone | Depends on | Estimated developer days |
| --- | --- | ---: |
| 1. Local search that beats Spotlight | — | 8–14 |
| 2. Windows and Control commands | 1 | 2–3 |
| 3. Fn/Globe shortcuts | 1 | 2–4 |
| 4. Scripts and Apple Shortcuts | 2, 3 | 2–3 |
| 5. Calculator and web searches | 1 | 2–3 |
| 6. Auto Quit | Independent | 2–3 |

Estimates include tests for one developer using the existing JSON settings. The first release
includes a local filename index. Later milestones can ship separately.

## 1. Local search that beats Spotlight

### Open an app or file from the keyboard

- [x] **1.1** Add a search panel and a configurable shortcut. Focus the input immediately.
  Support arrows, Return, Escape and click outside. Leave ⌘Space available to Raycast or
  Spotlight until the user assigns it to Control.
- [x] **1.2** List apps from system, shared and user Applications folders and files from
  one selected folder. Show icons and enough of the parent path to tell duplicates apart.
- [x] **1.3** Open files in their default apps and folders in Finder. For apps, focus an
  existing window on its desk or launch the app. Add Reveal in Finder and Copy Path.
- [ ] **1.4** Test with Raycast running alongside Control. Canceling search must leave
  the original window, desk and pointer unchanged.

### Keep the results complete and current

- [x] **1.5** Build a local index of names and paths in configured folders. Include nested
  files and folders. Skip hidden files, package contents, caches, build output and dependency
  trees by default. Allow exclusions per folder.
- [x] **1.6** Scan in the background. Show apps and partial matches during the first scan.
  Persist the index locally and load it on restart. Show inaccessible folders in Settings.
- [x] **1.7** Update results after create, rename, move and delete. Reconcile missed changes
  after sleep or restart. Drop removed search roots and recover from a corrupt index.
- [x] **1.8** Keep queries, paths and index data out of debug logs and exports. Replace
  the raw settings copy in the export with an allowlist and test the resulting zip.

### Make short queries useful

- [x] **1.9** Rank exact names and prefixes ahead of fuzzy matches. Match initials, accents,
  mixed case and path components. For example, `gc` should find Google Chrome and
  `control readme` should find this project's README among many copies.
- [x] **1.10** Use recent and frequent selections to break ties. Store this locally with a
  reset option. Keep exact matches ahead of learned preferences.
- [x] **1.11** Add `f ` for files and folders only and `a ` for apps only. Cancel stale
  searches and keep the selected result stable as matches arrive.

### Release check against Spotlight

- [ ] **1.12** Freeze 20 real queries and their intended targets before tuning. Use five app
  abbreviations, five filenames, five folders and five ambiguous or recently changed items.
  Use the same Mac, files and query strings for both launchers. Keep personal paths private.
- [ ] **1.13** Record first-place hits, top-five hits, misses and time to open each target.
  Alternate which launcher goes first. Measure three warm runs per query and compare medians.
- [ ] **1.14** Add synthetic versions of failures to the ranking tests. Run `make test` and
  verify typing, tiling and desk switching stay responsive during indexing.

**Ship when** Control wins more first-place hits than Spotlight, finds at least 18 of 20
targets in the top five and opens the intended targets faster by median time on shared hits.
If first-place hits tie, require fewer keystrokes as well as a faster median. Aim for warm
results within 100 ms of a keystroke at the 95th percentile. Record the index size with the
timings. These are acceptance targets, not measured results.

## 2. Windows and Control commands

- [x] **2.1** Add open windows with their titles, app icons and desk labels. Recheck that a
  window still exists before focusing it.
- [x] **2.2** Make Control actions searchable by name and alias. Show their current shortcuts.
  Apply window commands to the window that was focused before search opened.
- [ ] **2.3** Test two windows of the same app across desks and monitors. Return must reveal
  the chosen window, Option + Tab must go back after a desk switch, and stale rows must do nothing.

## 3. Fn/Globe shortcuts

- [x] **3.1** Support configurable modifier combinations, including ⌃⌥⇧⌘, for apps, paths,
  URLs and Control actions. Preserve all existing Option bindings.
- [x] **3.2** Support the physical Globe combinations used on the Mac. Handle Fn and remapped
  Hyper distinctly. Show registration conflicts and preserve working bindings on a failed sync.
- [ ] **3.3** With Raycast quit, verify each migrated shortcut fires once. Check bare letters,
  Globe alone, arrows, brightness keys and existing desk shortcuts still work.

## 4. Scripts and Apple Shortcuts

- [x] **4.1** Run named executables and Apple Shortcuts from search or a key. Pass arguments
  directly, set a working directory and timeout, and show errors without blocking tiling.
- [ ] **4.2** Migrate daily Raycast commands to local scripts, app links or Shortcuts.
  Track any remaining Raycast dependencies in the migration checklist.
- [x] **4.3** Test missing executables, timeouts, quoted arguments and nonzero exits.
  Verify search text cannot run as shell code and private arguments stay out of exports.

## 5. Calculator and web searches

- [x] **5.1** Evaluate basic arithmetic with decimals, parentheses and operator precedence.
  Return copies the result. Test invalid input and division by zero.
- [x] **5.2** Add named search URLs and an explicit prefix such as `g swift packages`.
  Encode the query and open the browser only on Return. Verify ordinary local searches
  never send text to a network service.

## 6. Auto Quit

- [x] **6.1** Add opt-in per-app timeouts, a pause switch and a preview of pending quits.
  Exclude Finder and Control. Allow keeping apps open while visible on any monitor.
- [x] **6.2** Start timing on deactivation. Cancel on reactivation, exit or rule removal.
  Suspend on lock or sleep and give apps a fresh grace period on return.
- [ ] **6.3** Recheck the running instance and foreground app at expiry. Request a normal
  quit once. Test save dialogs, canceled quits, process restarts and hidden desks.

## Migration checklist

The example [configuration](README.md#configure-the-launcher) covers every action type.
No personal bindings, search folders or Auto Quit rules are installed by a checkout.

- [x] Document configuration and shortcuts in [README.md](README.md) and add hands-on
  checks to [TESTING.md](TESTING.md) as each milestone ships.
- [ ] Move one shortcut or Auto Quit rule at a time. Disable its equivalent in Raycast.
- [ ] Complete a workday with Raycast quit. List any daily commands still requiring it here.
- [ ] Transfer ⌘Space once local search passes the comparison and daily workflows work.
  Verify the old launcher shortcut can be restored.
