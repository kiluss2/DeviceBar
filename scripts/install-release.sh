#!/bin/bash
# Install or update DeviceBar from the latest GitHub release, in one line:
#   curl -fsSL https://raw.githubusercontent.com/kiluss2/DeviceBar/main/scripts/install-release.sh | bash
# Downloads DeviceBar.dmg, copies DeviceBar.app to ~/Applications (or replaces the copy already in
# /Applications) and opens it. A file downloaded by curl carries no quarantine flag, so macOS opens
# the app without the "cannot verify the developer" prompt.
# DEVICEBAR_DMG_URL overrides the download (for testing a local build: file:///path/DeviceBar.dmg).
# Android devices need adb: when it is missing and Homebrew is there, the script asks whether to run
# `brew install --cask android-platform-tools`. DEVICEBAR_INSTALL_ADB=yes|no answers without asking.
# DEVICEBAR_BREW overrides which brew runs (a path, or "none" to act as if there is no Homebrew).
# If the repository is private, curl fails and the script falls back to `gh release download`.
set -euo pipefail

REPO="kiluss2/DeviceBar"
URL="${DEVICEBAR_DMG_URL:-https://github.com/$REPO/releases/latest/download/DeviceBar.dmg}"
if [ -d /Applications/DeviceBar.app ]; then APP=/Applications/DeviceBar.app; else APP="$HOME/Applications/DeviceBar.app"; fi

WORK="$(mktemp -d)"
cleanup() {
  hdiutil detach -quiet "$WORK/mnt" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

echo "Downloading DeviceBar…"
if ! curl -fL --progress-bar "$URL" -o "$WORK/DeviceBar.dmg"; then
  if [ -z "${DEVICEBAR_DMG_URL:-}" ] && command -v gh >/dev/null; then
    echo "curl failed (private repository?), trying gh…"
    gh release download --repo "$REPO" --pattern DeviceBar.dmg --dir "$WORK" --clobber
  else
    exit 1
  fi
fi
mkdir "$WORK/mnt"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$WORK/mnt" "$WORK/DeviceBar.dmg"
[ -d "$WORK/mnt/DeviceBar.app" ] || { echo "DeviceBar.app is missing from the download" >&2; exit 1; }

# Quit a running copy before replacing it.
osascript -e 'quit app "DeviceBar"' >/dev/null 2>&1 || true
for _ in $(seq 50); do pgrep -x DeviceBar >/dev/null || break; sleep 0.1; done
pkill -x DeviceBar 2>/dev/null || true

mkdir -p "$(dirname "$APP")"
rm -rf "$APP"
ditto "$WORK/mnt/DeviceBar.app" "$APP"

# Same places the app looks for adb (a Finder-launched app has no shell PATH).
find_adb() {
  local candidate
  for candidate in "${ANDROID_HOME:-/nonexistent}/platform-tools/adb" "${ANDROID_SDK_ROOT:-/nonexistent}/platform-tools/adb" \
    "$HOME/Library/Android/sdk/platform-tools/adb" /opt/homebrew/bin/adb /usr/local/bin/adb; do
    [ -x "$candidate" ] && return 0
  done
  return 1
}
find_brew() {
  command -v brew 2>/dev/null && return 0
  local candidate
  for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [ -x "$candidate" ] && { echo "$candidate"; return 0; }
  done
  return 1
}
ADB_NOTE="Android: adb found."
if ! find_adb; then
  BREW="${DEVICEBAR_BREW:-$(find_brew || true)}"
  [ "$BREW" = none ] && BREW=""
  ANSWER="${DEVICEBAR_INSTALL_ADB:-}"
  # Under `curl … | bash` stdin is the script itself, so ask on the terminal.
  if [ -z "$ANSWER" ] && [ -n "$BREW" ] && (exec </dev/tty) 2>/dev/null; then
    printf "Android devices need adb. Install it now with Homebrew (brew install --cask android-platform-tools)? [y/N] " >/dev/tty
    read -r ANSWER </dev/tty || ANSWER=""
  fi
  case "$ANSWER" in
    [yY]*)
      if [ -z "$BREW" ]; then
        ADB_NOTE="Android: Homebrew not found; install adb from https://developer.android.com/tools/releases/platform-tools"
      elif "$BREW" install --cask android-platform-tools; then
        ADB_NOTE="Android: adb installed."
      else
        ADB_NOTE="Android: installing adb failed; DeviceBar's menu has Install adb… to retry."
      fi
      ;;
    *) ADB_NOTE="Android: adb not installed; DeviceBar's menu has Install adb… when you need it." ;;
  esac
fi

open "$APP"
VERSION="$(defaults read "$APP/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo "?")"
echo "DeviceBar $VERSION installed at $APP."
echo "iPhone: needs Xcode (xcrun devicectl), the iPhone paired with this Mac and Developer Mode on."
echo "$ADB_NOTE Turn on USB debugging on the phone."
