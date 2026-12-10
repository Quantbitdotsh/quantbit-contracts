# Architecture

## Contracts

```
QuantbitSafeFactory (one implementation, many clones)
  └─ QuantbitSafe (clone per owner, EIP-1167)
       ├─ SafeReceiptToken (one per deposited underlying token, deployed by the Safe)
       └─ external: ERC20 underlying tokens
```

### QuantbitSafeFactory

- Deploys the `QuantbitSafe` implementation once in the constructor.
- `createSafe(bytes32 initialChainHead)` clones the implementation, initializes it with
  `msg.sender` and the supplied head, records `safeOf[owner]`, emits `SafeCreated`.
- One Safe per address; a second call reverts. A zero head reverts.

### QuantbitSafe

- Owner: the EOA that called the factory. Only the owner can commit actions, recharge, fund or
  reclaim the air budget, claim vouchers, and run the emergency exit.
- Proof chain: `proofChainHead` at storage slot 1, `H0 = seed`, `Hn = keccak^n(seed)`,
  `CHAIN_DEPTH = 100`, `head = H100`. Consumption order is `H99 … H1`; **H0 is reserved for
  `rechargeChain`**. `_consumeProof` requires `keccak256(proof) == proofChainHead` and stores the
  proof as the new head, so every proof is single-use.
- Commit-reveal: every fund-moving action and every chain-head change first calls
  `commitAction(actionHash)`, then reveals at least one second and at most 600 seconds later. The
  reveal rebuilds the hash from the action type, proof and parameters, requires an unused commit,
  then consumes the action and the proof.
- Receipt accounting: a deposit deploys a `SafeReceiptToken` (name `qb<asset>`, non-transferable)
  and mints the received amount to the owner. Transfers move receipt balances between owners;
  underlying tokens never leave the Safe for a transfer.
- Air budget: the owner moves receipt balance into a per-token budget; a recipient claims a voucher
  signed by the owner (EIP-712, nonce-protected). The voucher path is one-factor: the owner
  signature alone authorises it. This path is testnet-only and will be replaced by Prism Notes.
- Emergency exit: after 180 days without activity, the owner can burn all receipt supply, zero the
  air budgets and withdraw the underlying balances. One-factor by design; documented in the UI.

### SafeReceiptToken

- ERC20 with `decimals` copied from the underlying (falling back to 18).
- `mint`/`burn` restricted to the vault; `transfer`, `transferFrom` and `approve` always revert.
- Name and symbol derive from the underlying, prefixed with `qb`.

## Storage (slot layout, `forge inspect`)

| Slot | Variable | Notes |
|---|---|---|
| 0 | `owner` | EOA that owns the Safe |
| 1 | `proofChainHead` | OTP head; read by clients to resync |
| 2 | `initialized` | Clone guard |
| 3 | `lastActivityTimestamp` | Emergency delay clock |
| 4 | `receiptTokens` mapping | underlying → receipt token |
| 5 | `actions` mapping | action hash → {timestamp, used} |
| 6 | `usedVoucherNonces` mapping | voucher replay guard |
| 7 | `airBudgets` mapping | token → budget |

The slot layout is recorded in `spec/vectors/storage-layout.json` and must not change without a
migration note.

## Flows

**Create.** Factory clones → `initialize(owner, H100)` → `SafeCreated`.

**Deposit.** `approve` → `commitAction(depositHash)` → wait → `deposit(token, amount, proof)`.
Receipt token is created on first deposit; the Safe measures the actual balance delta, so
fee-on-transfer tokens mint the received amount.

**Transfer.** `commitAction(transferHash)` → wait → `finalizeTransfer(token, to, amount, proof,
nonce)`. Receipt balance moves; underlying stays in the Safe.

**Withdraw.** `commitAction(withdrawHash)` → wait → `withdraw(token, amount, proof)`. Receipt burns
and the underlying is paid to the owner.

**Recharge.** `commitAction(rechargeHash)` → wait → `rechargeChain(newHead, currentProof)`. Consumes
H0 and installs a new head; the Safe must then be re-backed-up.

**Air budget.** Fund via receipt balance; recipients claim EIP-712 vouchers with a nonce and a
deadline. Reclaim returns the remaining budget to receipt balance.

**Emergency.** After 180 days of inactivity: burn receipt supply, zero budgets, withdraw balances.

## Invariants

The invariant suite (`test/invariant/QuantbitSafeInvariant.t.sol`, 64 runs × 64 depth) checks:

1. Receipt supply equals the owner's receipt balance (no untracked minting).
2. The air budget never exceeds the vault's underlying balance.
3. Receipt supply plus air budget equals the vault's accounted balance.

Additional per-test invariants: every action consumes exactly one proof, a proof cannot be reused,
a commit cannot be reused, and a voucher nonce cannot be replayed.
