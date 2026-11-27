#!/bin/bash
# One-shot setup of a Devin macOS session for RN-vs-port parity runs.
# Inputs (Devin org secrets, injected as env vars): the sync-env.sh keys (PLATFORM_API_KEY, ADDYS_API_KEY, ...) and
# RAINBOW_THROWAWAY_KEY (fork-only test key). Nothing here prints secret values.
set -euo pipefail
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
W=~/work; mkdir -p "$W"; cd "$W"
# Secrets come from the env (Devin session secrets) or from ~/work/secrets.env (materialized by the blueprint build).
[ -f "$W/secrets.env" ] && { set -a; . "$W/secrets.env"; set +a; }

# 1. Harness (RN test build + e2e/capture scripts) from the repo's orphan `harness` branch.
if [ ! -d rn-build ]; then
  rm -rf hx; git clone -q --depth 1 -b harness https://github.com/wtfsayo/RainbowSwift.git hx
  cat hx/harness.tgz.part-* > harness.tgz
  (cd hx && sed 's#^\([0-9a-f]*\)  .*#\1  ../harness.tgz#' harness.tgz.sha256 | shasum -a 256 -c)
  tar xzf harness.tgz; rm -rf hx harness.tgz
fi
R=$W/rn-build
printf '%s' "$RAINBOW_THROWAWAY_KEY" > "$R/e2e/.throwaway-key"; chmod 600 "$R/e2e/.throwaway-key"
rm -f "$R/e2e/.throwaway-mnemonic"

# 2. Port on parity-wip with Env.swift generated from the org secrets.
cd ~/repos/RainbowSwift
git fetch -q origin; git checkout -q "${PORT_BRANCH:-parity-wip}"; git reset -q --hard "origin/${PORT_BRANCH:-parity-wip}"
ENVF=$(mktemp)
for n in $(sed -n '/^KEYS=(/,/^)/p' scripts/sync-env.sh | grep -oE ':[A-Z0-9_]+' | tr -d ':' | sort -u); do
  v=$(printenv "$n" || true); [ -n "$v" ] && printf '%s=%s\n' "$n" "$v" >> "$ENVF"
done
RAINBOW_ENV_FILE=$ENVF ./scripts/sync-env.sh >/dev/null; rm -f "$ENVF"
pod install >/dev/null; xcodegen generate >/dev/null; pod install >/dev/null

# 3. Simulator matching the local reference screen (iPhone 17 Pro, 402x874pt).
SIM=$(xcrun simctl list devices available | grep -m1 "Rainbow 17 Pro" | grep -oE '[0-9A-F-]{36}' || true)
[ -n "$SIM" ] || SIM=$(xcrun simctl create "Rainbow 17 Pro" "iPhone 17 Pro")
xcrun simctl boot "$SIM" 2>/dev/null || true; xcrun simctl bootstatus "$SIM" -b >/dev/null
echo "$SIM" > "$W/sim-id"

# 4. Build the port.
xcodebuild -workspace RainbowSwift.xcworkspace -scheme RainbowSwift -configuration Debug -sdk iphonesimulator \
  -destination "id=$SIM" -derivedDataPath "$W/swift-dd" build > "$W/build.log" 2>&1 \
  && echo "port build: ok" || { grep -E "error:" "$W/build.log" | sort -u | head -20; exit 1; }

# 5. Anvil mainnet fork on 127.0.0.1:8545 (public RPC; no key).
if ! curl -s -o /dev/null -X POST -H 'Content-Type: application/json' --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}' http://127.0.0.1:8545; then
  nohup ~/.foundry/bin/anvil --fork-url "${FORK_URL:-https://rpc.flashbots.net}" --chain-id 1 --port 8545 --silent > "$W/anvil.log" 2>&1 &
  for _ in $(seq 60); do curl -s -o /dev/null http://127.0.0.1:8545 && break; sleep 2; done
fi
rm -f "$R/e2e/.anvil-snapshot"
echo "anvil: $(~/.foundry/bin/cast block-number --rpc-url http://127.0.0.1:8545)"

# 6. Env for run.sh / capture.sh.
cat > "$W/parity.env" <<EOF
export RN_BUILD_ROOT=$R SIM=$SIM PORT_APP=$W/swift-dd/Build/Products/Debug-iphonesimulator/RainbowSwift.app
export MAESTRO=\$HOME/.maestro/bin/maestro JAVA=\$(/usr/libexec/java_home 2>/dev/null || dirname \$(dirname \$(readlink -f \$(which java))))
export CAST=\$HOME/.foundry/bin/cast
EOF
echo "setup: done (source ~/work/parity.env)"
