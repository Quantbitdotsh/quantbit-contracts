# Quantbit value layer — specification

Status: draft for owner review (B0). Binding until superseded.
Last updated: 2026-12-11.

## 1. Purpose and scope

The value layer adds an on-chain vault to Quantbit without breaking the product rules: no accounts, no mandatory server, no custody, and no claim that is not implemented and tested.

It is one layer, not the whole product. Quantbit messaging is independent of it; a user can use the messenger with no chain connection at all.

In scope: Quantbit Safe, SafeReceiptToken, the OTP hash-chain second factor, commit-reveal transfers, an offline voucher budget, Shield Wrap (offline signing carried over the relay), Gateway broadcast, and Prism Notes (research).

Out of scope: private settlement via Railgun (optional, after audit), any L1/L2 token sale, and any use of `$QBIT` in vault mechanics.

## 2. Target chains

| Chain | Chain id | Use |
|---|---|---|
| Robinhood Chain Testnet | `46630` | All development, testnet deploys, demos |
| Robinhood Chain | `4663` | Only after an independent audit and owner approval |

Robinhood Chain is an Arbitrum Orbit L2. Contracts must not rely on `block.number` for elapsed-time logic; use `block.timestamp`. The exact behaviour of `block.number` on Orbit chains will be recorded with a source link in `docs/contract-changes.md` during B2.

RPC: the public Robinhood Chain Testnet endpoint is the default. A paid provider is optional and its key lives only in a server-side environment variable, never in a client bundle.

## 3. Component names

| Component | Name | Notes |
|---|---|---|
| Vault implementation | `QuantbitSafe` | One vault per wallet, EIP-1167 clone |
| Factory | `QuantbitSafeFactory` | Deploys the implementation in its constructor; no admin |
| Receipt token | `SafeReceiptToken` | Non-transferable ERC-20, symbol `qb` + underlying symbol, decimals match underlying |

Prohibited names in code, UI and copy: Qryptum, QryptSafe, QryptAir, QRYPT.

## 4. Contract surface (initial list, ported from upstream)

This is the surface B1 ports before behaviour changes. Function names are the Quantbit names; the upstream equivalents are noted so the port can be audited. Every item is `Specified` until B1/B2 tests pass.

### QuantbitSafeFactory

| Function | Upstream equivalent | Notes |
|---|---|---|
| `createSafe(bytes32 initialChainHead) returns (address safe)` | `createQryptSafe` | One per wallet; rejects zero head |
| `hasSafe(address wallet) view returns (bool)` | same | |
| `getSafe(address wallet) view returns (address)` | same | |
| `safeImplementation() view returns (address)` | `qryptSafeImpl` | Immutable |
| event `SafeCreated(address indexed owner, address indexed safe)` | `QryptSafeCreated` | |

### QuantbitSafe

| Function | Upstream equivalent | Notes |
|---|---|---|
| `initialize(address owner, bytes32 initialChainHead)` | same | Once |
| `commitAction(bytes32 actionHash)` | `initTransfer` | Commit phase for every action |
| `deposit(address token, uint256 amount, bytes32 proof)` | `Qrypt` | Consumes a proof; deploys/mints the receipt token |
| `withdraw(address token, uint256 amount, bytes32 proof)` | `unQrypt` | Burns the receipt token, returns the asset |
| `finalizeTransfer(address token, address to, uint256 amount, bytes32 proof, uint256 nonce)` | same | Reveal phase |
| `rechargeChain(bytes32 newHead, bytes32 currentProof)` | same | Refills the OTP chain; consumes the current proof |
| `fundAirBudget(address token, uint256 amount, bytes32 proof)` | `mintOffToken` | Moves shielded balance into the offline budget |
| `reclaimAirBudget(address token, bytes32 proof)` | `reclaimOffToken` | Moves it back |
| `claimVoucher(address token, uint256 amount, address recipient, uint256 deadline, bytes32 nonce, bytes32 transferCodeHash, bytes signature)` | `claimAirVoucher` | Callable by anyone; EIP-712 owner signature only |
| `emergencyWithdraw(address[] tokens)` | same | One-factor after 180 days; burns receipt supply and clears the air budget |
| `getReceiptToken(address token) view returns (address)` | `getQTokenAddress` | |
| `getReceiptBalance(address token) view returns (uint256)` | `getQryptedBalance` | |
| `getAirBudget(address token) view returns (uint256)` | `getAirBags` | |
| `getEmergencyWithdrawAvailableAt() view returns (uint256)` | `getEmergencyWithdrawAvailableBlock` | Timestamp-based |
| `depositHash`, `withdrawHash`, `transferHash`, `rechargeHash`, `fundAirBudgetHash`, `reclaimAirBudgetHash` | new | Public pure helpers for the commit hashes |

