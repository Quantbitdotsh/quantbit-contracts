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
| `deposit(address token, uint256 amount, bytes32 proof)` | `Qrypt` | Consumes a proof; deploys/mints the receipt token |
| `withdraw(address token, uint256 amount, bytes32 proof)` | `unQrypt` | Burns the receipt token, returns the asset |
| `initTransfer(bytes32 initHash)` | same | Commit phase |
| `finalizeTransfer(address token, address to, uint256 amount, bytes32 proof, uint256 nonce)` | same | Reveal phase |
| `rechargeChain(bytes32 newHead, bytes32 currentProof)` | same | Refills the OTP chain |
| `fundAirBudget(address token, uint256 amount, bytes32 proof)` | `mintOffToken` | Moves shielded balance into the offline budget |
| `reclaimAirBudget(address token, bytes32 proof)` | `reclaimOffToken` | Moves it back |
| `claimVoucher(address token, uint256 amount, address recipient, uint256 deadline, bytes32 nonce, bytes32 transferCodeHash, bytes signature)` | `claimAirVoucher` | Callable by anyone; EIP-712 owner signature |
| `emergencyWithdraw(address[] tokens)` | same | One-factor after the delay; documented honestly |
| `getReceiptToken(address token) view returns (address)` | `getQTokenAddress` | |
| `getReceiptBalance(address token) view returns (uint256)` | `getQryptedBalance` | |
| `getAirBudget(address token) view returns (uint256)` | `getAirBags` | |
| `getEmergencyWithdrawAvailableAt() view returns (uint256)` | `getEmergencyWithdrawAvailableBlock` | Timestamp-based after B2 |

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

## 6. Transfer protocol

1. **Commit.** Owner submits `initTransfer(initHash)`.
2. **Wait.** At least one block/time step; the reveal must happen inside the expiry window (600 seconds upstream).
3. **Reveal.** Owner submits `finalizeTransfer(...)`; the contract rebuilds the commit hash from the proof, nonce, token, recipient and amount, and checks it matches an unused, unexpired commit.
4. **Settlement.** Receipt tokens are burned and the underlying asset is transferred to the recipient.

B2 changes the commit hash to include the action type and binds it to the parameters, then replaces block-number checks with timestamp checks.

## 7. Backup format

Placeholder. "Quantbit Safe Backup v1" is defined in B3:

- JSON with version, chain id, safe address, owner address and the **encrypted** seed.
- Argon2id (exact memory/iterations/parallelism/salt length stated) derives a key from a user passphrase.
- XChaCha20-Poly1305 with a stated nonce length encrypts the seed.
- The passphrase protects the local copy only; it never derives the on-chain secret.
- Three known-answer vectors in `spec/vectors/`.

Losing both the backup file and the passphrase leaves only the emergency path after 180 days, which needs the wallet key.

## 8. Storage layout

To be generated with `forge inspect QuantbitSafe storageLayout` in B3, so clients can read the head with `eth_getStorageAt`. Expected (upstream): slot 0 `owner`, slot 1 `proofChainHead`.

## 9. Status table

| Capability | Status |
|---|---|
| Quantbit Safe vault + factory | Specified |
| SafeReceiptToken | Specified |
| OTP hash-chain second factor | Specified |
| Commit-reveal transfer | Specified |
| Offline voucher budget | Specified |
| Emergency withdraw (one-factor) | Specified |
| Shield Wrap (offline signing over relay) | Specified |
| Gateway broadcast | Specified |
| Web dApp (`/app`) | Specified |
| Desktop Vault | Specified |
| Prism Notes | Research |
| Private settlement (Railgun) | Planned |
| Independent audit | Planned |

No capability is Live. Nothing here is deployed to mainnet.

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
