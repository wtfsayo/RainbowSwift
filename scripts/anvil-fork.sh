#!/usr/bin/env bash
# Local Ethereum mainnet fork for exercising mainnet-only flows (send, swaps, ENS) without real transactions.
# Funded accounts come from anvil's default mnemonic ("test test test test test test test test test test test junk").
# The app talks to it when launched with `-RPC_FORK YES` (TransferNetwork.localFork, http://127.0.0.1:8545, chain id 1).
set -euo pipefail

# Upstream must serve archive state: anvil reads storage at the pinned fork block, which ages past non-archive
# retention (publicnode refuses those reads without a token). Keyless archive upstreams that work: flashbots,
# mevblocker, drpc (FORK_URL=…). Free tiers rate-limit bursts (429) or time out, so requests are throttled below.
FORK_URL="${FORK_URL:-https://rpc.flashbots.net}"
PORT="${PORT:-8545}"

# Public upstreams time out occasionally (anvil panics on an unretried fork read): retry with backoff, and cap the
# request rate so test bursts stay under free-tier limits.
exec anvil --fork-url "$FORK_URL" --chain-id 1 --port "$PORT" --silent \
  --retries 10 --fork-retry-backoff 1000 --timeout 60000 --compute-units-per-second 100 "$@"
