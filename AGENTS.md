# AGENTS.md — QUANTBIT contracts

Read this file first. It binds every change in this repo.

## What this repo is

Solidity contracts for the **Quantbit value layer**: a personal on-chain vault (**Quantbit Safe**), a non-transferable receipt token per asset (**SafeReceiptToken**, symbol prefix `qb`), and the shared artefacts that the website dApp and the desktop client consume.

This repo is the **single source of truth** for:

- `abi/` — JSON ABI for every deployed contract.
- `deployments/<chainId>.json` — factory address, implementation address, deploy block, tx hash, compiler settings and git commit.
- `spec/vectors/` — shared test vectors (OTP chain, commit hashes, EIP-712, backup format).

The website (`quantbit-web`) and desktop (`quantbit-desktop`) copy these with `scripts/sync-spec.sh`. They must never hand-write an address or an ABI fragment. If a client needs different bytes, the spec or the vector is wrong here first.

## Layout

```
src/            Solidity contracts
test/           Foundry tests (unit, fuzz, invariant, end-to-end)
script/         Foundry deploy and verify scripts
abi/            exported ABIs (generated)
deployments/    per-chain deployment records (generated, committed)
spec/vectors/   shared test vectors (generated, committed)
spec/gen/       the TypeScript generator for vectors
docs/           value-layer spec, contract changes, deployments, upstream inputs
```

## Commands

```bash
forge build
forge test
forge test -vvv
forge fmt --check
forge coverage
forge inspect QuantbitSafe storageLayout
```

Deployment is testnet-only and owner-run. Never deploy from an agent session.

## Rules (binding)

- **No mandatory server.** Every value-layer operation talks to a chain through JSON-RPC only. There is no backend in the protocol path.
- **OTP seed.** 32 random bytes generated on the device, chain depth 100, head = `keccak^100(seed)`. The seed never leaves the device unencrypted and is never sent to any server. It is never derived from a short password.
- **Claims.** UI and copy may claim only what is implemented and tested. Status labels come from the whitepaper vocabulary: Live / In development / Specified / Research / Planned. Do not claim post-quantum protection for the value layer.
- **Names.** Do not use the names Qryptum, QryptSafe, QryptAir or QRYPT in code, UI or copy. Keep upstream MIT notices in `THIRD_PARTY_NOTICES.md`.
- **Keys.** No real funds, mainnet keys or personal addresses in agent sessions, tests, fixtures or commits. Testnet only. Never commit `.env`.
- **Tests first.** Write a failing test before behaviour changes. Every hardening change needs a test named in `docs/contract-changes.md`.
- **Honest state.** A transfer is Signed, Submitted, Included or Confirmed. Never present an unconfirmed transaction as settled.
- **Upstream diffs.** Any divergence from the upstream contracts is a deliberate, documented change in `docs/contract-changes.md`, never a silent cleanup.

## Conventions

- Branch per batch, conventional commits (`feat(...)`, `fix(...)`, `chore:`), pull request, squash merge after checks pass.
- Solidity 0.8.34, optimizer runs 999, EVM `paris`, OpenZeppelin v5 unless a documented reason requires otherwise.
- Keep files focused; one responsibility per contract or library.
- Robinhood Chain is an Arbitrum Orbit L2. Do not assume `block.number` tracks L2 blocks; time-based logic uses `block.timestamp`.
