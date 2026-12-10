# Contract changes — B2 hardening

Base: `QuantbitSafe` / `QuantbitSafeFactory` / `SafeReceiptToken` as ported in B1 (upstream `Qryptumorg/contracts@0f991fb6`, MIT).
Each change below lists the problem, the change, and the tests that cover it. All changes are testnet-only; nothing here is audited.

## 1. OTP proofs are bound to one action and its parameters

**Problem.** In the upstream design a proof is valid for any function. If a proof appears in the public mempool, anyone holding the wallet key can reuse it in a different function before the intended transaction lands.

**Change.** Every fund-moving function and every chain-head change is now two-step:

1. `commitAction(bytes32 actionHash)` stores the hash, a timestamp and a used flag.
2. The action is executed at least one second later and within 600 seconds. At reveal the contract rebuilds the hash from the action type, the proof and all parameters, and requires an unused, unexpired commit.

Hashes use `abi.encode`, not `abi.encodePacked`, so parameter boundaries are unambiguous.

| Action | Hash |
|---|---|
| Deposit | `keccak256(abi.encode(1, proof, token, amount))` |
| Withdraw | `keccak256(abi.encode(2, proof, token, amount))` |
| Transfer | `keccak256(abi.encode(3, proof, nonce, token, to, amount))` |
| Recharge | `keccak256(abi.encode(4, currentProof, newHead))` |
| Fund air budget | `keccak256(abi.encode(5, proof, token, amount))` |
| Reclaim air budget | `keccak256(abi.encode(6, proof, token))` |

The action constants and the hash functions are public on the vault (`ACTION_*`, `depositHash`, `withdrawHash`, `transferHash`, `rechargeHash`, `fundAirBudgetHash`, `reclaimAirBudgetHash`). `initTransfer` is replaced by `commitAction`; `finalizeTransfer` remains the reveal step for transfers.

A proof committed for one action, or for different parameters, cannot be revealed: the rebuilt hash does not exist in the commit registry. A commit can be used once.

**Tests.**
`QuantbitSafeCoreTest.test_OnlyOwnerCanCommitAction`, `test_CommitZeroHashReverts`, `test_CommitTwiceReverts`.
`QuantbitSafeTransferTest.test_TransferBindsToCommittedParameters`, `test_TransferBindsActionType`, `test_ActionNotCommittedReverts`, `test_ActionCannotBeUsedTwice`.
`QuantbitSafeAirTest.test_FundBindsAmount`.

## 2. Recharge consumes the proof

**Problem.** Upstream `rechargeChain` verifies `currentProof` but does not advance the head to it; the same proof stays the head and the check can be repeated.

**Change.** Recharge now runs through `_consumeProof(currentProof)` and only then installs `newHead`. The current proof can never be presented again, and the recharge itself must be committed and revealed like every other action.

**Tests.**
`QuantbitSafeTransferTest.test_RechargeWithH0`, `test_RechargeConsumesCurrentProof`, `test_RechargeWrongCurrentProofReverts`, `test_RechargeZeroNewHeadReverts`, `test_RechargeEmitsChainRecharged`.

## 3. Time-based delays instead of block numbers

**Problem.** Robinhood Chain is an Arbitrum Orbit L2. Per the Arbitrum documentation, `block.number` inside a contract returns the approximate block number of the **first non-Arbitrum ancestor chain**, not the L2 block number:

