# DeviceBar

A macOS menu bar app for driving a connected iPhone (through `xcrun devicectl`) or Android phone
(through `adb`).

| Action | iPhone | Android |
|---|---|---|
| Pick the current device, copy its name, OS version and id (UDID / serial) | yes | yes |
| Screenshot (copy to clipboard and/or save to Downloads), shortcut ⌘S | yes | yes |
| Open the URL on the Mac clipboard on the device | Safari or Shortcuts | default app or Chrome |
| Send the Mac clipboard (text or image) to the device, or pull its clipboard back | yes | not yet |
| Type the Mac clipboard (plain ASCII text) into the focused field | no | yes |
| Simulate a GPS location, or clear it | yes | Android 12+ where the ROM lets adb mock location (not ColorOS 16); see the plan |

Android clipboard sync and non-ASCII typing need a helper on the phone; see
[docs/android-plan.md](docs/android-plan.md).

The app lives in the menu bar only (no Dock icon). "Open DeviceBar Window…" opens a window with
the same actions, editable coordinates and a log.

## Requirements

- macOS 15 or later
- iPhone: Xcode 16 or later installed (DeviceBar calls `xcrun devicectl`, which ships with Xcode;
  Command Line Tools alone are not enough). The iPhone is paired with this Mac with Developer Mode
  on (Settings › Privacy & Security › Developer Mode). Some actions, such as location and clipboard,
  need the iPhone unlocked.
- Android: `adb` from Android SDK platform-tools, either through Android Studio
  (`~/Library/Android/sdk/platform-tools/adb`) or `brew install --cask android-platform-tools`.
  DeviceBar also looks in `$ANDROID_HOME` / `$ANDROID_SDK_ROOT` when started from a shell. Without
  adb, the quick install asks whether to install it with Homebrew, and the menu shows **Install adb
  for Android Devices…** (runs the same brew command, or opens the download page when there is no
  Homebrew). DeviceBar does not bundle adb. On the
  phone, turn on USB debugging (Settings › About phone › tap Build number 7 times, then Developer
  options › USB debugging) and accept the "Allow USB debugging?" prompt. Emulators work too.
- Without Xcode only Android devices are listed, and without adb only iPhones.

## Install

### Quick install (one line)

```bash
curl -fsSL https://raw.githubusercontent.com/kiluss2/DeviceBar/main/scripts/install-release.sh | bash
```

Downloads the latest release (`DeviceBar.dmg`), installs `~/Applications/DeviceBar.app` and opens
it. When adb is missing and Homebrew is there, it asks whether to install adb for Android devices
(`DEVICEBAR_INSTALL_ADB=yes` or `no` answers without asking). Run the same line again to update. A file downloaded with `curl` is not marked as downloaded
from the internet, so macOS opens the app without the "Apple could not verify…" prompt.

Or download `DeviceBar.dmg` from the [Releases](https://github.com/kiluss2/DeviceBar/releases/latest)
page and install it by hand, see [Install from a .dmg](#install-from-a-dmg) below.

Remove:

```bash
curl -fsSL https://raw.githubusercontent.com/kiluss2/DeviceBar/main/scripts/uninstall.sh | bash
```

### Install from a .dmg

1. Download `DeviceBar.dmg` (or build one yourself, see below) and open it.
2. Drag **DeviceBar** onto **Applications**.
3. Open DeviceBar from Applications. A phone icon appears in the menu bar.

The app is signed ad hoc, not with an Apple Developer ID, so on a Mac other than the one that
built it macOS blocks the first launch ("Apple could not verify…"). To allow it, either:

- open **System Settings › Privacy & Security**, scroll down and click **Open Anyway**, or
- run this once in Terminal:

  ```bash
  xattr -dr com.apple.quarantine /Applications/DeviceBar.app
  ```

## Build from source

Clone the repo, then choose one:

```bash
./build.sh
```

Builds a release version and installs it to `~/Applications/DeviceBar.app`. Open it from there.

```bash
./make-dmg.sh
```

Builds `build/DeviceBar.dmg`, a drag-to-Applications installer you can share with others. To
publish it, attach it to a release; the quick install always takes the latest release's
`DeviceBar.dmg`:

```bash
gh release create v0.4 build/DeviceBar.dmg --title "DeviceBar 0.4" --notes "..."
```

Both scripts need Xcode (Swift 6 toolchain). For development you can also run `swift run`, and
`swift test` runs the unit tests.

## Development

- [docs/development.md](docs/development.md): how the code is organised, adding an action, testing
  (unit, fake adb, live devices, icon contact sheet), the release checklist.
- [docs/android-plan.md](docs/android-plan.md): Android status and the planned phone-side helper.
- [CHANGELOG.md](CHANGELOG.md): changes per version.

## Start at login

System Settings › General › Login Items › click **+** under "Open at Login" and choose
DeviceBar.

## Uninstall

Run the remove line above, or quit DeviceBar from its menu and delete `DeviceBar.app` from
Applications (or `~/Applications`).
