# Design changes

Base: the upstream MIT vault implementation ported in B1
(`Qryptumorg/contracts@0f991fb6`). Every change below has a reason and tests; the full detail is in
[`docs/contract-changes.md`](../contract-changes.md).

## 1. OTP proofs are bound to one action and its parameters

**Problem.** A proof was valid for any function. A proof seen in the mempool could be reused in a
different action by anyone holding the wallet key, before the intended transaction landed.

**Change.** Every fund-moving function and every head change is two-step: `commitAction(hash)` then
a reveal at least one second later and within 600 seconds. The hash binds the action type, proof and
all parameters with `abi.encode`. Commits are single-use; the proof is consumed at the reveal.

**Tests.** `test_TransferBindsToCommittedParameters`, `test_TransferBindsActionType`,
`test_ActionNotCommittedReverts`, `test_ActionCannotBeUsedTwice`, `test_FundBindsAmount`,
`test_CommitHashVectorsMatchContract`.

## 2. Recharge consumes the proof

**Problem.** Upstream `rechargeChain` verified `currentProof` but did not advance the head to it, so
the same proof could be presented again.

**Change.** Recharge runs through `_consumeProof(currentProof)` and then installs `newHead`. It is
also commit-reveal. `H0` is reserved for recharge and never used for a normal action.

**Tests.** `test_RechargeConsumesCurrentProof`, `test_RechargeWithH0`,
`test_RechargeWrongCurrentProofReverts`, `test_RechargeZeroNewHeadReverts`,
`test_OnlyOwnerCanRecharge`, `test_RechargeEmitsChainRecharged`, plus the chain vectors.

## 3. Time-based delays instead of block numbers

**Problem.** Robinhood Chain is an Arbitrum Orbit L2; `block.number` returns an approximate
first-non-Arbitrum-ancestor number, so block-based timing would not match the intended durations.

**Change.** `lastActivityBlock` → `lastActivityTimestamp`; `EMERGENCY_DELAY_BLOCKS` →
`EMERGENCY_DELAY_SECONDS = 180 days`; commit wait is `block.timestamp > commit.timestamp`; commit
expiry is 600 seconds; `getEmergencyWithdrawAvailableBlock()` →
`getEmergencyWithdrawAvailableAt()`. No `block.number` remains.

**Tests.** `test_MustWaitOneSecondAfterCommit`, `test_ActionExpiresAfterCommitWindow`,
`test_BlockedBeforeDelay`, `test_SucceedsAfterDelay`, `test_AvailableAtView`.

## 4. Voucher path documented as single-factor

**Problem.** `claimVoucher` verifies only the owner's EIP-712 signature; after funding the air
budget the OTP factor does not participate.

**Change.** No logic change. NatSpec, UI and whitepaper state that this path is single-factor until
Prism Notes replace it (Research). The event and nonce/deadline checks remain.

**Tests.** `test_ClaimVoucherFromAirBudgetOnly`, `test_ClaimWrongSignerReverts`,
`test_ClaimNonceReplayReverts`, `test_ClaimExpiredVoucherReverts`.

## 5. Invariant and fuzz coverage

**Change.** A handler performs random deposits, withdrawals, funding, reclaims and transfers through
commit-reveal. The invariant suite asserts conservation after every sequence:
`underlying.balanceOf(vault) == receiptSupply + airBudget`,
`airBudget <= underlying.balanceOf(vault)`, and `receiptSupply == ownerReceiptBalance`.
`testFuzz_UsedProofCannotBeReused` fuzzes the deposit amount.

**Tests.** Three `invariant_*` functions and the replay fuzz test.

## 6. Emergency withdraw settles receipt tokens and the air budget

**Problem.** Upstream transferred the whole underlying balance but left receipt tokens and the air
budget outstanding, leaving unbacked claims and breaking conservation.

**Change.** For each listed token the emergency exit burns the receipt supply, zeroes the air
budget, then transfers the balance. Unlisted tokens are untouched. The path stays owner-only and
one-factor, with a 180-day delay.

**Tests.** `test_EmergencyBurnsReceiptAndClearsAirBudget`, `test_EmergencyOnlyDrainsListedToken`.

## Not changed

- EIP-712 voucher domain and typehash.
- Receipt-token non-transferability and decimals.
- One vault per wallet, no admin, no proxy, no upgradeability.
- No mainnet deployment.

## Pending

Prism Notes v0 (escrow, offline notes, fraud proof) is a design at
`docs/prism-notes-v0.md`; no contract code exists and the design is awaiting owner approval.
