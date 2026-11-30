# DeviceBar: notes for coding agents

macOS menu bar app (SwiftPM, Swift 6, macOS 15+) that drives iPhones through `xcrun devicectl` and
Android phones through `adb`.

Read before changing anything:

- [docs/development.md](docs/development.md): source map, how an action runs, the menu bar icon,
  adding an action, tool facts the code relies on, testing, release checklist, repository rules.
- [docs/android-plan.md](docs/android-plan.md): Android status per action, what was checked on
  which phone, and the planned helper work (clipboard, non-ASCII typing, location).
- [CHANGELOG.md](CHANGELOG.md): add every user-visible change under "Unreleased".

Rules:

- Public repository: no personal names, serials, UDIDs or local paths anywhere.
- Commit as `kiluss2 <69423922+kiluss2@users.noreply.github.com>`; no AI attribution lines.
- `git fetch` first; `origin/main` has been rewritten before.
- `swift test` must pass. Live tests (`DEVICEBAR_LIVE=1`) and anything that changes a real phone
  or installs software need the owner's go-ahead.
- `./build.sh` replaces `~/Applications/DeviceBar.app`; quit and reopen the running app.
- The menu bar panel cannot be opened by script: say what was not checked by eye.
