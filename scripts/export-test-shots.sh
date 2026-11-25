#!/usr/bin/env bash
# Exports named screenshots from the newest test result bundle into ../tmp/shots/<name>.png.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/../tmp/shots}"
RESULT="$(ls -dt "$HOME"/Library/Developer/Xcode/DerivedData/RainbowSwift-*/Logs/Test/*.xcresult 2>/dev/null | head -1)"
[ -n "$RESULT" ] || { echo "no .xcresult found"; exit 1; }

RAW="$(mktemp -d)"
trap 'rm -rf "$RAW"' EXIT
xcrun xcresulttool export attachments --path "$RESULT" --output-path "$RAW" >/dev/null

rm -rf "$OUT" && mkdir -p "$OUT"
python3 - "$RAW" "$OUT" <<'PY'
import json, shutil, sys, os
raw, out = sys.argv[1], sys.argv[2]
names = []
for test in json.load(open(os.path.join(raw, 'manifest.json'))):
    for attachment in test.get('attachments', []):
        name, file = attachment.get('suggestedHumanReadableName', ''), attachment.get('exportedFileName', '')
        if file.endswith('.png') and not name.startswith(('Screenshot', 'UI Snapshot')):
            clean = name.rsplit('_', 2)[0] + '.png'
            shutil.copy(os.path.join(raw, file), os.path.join(out, clean))
            names.append(clean)
print('\n'.join(sorted(names)) or 'no named screenshots')
PY
