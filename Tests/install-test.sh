#!/bin/sh
# shellcheck disable=SC2016
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin" "$tmp/release" "$tmp/new"
failed=0

fake() { printf '#!/bin/sh\n%s\n' "$2" > "$tmp/bin/$1"; chmod +x "$tmp/bin/$1"; }
fake open :
fake pkill :
fake pgrep 'exit 1'
fake mdfind '[ -z "${FOUND:-}" ] || echo "$FOUND"'
fake ps '[ -z "${RUNNING:-}" ] || echo "$RUNNING/Contents/MacOS/AgentPeek"'
fake mv 'if [ -n "${FULL:-}" ] && [ "$1" = AgentPeek.app ]; then mkdir -p "$2/Contents"; exit 1; fi
[ -z "${GONE:-}" ] || [ "${1##*/}" != old.app ] || exit 1
exec /bin/mv "$@"'
fake sw_vers 'echo "${MACOS:-26.0}"'

app=$tmp/new/AgentPeek.app
mkdir -p "$app/Contents/MacOS"
cp "$repo/Info.plist" "$app/Contents/"
cp /usr/bin/true "$app/Contents/MacOS/AgentPeek"
codesign --force --sign - "$app" 2>/dev/null
ditto -ck --keepParent "$app" "$tmp/release/AgentPeek.zip"
(cd "$tmp/release" && shasum -a 256 AgentPeek.zip > AgentPeek.zip.sha256)

old_copy() { mkdir -p "$1/Contents"; echo old > "$1/Contents/old"; }

new_mac() { mac=$tmp/mac; rm -rf "$mac"; mkdir -p "$mac/Applications" "$mac/home/Applications" "$mac/Tools"; }

install() {
  sed -e "s#^  url=https.*#  url=file://$tmp/release#" -e "s#=/Applications#=$mac/Applications#" \
    -e "s# /Applications/AgentPeek# $mac/Applications/AgentPeek#" "$repo/install.sh" > "$tmp/install.sh"
  HOME=$mac/home PATH=$tmp/bin:$PATH sh "$tmp/install.sh" >"$tmp/log" 2>&1
}

# check <name> <folder>
check() {
  copies=$(find "$mac" -name AgentPeek.app)
  if [ "$copies" = "$mac/$2/AgentPeek.app" ] && [ ! -e "$copies/Contents/old" ] && [ -x "$copies/Contents/MacOS/AgentPeek" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1"; echo "$copies"; cat "$tmp/log"; failed=1
  fi
}

new_mac; install; check "installs into Applications" Applications

new_mac; old_copy "$mac/Applications/AgentPeek.app"; install; check "repairs the copy in Applications" Applications

new_mac; old_copy "$mac/home/Applications/AgentPeek.app"; install; check "repairs the copy in the home folder" home/Applications

new_mac; old_copy "$mac/Tools/AgentPeek.app"; RUNNING=$mac/Tools/AgentPeek.app; export RUNNING; install; unset RUNNING
check "repairs the copy that runs now" Tools

new_mac; old_copy "$mac/Tools/AgentPeek.app"; FOUND=$mac/Tools/AgentPeek.app; export FOUND; install; unset FOUND
check "repairs a copy that Spotlight knows" Tools

refuses() {
  if install; then echo "FAIL $1: did not stop"; failed=1
  elif [ -e "$mac/Applications/AgentPeek.app/Contents/old" ]; then echo "ok   $1"
  else echo "FAIL $1: the old copy is gone"; failed=1; fi
}

new_mac; old_copy "$mac/Applications/AgentPeek.app"; MACOS=15.6; export MACOS; refuses "stops on macOS 15"; unset MACOS

new_mac; old_copy "$mac/Applications/AgentPeek.app"; FULL=1; export FULL; refuses "puts the old copy back when the last move fails"

GONE=1; export GONE
if install; then echo "FAIL keeps the old copy when it cannot go back: did not stop"; failed=1; fi
kept=$(sed -n 's/.*Your old AgentPeek is in \(.*\)\.$/\1/p' "$tmp/log")
if [ -n "$kept" ] && [ -e "$kept/Contents/old" ]; then
  echo "ok   keeps the old copy when it cannot go back"
  rm -rf "$(dirname "$kept")"
else echo "FAIL keeps the old copy when it cannot go back"; cat "$tmp/log"; failed=1; fi
unset FULL GONE

echo damaged >> "$tmp/release/AgentPeek.zip"
new_mac; old_copy "$mac/Applications/AgentPeek.app"; refuses "stops when the download is damaged"

exit $failed
