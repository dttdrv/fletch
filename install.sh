#!/bin/sh
# Installs or updates Fletch: curl -fsSL https://raw.githubusercontent.com/dttdrv/fletch/main/install.sh | sh
set -eu

main() {
  if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 15 ]; then
    echo "Fletch needs macOS 15 or newer." >&2
    exit 1
  fi

  folder=/Applications
  [ -w "$folder" ] || { folder="$HOME/Applications"; mkdir -p "$folder"; }
  app="$folder/Fletch.app"
  # another app has the same name
  if [ -e "$app" ] && [ "$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null)" != dev.fletch.app ]; then
    echo "$app is a different app. Move it away and run this again." >&2
    exit 1
  fi

  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  echo "Downloading Fletch..."
  curl -fsSL https://github.com/dttdrv/fletch/releases/latest/download/Fletch.zip -o "$work/Fletch.zip"
  ditto -xk "$work/Fletch.zip" "$work"
  codesign --verify --strict "$work/Fletch.app"

  # an app that is replaced while it runs disappears without a word. A signal, because macOS asks for permission before a script may tell an app to quit
  running="^$app/Contents/MacOS/Fletch"
  pkill -f "$running" || true
  tries=0
  while pgrep -qf "$running"; do
    tries=$((tries + 1))
    [ "$tries" -le 50 ] || { echo "Quit Fletch and run this again." >&2; exit 1; }
    sleep 0.2
  done
  mkdir "$work/old"
  [ ! -e "$app" ] || mv "$app" "$work/old/"
  mv "$work/Fletch.app" "$app" || { [ ! -e "$work/old/Fletch.app" ] || mv "$work/old/Fletch.app" "$app"; exit 1; }
  open "$app"
  echo "Done. Your new cursor is on. Open Fletch again whenever you want another one."
}

# in a function, so a download that breaks off runs nothing
main
