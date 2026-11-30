#!/bin/sh
set -eu
cd "$(dirname "$0")"
python3 ../smt/pin.py
if grep -nE '\b(sorry|admit|axiom)\b' ./*.lean; then
  echo 'forbidden proof escape found' >&2
  exit 1
fi
lake env lean Parity.lean
printf '%s\n' 'Lean proofs verified; six-tab containment is falsified.'
