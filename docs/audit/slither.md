# Slither findings

Run: Slither 0.11.6, Foundry compilation, 102 detectors, dependencies, tests and scripts excluded.

```bash
python -m slither . --compile-force-framework foundry \
  --filter-paths "test/|script/" --exclude-dependencies \
  --json docs/audit/slither-report.json
```

26 findings touch `src/`. None are high severity. No contract behaviour was changed in this package
(the owner deferred contract work after B9); each finding has a disposition and, where useful, a
recommendation for the next contract change. Raw, path-sanitised output:
[slither-report.json](slither-report.json).

| # | Detector | Impact / Confidence | Location | Disposition |
|---|---|---|---|---|
| 1 | `reentrancy-no-eth` | Medium / Medium | `QuantbitSafeFactory.createSafe` | **False positive.** Only clones our implementation and calls its initializer; no ETH or value, and `safeOf` is set after. No attacker-controlled callback exists. |
| 2 | `uninitialized-local` | Medium / Medium | `QuantbitSafe._getOrCreateReceiptToken` (`symbol`) | **False positive.** Both the `try` and `catch` branches assign it. |
| 3 | `uninitialized-local` | Medium / Medium | `QuantbitSafe._getOrCreateReceiptToken` (`name`) | **False positive.** Both branches assign it. |
| 4 | `shadowing-local` | Low / High | `SafeReceiptToken` constructor (`symbol`) | Cosmetic. Rename the constructor parameters to `symbol_` in the next contract change. |
| 5 | `shadowing-local` | Low / High | `SafeReceiptToken` constructor (`name`) | Cosmetic. Rename to `name_` in the next change. |
| 6 | `missing-zero-check` | Low / Medium | `QuantbitSafe.initialize(_owner)` | **Documented risk.** The factory always passes `msg.sender` (non-zero); direct clone initialization is not exposed by the factory. Recommendation: `require(_owner != address(0))` plus a test in the next change. |
| 7 | `missing-zero-check` | Low / Medium | `SafeReceiptToken` constructor (`_vault`) | **Documented risk.** Only the Safe deploys this token and passes its own address. Recommendation: `require(_vault != address(0))` plus a test. |
| 8 | `calls-loop` | Low / Medium | `QuantbitSafe.emergencyWithdraw` | Deliberate owner-only batch exit, guarded by `nonReentrant`. A token that reverts blocks the batch; the owner can retry with a subset. |
| 9 | `calls-loop` | Low / Medium | `QuantbitSafe.emergencyWithdraw` | Same as #8 (receipt-token burn). |
| 10 | `calls-loop` | Low / Medium | `QuantbitSafe.emergencyWithdraw` | Same as #8 (balance read and transfer). |
| 11 | `reentrancy-benign` | Low / Medium | `QuantbitSafe.reclaimAirBudget` | **Benign.** `nonReentrant`; the proof and action are consumed and the budget is zeroed before the receipt mint; no post-call state. |
| 12 | `reentrancy-benign` | Low / Medium | `QuantbitSafe.fundAirBudget` | **Benign.** `nonReentrant`; the proof and action are consumed and the receipt balance is burned before the budget is credited; no post-call state. |
| 13 | `reentrancy-benign` | Low / Medium | `QuantbitSafe.emergencyWithdraw` | **Benign.** `nonReentrant`, and receipt supply/budget state is cleared before each transfer. |
| 14 | `reentrancy-benign` | Low / Medium | `QuantbitSafe.deposit` | **Benign.** Action and proof are consumed before `safeTransferFrom`; the receipt mint uses the measured balance delta. |
| 15 | `reentrancy-benign` | Low / Medium | `QuantbitSafe.finalizeTransfer` | **Benign.** Action and proof are consumed before the receipt balance move. |
| 16 | `reentrancy-benign` | Low / Medium | `QuantbitSafe.withdraw` | **Benign.** Receipt burn happens before the underlying transfer; no post-call state. |
| 17 | `reentrancy-events` | Low / Medium | `QuantbitSafeFactory.createSafe` | **Benign.** The event is emitted after the clone is initialized; `safeOf` is already set. |
| 18 | `timestamp` | Low / Medium | `QuantbitSafe.claimVoucher` | Intentional expiry comparison. No randomness; a few seconds of miner drift is tolerated. |
| 19 | `timestamp` | Low / Medium | `QuantbitSafe._consumeAction` | Intentional 1-second wait and 600-second expiry. Documented in the spec. |
| 20 | `timestamp` | Low / Medium | `QuantbitSafe.emergencyWithdraw` | Intentional 180-day inactivity delay. |
| 21 | `timestamp` | Low / Medium | `QuantbitSafe.commitAction` | Intentional commit timestamp. |
| 22 | `pragma` | Informational / High | multiple | Our sources pin `0.8.34`; OpenZeppelin 5.7.0 uses ranges internally. Informational. |
| 23 | `naming-convention` | Informational / High | `QuantbitSafe.initialize(_initialChainHead)` | Cosmetic parameter name; no ABI selector impact. |
| 24 | `naming-convention` | Informational / High | `QuantbitSafe.initialize(_owner)` | Cosmetic parameter name. |
| 25 | `immutable-states` | Optimization / High | `SafeReceiptToken._decimals` | Gas optimization. Make it `immutable` in the next contract change; behaviour-neutral and covered by tests. |
| 26 | `immutable-states` | Optimization / High | `SafeReceiptToken.vault` | Same as #25. |

## Deferred fixes

The following are recommended for the next contract change. Each needs a test and an entry in
`docs/contract-changes.md`:

1. Zero-address checks in `QuantbitSafe.initialize` and the `SafeReceiptToken` constructor.
2. `immutable` for `SafeReceiptToken.vault` and `_decimals`.
3. Constructor parameter rename (`name_`, `symbol_`) to remove shadowing.

No finding suggests a fund-loss path under the stated trust model. The highest-value review area for
an auditor remains the OTP/commit interaction: a proof is only as safe as the commit that binds it,
and H0 must never be usable outside `rechargeChain`.
