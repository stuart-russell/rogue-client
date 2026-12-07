#!/usr/bin/env bash
# Builds the Linux release bundle and stages a distributable tarball.
#
#   ./tool/build_linux.sh
#
# Requires Flutter plus the usual Linux desktop build packages:
#   clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev
#   libx11-dev libxi-dev
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

version="$(grep -m1 '^version:' pubspec.yaml | cut -d' ' -f2)"
defines=("--dart-define=ROGUE_VERSION=${version}")
if [[ -n "${ROGUE_UPDATE_MANIFEST:-}" ]]; then
  defines+=("--dart-define=ROGUE_UPDATE_MANIFEST=${ROGUE_UPDATE_MANIFEST}")
fi
if [[ -n "${ROGUE_PORTALS:-}" ]]; then
  defines+=("--dart-define=ROGUE_PORTALS=${ROGUE_PORTALS}")
fi
if [[ -n "${ROGUE_DEFAULT_SERVER:-}" ]]; then
  defines+=("--dart-define=ROGUE_DEFAULT_SERVER=${ROGUE_DEFAULT_SERVER}")
fi

flutter build linux --release --no-tree-shake-icons "${defines[@]}"

stage="dist/rogue-client-linux-x86_64"
rm -rf "$stage"
mkdir -p "$stage"
cp -a build/linux/x64/release/bundle/. "$stage/"
mv "$stage/rogue" "$stage/rogue-client"
cp packaging/linux/rogue-client.desktop "$stage/"
cp packaging/linux/rogue-client.png "$stage/"
cp packaging/linux/README.txt "$stage/"
cp LICENSE "$stage/"
tar -C dist -czf dist/rogue-client-linux-x86_64.tar.gz rogue-client-linux-x86_64
sha256sum dist/rogue-client-linux-x86_64.tar.gz
