# Changelog

Each version is a GitHub release with `DeviceBar.dmg` attached.

## Unreleased

- Developer guide (`docs/development.md`), this changelog and agent notes (`CLAUDE.md`).

## 0.4 (2026-11-30)

- Android phones and emulators through adb, nothing installed on the phone: copy name, Android
  version and serial; screenshot; open the clipboard link in the default app or Chrome; type the
  clipboard's plain ASCII text into the focused field; simulate / clear location on Android 12+
  where the ROM allows it (not ColorOS 16).
- A phone waiting on "Allow USB debugging?" is re-checked every 3 s instead of 30 s.
- Without adb, the menu shows "Install adb for Android Devices…" (Homebrew, or the download page)
  and the quick install asks whether to install it (`DEVICEBAR_INSTALL_ADB=yes|no`).
- The menu bar icon animates the running command, then draws a tick or a cross; Reduce Motion
  shows still frames.
- Without Xcode only Android devices are listed, without adb only iPhones.
- Unit tests (`swift test`), opt-in live device tests.

## 0.3 (2026-11-13)

- The menu bar panel stays open for settings (device picker, Refresh Devices, screenshot options)
  and closes after one-shot commands; Esc closes it.
- One-line quick install and uninstall scripts.

## 0.2 (2026-11-10)

- New app icon and a larger, clearer menu bar icon.

## 0.1 (2026-11-07)

- First release: pick a connected iPhone, copy its name / iOS / UDID, screenshot to the clipboard
  and/or Downloads, open the Mac clipboard's link in Safari or Shortcuts, send or get the
  clipboard, simulate or clear a location. Ad hoc signed `.dmg` installer.
