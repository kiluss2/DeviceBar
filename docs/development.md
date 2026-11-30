# Developing DeviceBar

How the app is put together, how to add to it, test it and ship it, and the traps already hit.
User-facing docs are in the [README](../README.md); Android work still to do is in
[android-plan.md](android-plan.md); what each version changed is in the
[CHANGELOG](../CHANGELOG.md).

## Overview

- SwiftPM package, Swift 6, macOS 15+, no dependencies. `swift build`, `swift test`, `swift run`.
- One executable target `DeviceBar` (`Sources/DeviceBar`) and one test target `DeviceBarTests`
  (`Tests/DeviceBarTests`, Swift Testing).
- The app is a `MenuBarExtra` (window style panel) plus an optional `Window` with the same actions
  and a log. `LSUIElement` is set by the build scripts, so there is no Dock icon.
- It never talks to devices itself: every action runs one command-line tool and reads its output.
  - iPhone: `xcrun devicectl` (ships with Xcode).
  - Android: `adb` (Android SDK platform-tools), found on disk, never bundled.

## Source map

| File | Role |
|---|---|
| `DeviceBarApp.swift` | `@main`: the menu bar extra (label `MenuBarLabel`, panel `MenuContent`) and the `Window` (`MainWindow`) |
| `DeviceStore.swift` | `@MainActor @Observable` state and every action: device list, selection, settings (UserDefaults), log, busy flag, menu bar icon state |
| `Device.swift` | One device: `id` (UDID or adb serial), name, OS version, `Status`, `Platform` (`.iOS` / `.android`), `isEmulator`, `sdkLevel` |
| `DeviceCtl.swift` | iPhone: `xcrun devicectl` wrapper and its device-list JSON parser |
| `Adb.swift` | Android: locating adb, `adb devices -l` and device-info parsing, and every adb command, built as plain strings so tests can check them |
| `Homebrew.swift` | Locating brew and running `brew install --cask android-platform-tools` |
| `ProcessRunner.swift` | Runs one child process; stdout/stderr go to temp files (not pipes) so multi-MB screenshots cannot block |
| `CommandError.swift` | The one error type; its message is what the log and the panel's status line show |
| `MenuContent.swift` | The menu bar panel. `row` keeps the panel open (settings), `commandRow` closes it first (one-shot commands) |
| `MainWindow.swift` | The window: same actions, editable coordinates, the log |
| `MenuBarLabel.swift`, `MenuBarIcon.swift`, `MenuBarIconState.swift`, `IconActivity.swift` | The menu bar icon and its animations (below) |
| `MenuRowButtonStyle.swift`, `MenuRowLabel.swift`, `MenuCheckToggleStyle.swift` | Menu-like rows for the panel |
| `LogEntry.swift` | One log line |
| `tools/make-icon.swift` | Regenerates `Resources/AppIcon.icns` (`swift tools/make-icon.swift`) |

## How an action runs

1. A row in `MenuContent` or a button in `MainWindow` calls a `DeviceStore` method.
2. The method calls `perform(name, icon:) { device in … }`. `perform`:
   - refuses when another action is running (`busyAction`), or when no device is selected;
   - sets `busyAction` (the panel shows "Running: …" and the window disables its controls);
   - starts the icon animation for `icon` (an `IconActivity`);
   - runs the closure on the selected `Device`, which switches on `device.platform` and calls
     `DeviceCtl` or `Adb`;
   - logs the returned string and shows the tick, or logs `"<name> failed: <message>"`, shows the
     cross and beeps.
3. Actions that do not need a device (`installAdb`, `refreshDevicesFromMenu`) drive `busyAction`
   and `showIcon` themselves.

Device list: `startAutoRefresh` (started by `MenuBarLabel.task`) calls `refreshDevices(quiet:)`
every 30 s, or every 3 s while a phone waits on the "Allow USB debugging?" prompt
(`autoRefreshInterval`). `refreshDevices` reads the iPhone and Android lists in parallel; one
failing (no Xcode, no adb) does not hide the other. adb is looked up again on each refresh, so
installing it needs no restart.

## The menu bar icon

- `MenuBarIconState`: `.idle`, `.busy(IconActivity)`, `.success`, `.failure`, plus the frame
  counts (12 fps; a busy loop is 12 frames; the tick and the cross draw, then hold, then go idle).
