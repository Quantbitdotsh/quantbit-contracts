# quantbit-contracts

Solidity contracts for the **Quantbit value layer**: a personal on-chain vault (Quantbit Safe), a non-transferable receipt token per asset, and the shared ABI, deployment records and test vectors used by the website and desktop clients.

## Status

Early. The vault contracts are ported from the upstream MIT implementation with Foundry tests and are **not hardened, audited or deployed to mainnet**. The only supported network is Robinhood Chain Testnet (chain id `46630`). Do not use with real funds.

No capability in this repository is **Live**.

## Components

- `QuantbitSafeFactory` — one vault per wallet, deployed as an EIP-1167 clone. No admin, no proxy, no upgrade path.
- `QuantbitSafe` — holds assets, mints non-transferable receipt tokens, and requires a single-use proof from an OTP hash chain for every fund-moving operation.
- `SafeReceiptToken` — non-transferable ERC-20 (`transfer`, `transferFrom`, `approve` always revert), symbol prefix `qb`, decimals matching the underlying asset.

Planned: commit-reveal transfers bound to one action, timestamp-based delays, offline voucher budget, Shield Wrap, Prism Notes (research).

## Source of truth

| Path | Contents |
|---|---|
| `abi/` | ABI for every public contract, generated |
| `deployments/<chainId>.json` | Factory and implementation addresses, deploy block, tx hash, compiler settings, git commit |
| `spec/vectors/` | Shared vectors: OTP chain, commit hashes, EIP-712, backup format |

Clients copy these with `scripts/sync-spec.sh`. Never hand-edit an address or ABI in a client repository.

## Commands

Requires [Foundry](https://book.getfoundry.sh/getting-started/installation).

```bash
git submodule update --init --recursive
forge build
forge test
forge fmt --check
forge coverage
```

Deployment is testnet-only and owner-approved:

```bash
script/deploy.sh                 # reads RPC_URL_46630 and DEPLOYER_PRIVATE_KEY from .env
node script/export-deployment.mjs
script/verify.sh <factory>
```

See `docs/deployments.md` for the network, verification method and current records.

Deployment and verification are testnet-only and run by the owner. Scripts and exact commands are documented in `docs/deployments.md`.

## Security model

- The wallet key and the OTP hash chain are two factors for vault operations.
- The chain is `keccak^100(seed)`; proofs are consumed backwards, single-use.
- The seed is 32 random bytes created on the device and never sent to a server.
- The emergency path after the delay is authorised by the wallet key alone.
- This is not a post-quantum guarantee. The wallet signature scheme remains classical until a hybrid suite is implemented and validated.

Read `docs/value-layer-spec.md` before changing anything. Security-relevant divergences from upstream are recorded in `docs/contract-changes.md`.

## Licence

MIT. Portions of the vault design are derived from the Qryptum contracts repository (MIT); the required notice is in `THIRD_PARTY_NOTICES.md`. Quantbit is independent and not affiliated with or endorsed by the upstream authors.
