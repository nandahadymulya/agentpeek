#!/bin/sh
# Usage: ./build.sh [version]
set -eu
cd "$(dirname "$0")"
if [ -e .git ] && ! git config core.hooksPath >/dev/null; then
  git config core.hooksPath .githooks
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for arch in arm64 x86_64; do
  swift build -c release --arch "$arch" --product AgentPeek -Xswiftc -Osize -Xlinker -dead_strip
  cp "$(swift build -c release --arch "$arch" --show-bin-path)/AgentPeek" "$tmp/$arch"
done

mkdir -p AgentPeek.app/Contents/MacOS AgentPeek.app/Contents/Resources
cp Info.plist AgentPeek.app/Contents/
cp assets/AppIcon.icns AgentPeek.app/Contents/Resources/
[ $# -eq 0 ] || plutil -replace CFBundleShortVersionString -string "$1" AgentPeek.app/Contents/Info.plist
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$tmp/AgentPeek"
strip -rSTx "$tmp/AgentPeek"
mv -f "$tmp/AgentPeek" AgentPeek.app/Contents/MacOS/AgentPeek
codesign --force --sign - AgentPeek.app
