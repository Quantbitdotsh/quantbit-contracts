# Deployments

## Status

| Network | Chain id | Status | Factory | Implementation |
|---|---|---|---|---|
| Robinhood Chain Testnet | 46630 | **Not deployed** | — | — |
| Robinhood Chain mainnet | 4663 | **Never** | — | — |

The B2 testnet deploy is gated on faucet ETH for the testnet deployer. The runbook, RPC notes,
Blockscout verification and the export step live in [`docs/deployments.md`](../deployments.md);
the addresses below are placeholders until that document's record table is filled.

## Deployer

A fresh testnet-only wallet. The key exists only in the git-ignored `.env` of the deploying machine
and is never printed. Address (public):

```
0x6b5c02403B836234Ab55624E6B7Fd6FA057c79E0
```

No mainnet key is used in this repository.

## Commands (testnet only)

```bash
export RPC_URL_46630=https://robinhood-sepolia-rpc.publicnode.com
export DEPLOYER_PRIVATE_KEY=...        # testnet key, git-ignored .env
script/deploy.sh
node script/export-deployment.mjs      # writes abi/*.json and deployments/46630.json
script/verify.sh "$(node -e "console.log(require('./deployments/46630.json').factory)")"
```

Post-deploy checks:

1. `deployments/46630.json` records the factory, implementation, deploy block, tx and commit.
2. `abi/*.json` matches the deployed bytecode.
3. A `createSafe` clone returns the expected owner and `eth_getStorageAt(safe, 0x01)` equals H100.
4. The Blockscout source verification returns the source; do not call a contract verified before
   that.
5. The web dApp and desktop Vault point at the factory and the deploy block.

## Mainnet

Chain id 4663 is out of scope for this package. It requires a completed audit, closed findings, a
separate key ceremony and an owner-approved release. No command in this repository targets 4663.
