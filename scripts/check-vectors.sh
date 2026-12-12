#!/usr/bin/env bash
# Fails if a platform's copy of the spec test vectors has drifted from spec/test-vectors.
set -euo pipefail
cd "$(dirname "$0")/.."
status=0
for f in spec/test-vectors/*.json; do
  copy="ios/PocketQuestKit/Tests/PocketQuestKitTests/Vectors/$(basename "$f")"
  if ! cmp -s "$f" "$copy"; then
    echo "out of date: $copy (copy it from $f)"
    status=1
  fi
done
exit $status
