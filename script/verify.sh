#!/usr/bin/env bash
# Verifies the factory and its implementation on the Robinhood Chain Testnet Blockscout explorer.
# Usage: script/verify.sh <factory-address>
set -euo pipefail

: "${RPC_URL_46630:?set RPC_URL_46630}"
EXPLORER_API_URL="${EXPLORER_API_URL:-https://explorer.testnet.chain.robinhood.com/api}"
FACTORY="${1:?usage: script/verify.sh <factory-address>}"

IMPLEMENTATION=$(cast call "$FACTORY" "safeImplementation()(address)" --rpc-url "$RPC_URL_46630")

echo "factory:        $FACTORY"
echo "implementation: $IMPLEMENTATION"

forge verify-contract "$FACTORY" src/QuantbitSafeFactory.sol:QuantbitSafeFactory \
  --chain 46630 \
  --verifier blockscout \
  --verifier-url "$EXPLORER_API_URL" \
  --watch

forge verify-contract "$IMPLEMENTATION" src/QuantbitSafe.sol:QuantbitSafe \
  --chain 46630 \
  --verifier blockscout \
  --verifier-url "$EXPLORER_API_URL" \
  --watch
