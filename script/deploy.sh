#!/usr/bin/env bash
# Deploys QuantbitSafeFactory to Robinhood Chain Testnet (46630).
# Requires RPC_URL_46630 and DEPLOYER_PRIVATE_KEY in the environment. Never prints the key.
set -euo pipefail

: "${RPC_URL_46630:?set RPC_URL_46630 (see docs/deployments.md)}"
: "${DEPLOYER_PRIVATE_KEY:?set DEPLOYER_PRIVATE_KEY (testnet only, never mainnet)}"

forge script script/Deploy.s.sol:Deploy \
  --rpc-url "$RPC_URL_46630" \
  --chain 46630 \
  --broadcast \
  -vv