`enterRailgun` is **not** ported in B1. Private settlement is an optional later phase and needs its own design review.

### SafeReceiptToken

- `transfer`, `transferFrom` and `approve` always revert.
- `mint` and `burn` are restricted to the vault (`onlyVault`).
- Name and symbol derive from the underlying asset, e.g. `qbUSDC`.

### Planned contract changes (plan §3) — TODO in B1/B2

1. **Bind every proof to one action.** Commit hash includes the proof, an action type and all parameters; a proof committed for one action cannot be used for another. Applies to every fund-moving function and to chain-head changes.
2. **Offline voucher budget stays single-factor for now.** Add a NatSpec warning that claims are authorised by the owner signature alone; Prism Notes replace it later. Do not describe it as two-factor.
3. **Recharge consumes a proof** and follows the same commit-reveal rule.
4. **Emergency path is one-factor.** After the delay, the wallet key alone can withdraw. This is stated in the UI and whitepaper, not hidden.
5. **Prism Notes need properties the upstream voucher lacks:** per-note sequence number, fraud proof for duplicate sequence, and offline verification of escrow cap and expiry. Tracked in B10 (Research).

## 5. OTP hash chain

- **Seed:** 32 cryptographically random bytes generated on the device. Not a password, not a 6-character code.
- **Chain:** `H0 = seed`, `Hn = keccak256^n(seed)`, `CHAIN_DEPTH = 100`, `head = H100`.
- **Consumption order:** `H99`, `H98`, … `H1`. The contract checks `keccak256(proof) == proofChainHead`, then stores `proof` as the new head. Single-use.
- **H0 is reserved for `rechargeChain`.** It is never used for a normal operation.
- **Position:** stored locally per safe. On a new device or after local data loss, the client resyncs by reading the on-chain head and scanning `H99..H0` for the link whose hash equals the head.
- **Storage slot:** upstream layout is slot 0 = owner, slot 1 = proofChainHead. Confirm with `forge inspect` in B3 and record the final layout in §8.
- **Transport:** the seed, and anything derived from it beyond a single proof, never goes to a server. Proofs are single-use and travel only in the transaction that consumes them.

This is a hash-based second factor. It is not a post-quantum guarantee for the account: the wallet signature scheme remains classical until a hybrid suite is implemented and validated.

## 6. Commit-reveal protocol

Every action that moves funds or changes the chain head is committed first and revealed later. This includes deposit, withdraw, transfer, recharge, fund air budget and reclaim air budget.

1. **Commit.** The owner submits `commitAction(actionHash)`. The hash is built with `abi.encode` from the action type, the proof and every parameter (formulas in `docs/contract-changes.md`).
2. **Wait.** At least one second of chain time. The reveal must happen within 600 seconds of the commit.
3. **Reveal.** The action rebuilds the hash and requires an unused, unexpired commit. Only then does it consume the proof and execute.
4. **Settlement.** For a transfer, receipt tokens are burned and the underlying asset moves to the recipient. For other actions, the corresponding balance or chain-head change is applied.

A commit is single-use. A proof committed for one action, or for different parameters, cannot be revealed as another action. Delays are measured with `block.timestamp`, never `block.number` (see `docs/contract-changes.md` §3).

## 7. Backup format — "Quantbit Safe Backup v1"

A backup is one JSON file. Suggested extension: `.qbsafe.json`.