> Accessing block numbers within an Arbitrum smart contract (i.e., `block.number` in Solidity) will return a value close to (but not necessarily exactly) the block number of the first non-Arbitrum ancestor chain where the sequencer received the transaction.
>
> — [Arbitrum docs, block gas limit, numbers and time](https://docs.arbitrum.io/build-decentralized-apps/arbitrum-vs-ethereum/block-numbers-and-time)

The docs also warn that block-number timing assumptions are unreliable over short intervals, while child-chain timestamps are monotonic and updated every child block. Upstream used `block.number` for the one-block commit wait, the emergency delay and activity tracking. On an Orbit chain those values would not correspond to the intended durations.

**Change.**
- `lastActivityBlock` → `lastActivityTimestamp`.
- `EMERGENCY_DELAY_BLOCKS = 1_296_000` → `EMERGENCY_DELAY_SECONDS = 180 days`.
- Commit wait: `block.timestamp > commit.timestamp` (at least one second).
- Commit expiry: 600 seconds after commit (already timestamp-based upstream).
- `getEmergencyWithdrawAvailableBlock()` → `getEmergencyWithdrawAvailableAt()`.
- `initialize` records `block.timestamp`.
- No `block.number` remains in the contracts.

**Tests.**
`QuantbitSafeTransferTest.test_MustWaitOneSecondAfterCommit`, `test_ActionExpiresAfterCommitWindow`.
`QuantbitSafeEmergencyTest.test_BlockedBeforeDelay`, `test_SucceedsAfterDelay`, `test_AvailableAtView`.

## 4. Voucher path is documented as single-factor

**Problem.** `claimVoucher` verifies only the owner's EIP-712 signature. After the air budget is funded, the OTP factor does not participate. The upstream product copy did not make this clear.

**Change.** No logic change. A NatSpec warning on `claimVoucher` states that the path is authorised by the owner signature alone and is single-factor until Prism Notes replace it (status: Research). The UI and whitepaper must repeat this honestly.

**Tests.** `QuantbitSafeAirTest.test_ClaimVoucherFromAirBudgetOnly`, `test_ClaimWrongSignerReverts`, `test_ClaimNonceReplayReverts`.

## 5. Invariant and fuzz coverage

**Change.**
- `QuantbitSafeHandler` performs random deposits, withdrawals, air-budget funding, reclaims and transfers through the commit-reveal flow.
- `QuantbitSafeInvariantTest` asserts, after every sequence:
  - `underlying.balanceOf(vault) == receiptToken.totalSupply() + airBudget(token)`;
  - `airBudget(token) <= underlying.balanceOf(vault)`;
  - `receiptToken.totalSupply() == receiptBalance(owner)`.
- `testFuzz_UsedProofCannotBeReused` deposits a fuzzed amount, commits a fresh action with the spent proof, and requires the reveal to fail.

**Tests.** `QuantbitSafeInvariantTest.invariant_ReceiptSupplyPlusAirEqualsVaultBalance`, `invariant_AirBudgetNeverExceedsVaultBalance`, `invariant_ReceiptSupplyMatchesOwnerBalance`, `QuantbitSafeReplayTest.testFuzz_UsedProofCannotBeReused`.

## 6. Emergency withdraw now settles receipt tokens and the air budget

**Problem.** Upstream `emergencyWithdraw` transfers the whole underlying balance but leaves receipt tokens outstanding and the air budget non-zero. After an emergency exit those tokens are unbacked, and the conservation invariant fails.

**Change.** For each listed token, emergency withdraw burns the owner's entire receipt supply, sets the air budget to zero, and then transfers the underlying balance. Unlisted tokens are untouched. The delay is `EMERGENCY_DELAY_SECONDS` (180 days) and the path remains authorised by the wallet key alone.

**Tests.**
`QuantbitSafeEmergencyTest.test_EmergencyBurnsReceiptAndClearsAirBudget`, `test_EmergencyOnlyDrainsListedToken`, `QuantbitSafeIsolationTest.test_EmergencyOnlyDrainsListedToken`.

## Client migration notes

- Any operation that moves funds or changes the head now needs `commitAction(hash)`, a wait of at least one second, then the action call. Waits are measured in chain time, not the local clock.
- Clients compute the hashes exactly as the public helpers do. B3 pins them in `spec/vectors/`.
- `initTransfer` is gone; transfers use `commitAction` + `finalizeTransfer`.
- The emergency view is `getEmergencyWithdrawAvailableAt()` (a timestamp).
- The receipt-token symbol prefix is `qb`.

## Not changed in B2

- The EIP-712 voucher domain and typehash.
- Receipt-token non-transferability and decimals.
- One vault per wallet, no admin, no proxy.
- No mainnet deployment.
