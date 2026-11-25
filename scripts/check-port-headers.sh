#!/usr/bin/env bash
# Every Swift file under RainbowSwift/Features must start with
#   // Port of <path>
# where <path> is a file that exists in the Rainbow RN repo (../rainbow).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RAINBOW="${RAINBOW_REPO:-$ROOT/../rainbow}"
[ -d "$RAINBOW/src" ] || { echo "Rainbow repo not found at $RAINBOW"; exit 2; }

fail=0
count=0
while IFS= read -r -d '' file; do
  count=$((count + 1))
  first="$(head -n 1 "$file")"
  path="$(printf '%s' "$first" | sed -nE 's#^// Port of ([^ ,;()]+).*#\1#p')"
  rel="${file#$ROOT/}"
  if [ -z "$path" ]; then
    echo "MISSING HEADER  $rel"
    fail=1
  elif [ ! -f "$RAINBOW/$path" ]; then
    echo "BAD PATH        $rel -> $path"
    fail=1
  fi
done < <(find "$ROOT/RainbowSwift/Features" -name '*.swift' -print0)

if [ "$fail" -ne 0 ]; then exit 1; fi
echo "ok: $count feature files cite existing Rainbow sources"
