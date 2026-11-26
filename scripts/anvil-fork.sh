#!/usr/bin/env bash
# Local mainnet fork for anvil mode, with anvil's funded default accounts.
# Enable it with the test-mode dev button or Settings → Developer → Connect to Anvil.
set -euo pipefail

# Use an archive upstream; FORK_URL overrides the default.
FORK_URL="${FORK_URL:-https://rpc.flashbots.net}"
PORT="${PORT:-8545}"

# Public upstreams time out occasionally (anvil panics on an unretried fork read): retry with backoff, and cap the
# request rate so test bursts stay under free-tier limits.
exec anvil --fork-url "$FORK_URL" --chain-id 1 --port "$PORT" --silent \
  --retries 10 --fork-retry-backoff 1000 --timeout 60000 --compute-units-per-second 100 "$@"
