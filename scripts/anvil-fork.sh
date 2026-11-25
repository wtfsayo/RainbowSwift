#!/usr/bin/env bash
# Local forks for exercising mainnet-only flows (send, swaps, ENS, claims, staking) without real transactions.
# Funded accounts come from anvil's default mnemonic ("test test test test test test test test test test test junk").
# The app talks to them when launched with `-RPC_FORK YES`:
#   CHAIN=mainnet (default) → TransferNetwork.localFork     http://127.0.0.1:8545, chain id 1
#   CHAIN=base              → TransferNetwork.localBaseFork http://127.0.0.1:8546, chain id 8453
set -euo pipefail

# Upstreams must serve archive state: anvil reads storage at the pinned fork block, which ages past non-archive
# retention (publicnode refuses those reads without a token). Keyless archive upstreams that work: flashbots,
# mevblocker, drpc for mainnet; mainnet.base.org for Base (FORK_URL=… overrides). Free tiers rate-limit bursts (429)
# or time out, so requests are throttled below.
case "${CHAIN:-mainnet}" in
  mainnet) DEFAULT_URL=https://rpc.flashbots.net; CHAIN_ID=1; DEFAULT_PORT=8545 ;;
  base) DEFAULT_URL=https://mainnet.base.org; CHAIN_ID=8453; DEFAULT_PORT=8546 ;;
  *) echo "unknown CHAIN=${CHAIN} (mainnet|base)" >&2; exit 2 ;;
esac
FORK_URL="${FORK_URL:-$DEFAULT_URL}"
PORT="${PORT:-$DEFAULT_PORT}"

# Public upstreams time out occasionally (anvil panics on an unretried fork read): retry with backoff, and cap the
# request rate so test bursts stay under free-tier limits.
exec anvil --fork-url "$FORK_URL" --chain-id "$CHAIN_ID" --port "$PORT" --silent \
  --retries 10 --fork-retry-backoff 1000 --timeout 60000 --compute-units-per-second 100 "$@"
