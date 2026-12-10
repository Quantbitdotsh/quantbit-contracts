# Deployments

## Robinhood Chain Testnet — chain id 46630

| Item | Value |
|---|---|
| Chain id | `46630` |
| Native gas token | ETH (testnet) |
| Official RPC | `https://rpc.testnet.chain.robinhood.com` |
| Working public RPC | `https://robinhood-sepolia-rpc.publicnode.com` |
| Block explorer | [explorer.testnet.chain.robinhood.com](https://explorer.testnet.chain.robinhood.com) (Blockscout) |
| Faucet | [faucet.testnet.chain.robinhood.com](https://faucet.testnet.chain.robinhood.com) |
| Official docs | [Connecting to Robinhood Chain](https://docs.robinhood.com/chain/connecting) |

The official testnet RPC and explorer hostnames are intercepted or DNS-blocked by the local ISP used during development (the TLS certificate is an ISP interception certificate, and the explorer name resolves to a block page). The publicnode endpoint returns chain id `0xb626` (46630) and is used for balance checks and deployment. This is an environment workaround, not a product decision.

## Verification method

The testnet explorer is **Blockscout**. Foundry verifies through the Blockscout API:

```bash
forge verify-contract <address> src/QuantbitSafe.sol:QuantbitSafe \
  --chain 46630 \
  --verifier blockscout \
  --verifier-url https://explorer.testnet.chain.robinhood.com/api \
  --watch
```

References:

- Official network table: [Connecting to Robinhood Chain](https://docs.robinhood.com/chain/connecting) (Block Explorer column).
- Blockscout + Foundry: [Verifying contracts through Foundry](https://docs.blockscout.com/for-users/verifying-contracts/verifying-contracts-through-foundry).

The explorer is not reachable from the current network. The verification command must run from an unblocked network. Do not record a contract as verified until the explorer returns its source.

## Deploy

```bash
set -a
source .env
set +a
script/deploy.sh
node script/export-deployment.mjs
script/verify.sh "$(node -e "console.log(require('./deployments/46630.json').factory)")"
```

`script/deploy.sh` reads `RPC_URL_46630` and `DEPLOYER_PRIVATE_KEY` from the environment and never prints the key. `script/export-deployment.mjs` writes `abi/*.json` and `deployments/46630.json` from the broadcast file, the deployed implementation and the current git commit.

## Deployer

The deployer is a fresh testnet-only wallet. Its key exists only in the git-ignored `.env` on the machine that ran the deployment. No mainnet key is used anywhere in this repository.

## Dry run

On 2026-12-11 the deploy and export pipeline was exercised against a local anvil instance with chain id `46630` and a public test key. It deployed the factory and implementation, exported the ABIs, created a Safe clone, and verified `owner`, `initialized` and the OTP head at storage slot 1. No deployment record was committed; the testnet record below remains pending.

## Records

| Chain | Factory | Implementation | Deploy block | Tx | Git commit |
|---|---|---|---|---|---|
| 46630 | pending | pending | pending | pending | pending |

Replace the pending row from `deployments/46630.json` after the testnet deployment. Never edit an address by hand in a client repository; sync it from here.
