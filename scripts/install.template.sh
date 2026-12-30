#!/bin/bash
# Installs Parrot, or updates it. Your dictations are kept.
set -euo pipefail
main() {
  local from="${PARROT_FROM:-https://github.com/@REPO@/releases/latest/download}" dir="${PARROT_DIR:-/Applications}" sum="@SUM@"
  fail() { echo "Parrot was not installed: $1" >&2; exit 1; }
  [[ $(uname -s) == Darwin && $(sysctl -n hw.optional.arm64 2>/dev/null) == 1 ]] || fail "it needs a Mac with Apple silicon"
  [[ $(sw_vers -productVersion | cut -d. -f1) -ge 14 ]] || fail "it needs macOS 14 or later"
  [[ -w $dir ]] || { dir="$HOME/Applications"; mkdir -p "$dir"; }
  local app="$dir/Parrot.app"
  # Never replace an app that is not this one.
  if [[ -e $app || -L $app ]]; then
    [[ $(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null) == dev.parrot.dictation ]] || fail "$app is a different app, so move or rename it first"
  fi

  # On any exit, put the old app back if the new one is not in place, then clean up.
  tmp=$(mktemp -d) next="" target="$app"
  trap '[[ -z $next || -e $target || ! -e $next/old.app ]] || mv "$next/old.app" "$target" || { echo "Your old Parrot is in $next" >&2; next=""; }; rm -rf "$tmp" ${next:+"$next"}' EXIT
  trap 'exit 1' INT TERM HUP
  echo "Downloading Parrot"
  curl -fL --proto-redir =https --progress-bar "$from/Parrot.zip" -o "$tmp/Parrot.zip" || fail "the download did not finish"
  [[ $(shasum -a 256 "$tmp/Parrot.zip" | cut -d' ' -f1) == "$sum" ]] || fail "the download does not match, so try again"
  ditto -xk "$tmp/Parrot.zip" "$tmp/new"
  codesign --verify --deep --strict "$tmp/new/Parrot.app" || fail "the app is damaged"

  # Copy the new app beside the old one first, so a full disk cannot leave you with none.
  next=$(mktemp -d "$dir/.parrot.XXXXXX")
  ditto "$tmp/new/Parrot.app" "$next/Parrot.app" || fail "it could not be copied to $dir"
  # Quit only the copy being replaced.
  pkill -f "^$app/Contents/MacOS/Parrot" 2>/dev/null && sleep 1 || true
  [[ ! -e $app ]] || mv "$app" "$next/old.app" || fail "the old version could not be moved"
  mv "$next/Parrot.app" "$app" || fail "the new version could not be moved into place"
  echo "Installed $app"
  [[ -n "${PARROT_QUIET:-}" ]] || open "$app"
}
main
