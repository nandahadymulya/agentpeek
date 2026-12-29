#!/bin/sh
# Installs, updates or repairs AgentPeek.
set -eu

main() {
  url=https://github.com/nandahadymulya/agentpeek/releases/latest/download
  [ "$(uname)" = Darwin ] || fail "AgentPeek only runs on macOS."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] || fail "AgentPeek needs macOS 26 or later."

  app=$(installed_app)
  if [ -z "$app" ]; then
    dir=/Applications
    [ -w "$dir" ] || { dir=$HOME/Applications; mkdir -p "$dir"; }
    app=$dir/AgentPeek.app
  fi

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT

  echo "Downloading AgentPeek..."
  cd "$tmp"
  curl -fsSLO "$url/AgentPeek.zip"
  curl -fsSLO "$url/AgentPeek.zip.sha256"
  shasum -a 256 -c AgentPeek.zip.sha256 >/dev/null || fail "The download is damaged. Please try again."
  ditto -xk AgentPeek.zip .
  codesign --verify --strict AgentPeek.app || fail "The app is damaged. Please try again."

  pkill -x AgentPeek || true
  for _ in 1 2 3 4 5; do pgrep -x AgentPeek >/dev/null || break; sleep 1; done
  [ ! -e "$app" ] || mv "$app" "$tmp/old.app"
  mv AgentPeek.app "$app"
  open "$app"
  echo "AgentPeek is in $(dirname "$app") and runs in your menu bar."
}

installed_app() {
  {
    ps -axo comm= | sed -n 's#/Contents/MacOS/AgentPeek$##p'
    printf '%s\n' /Applications/AgentPeek.app "$HOME/Applications/AgentPeek.app"
    mdfind "kMDItemCFBundleIdentifier == 'local.agentpeek.app'" 2>/dev/null || true
  } | while IFS= read -r found; do
    if [ -d "$found" ] && [ -w "$(dirname "$found")" ]; then
      echo "$found"
      break
    fi
  done
}

fail() {
  echo "$1" >&2
  exit 1
}

main
