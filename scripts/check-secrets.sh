#!/usr/bin/env bash
# Fails if any secret value from ../rainbow/.env appears in this repo's git history
# or in any tracked or untracked-but-not-ignored file. Prints env names only, never values.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${RAINBOW_ENV_FILE:-$ROOT/../rainbow/.env}"
[ -f "$ENV_FILE" ] || { echo "no env file at $ENV_FILE; nothing to scan for"; exit 0; }
cd "$ROOT"

python3 - "$ENV_FILE" <<'PY'
import re, subprocess, sys

secrets = {}
for line in open(sys.argv[1]):
    m = re.match(r'^\s*([A-Z0-9_]+)=(.*)$', line.rstrip('\n'))
    if not m:
        continue
    name, value = m.group(1), m.group(2).strip().strip('"').strip("'")
    # Secrets: anything named like a credential. URLs are public hosts and allowed.
    if value and re.search(r'KEY|TOKEN|SECRET|PKEY|SEED|PASSWORD', name) and len(value) >= 8:
        secrets[name] = value

def git(*args):
    return subprocess.run(['git', *args], capture_output=True, text=True, errors='replace').stdout

history = git('log', '-p', '--all', '--no-color')
files = git('ls-files', '--cached', '--others', '--exclude-standard').splitlines()
leaks = []
for name, value in secrets.items():
    if value in history:
        leaks.append(f"{name}: found in git history")
    for path in files:
        try:
            with open(path, 'rb') as fh:
                if value.encode() in fh.read():
                    leaks.append(f"{name}: found in {path}")
        except (IsADirectoryError, FileNotFoundError):
            pass

if leaks:
    print("SECRET LEAK:")
    for leak in sorted(set(leaks)):
        print("  " + leak)
    sys.exit(1)
print(f"ok: {len(secrets)} secret values, {len(files)} files and full history clean")
PY
