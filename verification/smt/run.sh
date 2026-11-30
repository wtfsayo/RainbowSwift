#!/bin/sh
set -eu
cd "$(dirname "$0")"
python3 pin.py
out=$(/opt/homebrew/bin/z3 properties.smt2)
printf '%s\n' "$out"
expected=$(printf 'unsat\nunsat\nunsat\nunsat\nunsat\nunsat\nunsat')
[ "$out" = "$expected" ] || { echo 'SMT property result unexpected' >&2; exit 1; }
out=$(/opt/homebrew/bin/z3 counterexamples.smt2)
printf '%s\n' "$out"
[ "$(printf '%s\n' "$out" | grep -c '^sat$')" = 1 ] || { echo 'counterexample not found' >&2; exit 1; }