- `IconActivity` groups commands by what they do, so commands share an animation:

  | Activity | Animation | Used by |
  |---|---|---|
  | `.capture` | flash, then a lens iris | screenshot |
  | `.send` | arrow sliding down into the phone | send clipboard, open link, type text |
  | `.receive` | arrow sliding up out of the phone | get clipboard |
  | `.location` | pin hopping, ring spreading | simulate / clear location |
  | `.working` | spinner | Refresh Devices (menu only, not the silent auto refresh), install adb |

- `MenuBarIcon` draws every frame once (template `NSImage`s, cached in static lets). Each frame
  keeps the phone outline and draws inside its screen, clipped. Fades use black with alpha, since
  template images only keep alpha.
- `DeviceStore.showIcon` sets the state and runs a small `Task` clock that bumps `iconFrame`
  until a finished state reaches `endFrame`. `MenuBarLabel` turns state + frame into an image and
  passes Reduce Motion (still frame, tick drawn at once).
- To see every frame: `DEVICEBAR_ICON_SHEET=/tmp/sheet.png swift test --filter MenuBarIconTests`
  writes a contact sheet (one row per state). Check it after changing any drawing.

## Adding an action

1. `DeviceStore`: a method that calls `perform("<log name>", icon: <IconActivity>) { device in … }`
   and switches on `device.platform`. Unsupported platforms throw a `CommandError` that says so.
