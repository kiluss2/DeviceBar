# Android support plan

DeviceBar drives Android phones and emulators through `adb` (Android SDK platform-tools). This file
tracks what works with adb alone and what needs something on the phone, to build later.

## Done in 0.4 (adb only, nothing installed on the phone)

| Action | adb command | Notes |
|---|---|---|
| Install adb | `brew install --cask android-platform-tools` | Offered by the quick install (asks on the terminal) and by the menu row shown while adb is missing; no Homebrew → the platform-tools download page. adb is not bundled: Google ships the binary under the Android SDK license |
| List devices | `adb devices -l`, then per phone `getprop ro.build.version.release`, `getprop ro.build.version.sdk`, `settings get global device_name` | Emulators show their AVD name (`adb emu avd name`). A phone waiting for the USB debugging prompt shows as "allow USB debugging on the phone" |
| Copy name, Android version and serial | none | Same as the iPhone row |
| Screenshot | `adb exec-out screencap -p` | `exec-out`, not `shell`, so the PNG bytes come back untouched |
| Open the Mac clipboard's link | `am start -a android.intent.action.VIEW -d <url> [-p com.android.chrome]` | Default app, or Chrome. `am` exits 0 on failure, so DeviceBar reads its `Error:` line |
| Type the Mac clipboard into the focused field | `input text` per word, `input keyevent 62/61/66` for space, tab, new line | Plain ASCII only: `input text` cannot type accents, emoji or other scripts. Not a clipboard sync |
| Simulate / clear location | `appops set 2000 android:mock_location allow`, then for `gps` and `network`: `cmd location providers add-test-provider`, `set-test-provider-enabled … true`, `set-test-provider-location … --location <lat>,<lng>`. Clear: `remove-test-provider`, then `appops set 2000 android:mock_location default` | Android 12+ (`cmd location providers`). Older phones answer "Unknown command" and DeviceBar says it needs Android 12 |

Source for the location commands: AOSP "GNSS time detection › Debug and test"
(https://source.android.com/docs/core/connect/time/gnss-time-detection) and the help text of
`LocationShellCommand.java` in `frameworks/base`.

### Checked on a real phone (OPPO Find X8 Ultra, ColorOS, Android 16, 2026-11-30)

| Action | Result |
|---|---|
| List devices | OK: "OPPO Find X8 Ultra · Android 16". The phone stays "allow USB debugging" until the next refresh, so DeviceBar refreshes every 3 s while a phone waits on that prompt |
| Screenshot | OK, 1440×3168 PNG |
| Open link | OK in the default app (Chrome) and with `-p com.android.chrome`; an unknown scheme gives `Error: Activity not started, unable to resolve Intent` (exit 1), shown in the log |
| Type text | OK: `hello DeviceBar it's&ok?` typed into Chrome's address bar with Gboard set to Vietnamese |
| Simulate location | **Blocked**: `appops set 2000 android:mock_location allow` fails with `SecurityException: uid 2000 does not have android.permission.MANAGE_APP_OPS_MODES`, although `dumpsys package com.android.shell` lists that permission as granted. Older ColorOS / realme UI gate adb's permission changes behind Developer options › Disable permission monitoring (Xiaomi: USB debugging (Security settings)), but this phone has no such switch, and ColorOS 16 is reported to have dropped it ([Shizuku #231](https://github.com/thedjchi/Shizuku/issues/231): Find X9 Pro, `CPH2791_16.0.10.600(EX01)`, no workaround known). The Shell package does not request ACCESS_MOCK_LOCATION, so Developer options › Select mock location app cannot pick it. So on this phone location needs the helper app in "Later" §3 |

### Not yet checked on a real phone

Unit tests cover parsing and the command strings, and a fake `adb` covers the process calls. These
still need a real Android phone (or an emulator) before calling them done:

1. Location on a phone that allows the app-op grant (Pixel, or OPPO with Disable permission
   monitoring on): whether apps using Google Play services' fused location follow the `gps` / `network`
   test providers, and whether `add-test-provider` on an existing test provider errors (DeviceBar
   ignores that error).
2. Location: the first Android version with `cmd location providers` (assumed 12 from the AOSP
   page; the code does not gate on it, it reads the error instead).
3. `am start` and `settings get global device_name` on Samsung and Xiaomi.
4. Wireless debugging (`adb pair` / `adb connect`): serials like `192.168.1.20:5555` parse, but
   DeviceBar has no pair/connect UI.

## Later: needs something on the phone

### 1. Clipboard both ways (Mac ↔ Android)

Since Android 10 only the focused app or the default keyboard may read the clipboard, and
`cmd clipboard` is not available to adb on current Android (an API 35 emulator answers "No shell
command implementation"). Options, best first:

- **Helper pushed and run as the shell user, no app install.** Push a small dex/jar to
  `/data/local/tmp` and start it with `app_process`; it runs as uid 2000 and can call the clipboard
  service directly. scrcpy syncs the clipboard this way. Cost: an Android build step (dex) in this
  repo, and a jar bundled in DeviceBar.app. Check first: which clipboard calls the shell uid may make
  on Android 13–16.
- **Helper app** such as Clipper: `am broadcast -a clipper.set -e text "…"` sets the clipboard;
  reading needs the app in the foreground on Android 10+. Cost: install an APK on each phone.

### 2. Typing non-ASCII text (Vietnamese, emoji)

`input text` is ASCII only. Either set the clipboard with the helper above and send
`input keyevent 279` (KEYCODE_PASTE), or install an IME such as ADBKeyBoard and send
`am broadcast -a ADB_INPUT_B64 --es msg <base64>`; the IME must be picked as the keyboard.
The clipboard helper is the better path since it also covers section 1.

### 3. Location where adb may not mock it (Android 11 and older, ColorOS 16, other locked ROMs)

- Emulator, any version: `adb emu geo fix <longitude> <latitude>` (longitude first), no install.
  Cheap to add.
- Real phone: a small helper app that requests ACCESS_MOCK_LOCATION, chosen once by hand under
  Developer options › Select mock location app (the Settings app grants the app op, so a ROM that
  blocks adb's `appops set` does not matter), then driven by
  `am broadcast -a <helper>.SET_LOCATION --ed lat … --ed lng …` and a CLEAR action. It needs a
  foreground service to keep the test provider alive. This is now the priority item: the first real
  phone tried (OPPO Find X8 Ultra, ColorOS 16) blocks the adb-only path.

## Not planned

- Open in Shortcuts: iOS only; Android has no system equivalent.
