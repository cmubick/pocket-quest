#!/usr/bin/env bash
# Runs the app's Vision cut-out + sprite builder on photos and writes sprite strips as PNGs.
# Usage (from anywhere, on a Mac): ios/Tools/sprite-preview.sh out-dir photo1.jpg [photo2.jpg ...]
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
# Compile everything as one module, so drop the app files' `import PocketQuestKit`.
for f in "$here/PocketQuest/CharacterFinder.swift" "$here/PocketQuest/Pixels+CoreGraphics.swift"; do
  sed '/^import PocketQuestKit$/d' "$f" > "$tmp/$(basename "$f")"
done
swiftc -O -parse-as-library -o "$tmp/sprite-preview" \
  "$here/Tools/sprite-preview.swift" "$tmp"/*.swift "$here"/PocketQuestKit/Sources/PocketQuestKit/*.swift
"$tmp/sprite-preview" "$@"