2. Commands: put the argument list or shell string in a `static func` on `DeviceCtl` / `Adb` and
   unit test it. For `adb shell`, quote every value with `Adb.quote` (adb joins its arguments into
   one command line for the phone's `sh`).
3. Icon: reuse an `IconActivity` when the action moves data the same way; a new case needs
   drawing in `MenuBarIcon.drawActivity` and a look at the contact sheet.
4. UI: a `commandRow` in `MenuContent` and a button in `MainWindow`, shown only for the platforms
   that support it (`store.selectedDevice?.platform`). Menu titles say what happens and on what
   ("Send Mac Clipboard to iPhone").
5. Docs: README feature table, CHANGELOG "Unreleased", and android-plan.md for Android work.

## Tool facts the code relies on

Checked by hand; recheck when a tool updates and something breaks.

`xcrun devicectl` (Xcode 16+):

- `list devices --quiet --json-output -` prints the JSON on stdout; devices are under
  `result.devices`, with `hardwareProperties.udid` / `.reality` (`simulated` is skipped),
  `deviceProperties.name` / `.osVersionNumber` / `.bootState`, `connectionProperties.tunnelState`.
- `device capture screenshot --device <udid> --destination <file.png>`.
- `device process launch --device <udid> --payload-url <url> <bundle id>` opens a URL in that app.
- `device pasteboard copy --type public.utf8-plain-text|public.png` reads stdin;
  `device pasteboard paste [--type public.png]` writes raw data to stdout;
  `device pasteboard info` lists the item types.
- `device simulate location coordinate --latitude … --longitude …` and `… location clear`.
  Location and clipboard need the iPhone unlocked.

`adb` (platform-tools 37):

- `adb devices -l`: one line per device, `<serial> <state> key:value…`. States seen: `device`,
  `unauthorized` (waiting on the phone's prompt), `offline`, `no permissions`. The first call
  starts the adb server daemon, which keeps running, and creates `~/.android/adbkey`.
- Info in one call: `getprop ro.build.version.release; getprop ro.build.version.sdk; settings get
  global device_name` (prints `null` when unset). Emulators: `adb -s emulator-5554 emu avd name`.
- Screenshot: `adb exec-out screencap -p` (not `shell`, which may mangle binary on old phones).
- `am start` exits 1 and prints `Error: Activity not started…` when nothing handles the intent;
  `cmd` and `appops` print a Java stack trace whose last line is useless, so `Adb.errorLine` picks
  the `java.…Exception: …` line first.
- `input text` types ASCII only and cannot type spaces; `Adb.typeTextCommand` splits on spaces,
  tabs and new lines and sends key events 62, 61, 66.
- Mock location (Android 12+): `appops set 2000 android:mock_location allow`, then for `gps` and
  `network`: `cmd location providers add-test-provider`, `set-test-provider-enabled … true`,
  `set-test-provider-location … --location <lat>,<lng>`. ColorOS 16 refuses the `appops` step
  (details in android-plan.md).

Mac side:

- An app started from Finder gets a bare PATH, so tools are found by absolute path:
  `/usr/bin/xcrun`; adb in `$ANDROID_HOME` / `$ANDROID_SDK_ROOT`,
  `~/Library/Android/sdk/platform-tools`, `/opt/homebrew/bin`, `/usr/local/bin`; brew in
  `/opt/homebrew/bin` or `/usr/local/bin` (run with its own PATH, see `Homebrew.environment`).
- Bundle id `local.sonmacmini.DeviceBar` (set in `build.sh` and `make-dmg.sh`). Changing it drops
  everyone's saved settings (selected device, screenshot ticks, coordinates).

## Testing

| Command | What it covers |
|---|---|
| `swift test` | Parsing (`adb devices -l`, device info, errors), command strings, quoting, adb/brew lookup, icon frames; a shell-script fake `adb` and fake `brew` exercise the real process plumbing. Nothing touches a device or installs anything |
| `DEVICEBAR_LIVE=1 swift test --filter LiveDeviceTests` | Reads the real device lists (devicectl, and adb if installed) |
| `DEVICEBAR_LIVE=1 DEVICEBAR_ANDROID_SERIAL=<serial> swift test --filter setsAndClearsLocation` | Sets then clears a mock location on that phone |
| `DEVICEBAR_ICON_SHEET=<file.png> swift test --filter MenuBarIconTests` | Writes the icon contact sheet |

What tests cannot cover, check by hand after `./build.sh`:

- The panel and the icon in the real menu bar. A `MenuBarExtra` panel cannot be opened by
  AppleScript / System Events, so click it yourself.
- Actions on real devices: an iPhone (unlocked, Developer Mode) and an Android phone with USB
  debugging. Results per phone go in android-plan.md.

Testing `scripts/install-release.sh` without touching the installed brew or the real release:

```bash
./make-dmg.sh
export DEVICEBAR_DMG_URL="file://$PWD/build/DeviceBar.dmg"
DEVICEBAR_BREW=/path/to/fake-brew DEVICEBAR_INSTALL_ADB=yes bash scripts/install-release.sh
DEVICEBAR_BREW=none DEVICEBAR_INSTALL_ADB=yes bash scripts/install-release.sh   # no Homebrew
```

- Each run reinstalls `~/Applications/DeviceBar.app` from that dmg and reopens it.
- Removing brew from PATH is not enough to fake "no Homebrew": the script also looks in
  `/opt/homebrew/bin` and `/usr/local/bin` and will run the real brew. Use `DEVICEBAR_BREW`.
- The adb question is only asked when adb is missing, and it reads `/dev/tty`. `script(1)` sends
  ^D before piped input, so test the prompt with `expect`:

  ```bash
  /usr/bin/expect -c 'spawn bash -c {curl -fsSL file:///…/scripts/install-release.sh | bash}
    expect {[y/N]} { send "y\r" }
    expect eof'
  ```

## Build, install, release

- `./build.sh`: release build, installed to `~/Applications/DeviceBar.app` (replaces it; quit and
  reopen the running app).
- `./make-dmg.sh`: `build/DeviceBar.dmg` (drag-to-Applications installer).
- Both sign ad hoc (`codesign --sign -`). No Developer ID and no notarization, which is why a
  downloaded dmg needs "Open Anyway" and the curl install (no quarantine flag) does not.

Release checklist:

1. `git fetch` and compare with `origin/main` (its history has been rewritten before).
2. Bump `CFBundleShortVersionString` and `CFBundleVersion` in both `build.sh` and `make-dmg.sh`.
3. `swift test`, plus the live tests with devices plugged in; click through the menu once.
4. Move the CHANGELOG "Unreleased" items under the new version.
5. Commit and push `main` (see Repository rules).
6. `./make-dmg.sh`, then
   `gh release create vX.Y build/DeviceBar.dmg --target main --title "DeviceBar X.Y" --notes "…"`.
   The quick install always takes the latest release's `DeviceBar.dmg`, so the asset name must stay
   `DeviceBar.dmg`.
7. Check the one-liner from the README installs the new version
   (`defaults read ~/Applications/DeviceBar.app/Contents/Info.plist CFBundleShortVersionString`).
8. Delete `build/DeviceBar.dmg`.

## Repository rules

- The repository is public. No personal names, device serials, UDIDs or local paths in code, tests,
  fixtures or docs (fixtures use made-up serials like `R5CT1234ABC`).
- Commits use the GitHub noreply identity `kiluss2 <69423922+kiluss2@users.noreply.github.com>`
  (the repo has no local git identity, so set it with `GIT_AUTHOR_*` / `GIT_COMMITTER_*`).
- English for code, commits and docs.
