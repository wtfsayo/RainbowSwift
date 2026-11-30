#!/bin/bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
java="$HOME/.local/share/mise/installs/java/temurin-17.0.21.1+2/bin/java"
jar="$HOME/.local/share/tla/tla2tools.jar"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/rainbow-tla.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
cp "$here"/*.tla "$here"/*.cfg "$tmp"/
python3 "$here/extract.py" "$tmp"
python3 "$here/compare.py" "$tmp"
python3 "$here/identity.py" "$tmp"
cd "$tmp"
run_tlc() { "$java" -XX:+UseParallelGC -Xmx1g -cp "$jar" tlc2.TLC -workers 1 -cleanup "$@"; }
echo '=== Bounded stack lifecycle ==='
run_tlc Lifecycle
echo '=== Bounded stack differential ==='
run_tlc Product

echo '=== Concrete marketing notification navigation ==='
run_tlc Notification
echo '=== Actual profile route identities ==='
run_tlc Identity