```json
{
  "version": 1,
  "type": "quantbit-safe-backup",
  "chainId": 46630,
  "safe": "0x...",
  "owner": "0x...",
  "kdf": {
    "algorithm": "argon2id",
    "memoryKiB": 65536,
    "iterations": 3,
    "parallelism": 1,
    "salt": "<base64, 16 bytes>"
  },
  "cipher": {
    "algorithm": "xchacha20-poly1305",
    "nonce": "<base64, 24 bytes>"
  },
  "ciphertext": "<base64, 48 bytes>"
}
```

- **Passphrase:** UTF-8, NFKC normalized. It protects this local file only and never derives the on-chain secret.
- **Key:** Argon2id with the parameters above; 32-byte output.
- **Cipher:** XChaCha20-Poly1305 over the 32-byte seed; the 16-byte tag is appended by the implementation.
- **AAD:** the exact UTF-8 string below, no trailing newline, addresses lowercase. It binds every header field, so a modified file fails authentication:
```
quantbit-safe-backup-v1
{chainId}
{safe}
{owner}
argon2id
{memoryKiB}
{iterations}
{parallelism}
{saltBase64}
xchacha20-poly1305
{nonceBase64}
```
- **Vectors:** `spec/vectors/backup-v1.json` — three cases with passphrase, seed, salt, nonce, derived key, AAD and ciphertext.
- Losing both the backup file and the passphrase leaves only the emergency path after 180 days, which needs the wallet key.

## 8. Storage layout and shared vectors

`forge inspect QuantbitSafe storageLayout` (recorded in `spec/vectors/storage-layout.json`):

| Slot | Field |
|---|---|
| 0 | `owner` |
| 1 | `proofChainHead` (private bytes32) |
| 2 | `initialized` |
| 3 | `lastActivityTimestamp` |
| 4 | `receiptTokens` |
| 5 | `actions` |
| 6 | `usedVoucherNonces` |
| 7 | `airBudgets` |

Clients read the OTP head with `eth_getStorageAt(safe, 0x01)` and compare local candidates against it.

Shared vectors in `spec/vectors/`:

- `otp-chain.json` — seeds with H0, H1, H99 and H100.
- `commit-hashes.json` — one hash per action, using `abi.encode`.
- `eip712.json` — voucher domain, digest and signature from a public test key.
- `backup-v1.json` — backup known answers.
- `storage-layout.json` — the slot layout above.

Generated by `spec/gen/generate.mjs`. `npm run check:vectors` and CI fail on drift. `scripts/sync-spec.sh <target>` copies `abi/`, `deployments/` and `spec/vectors/` into a client repository.

## 9. Status table

| Capability | Status |
|---|---|
| Quantbit Safe vault + factory | In development |
| SafeReceiptToken | In development |
| OTP hash-chain second factor | In development |
| Commit-reveal transfer | In development |
| Offline voucher budget | In development |
| Emergency withdraw (one-factor) | In development |
| Shield Wrap (offline signing over relay) | Specified |
| Gateway broadcast | Specified |
| Web dApp (`/app`) | Specified |
| Desktop Vault | Specified |
| Prism Notes | Research |
| Private settlement (Railgun) | Planned |
| Independent audit | Planned |

No capability is Live. The contracts are implemented and tested against a local EVM; the testnet deployment follows in B2 and nothing here is deployed to mainnet.

## 10. Claim boundary

- Never claim the value layer is quantum-safe, quantum-resistant, quantum-proof, unbreakable or audited.
- The OTP chain is described as a **hash-based second factor**, not as post-quantum encryption.
- The emergency path is described as one-factor and time-delayed.
- On-chain signature validity is set by the chain, not by Quantbit.
- Simulations and testnet deployments stay labelled as such.

## 11. Open decisions

1. Whether the receipt token should expose balances to block explorers by name only, or hide metadata. (Upstream shows `q` + symbol; we keep `qb` + symbol for now.)
2. Note-signing key for Prism Notes: separate from the wallet key or derived. Deferred to B10.
3. Audit scope: contracts only, or `valueCore` too. Deferred to B11.
