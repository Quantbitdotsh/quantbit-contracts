# Tests and coverage

Command: `forge test -vv` and `forge coverage --report summary`, Foundry 1.10.1, solc 0.8.34,
optimizer 999 runs.

## Result

```
Ran 12 test suites: 103 tests passed, 0 failed, 0 skipped
```

| File | % Lines | % Statements | % Branches | % Funcs |
|---|---|---|---|---|
| `src/QuantbitSafe.sol` | 95.73% | 97.48% | 84.72% | 96.15% |
| `src/QuantbitSafeFactory.sol` | 100.00% | 100.00% | 100.00% | 100.00% |
| `src/SafeReceiptToken.sol` | 100.00% | 100.00% | 100.00% | 100.00% |
| **Total (src)** | **96.16%** | **96.94%** | **87.64%** | **95.65%** |

`script/Deploy.s.sol` is 0% by design; scripts are out of scope. Uncovered branches are mostly
defensive `try/catch` fallbacks for tokens that do not implement `name`, `symbol` or `decimals`,
which the mock token always implements.

## Suites

| Suite | Focus |
|---|---|
| `QuantbitSafeCore.t.sol` | Factory create, initialize guards, owner-only actions, commit rules, `getSafe`/`hasSafe` |
| `QuantbitSafeTransfer.t.sol` | Commit-reveal transfer, proof binding, recharge (including H0), expiry, wrong proof |
| `QuantbitSafeAccounting.t.sol` | Receipt supply, deposits, withdrawals, multiple tokens, fee-on-transfer delta, 18-decimal underlying |
| `QuantbitSafeAir.t.sol` | Air-budget funding, vouchers, EIP-712 digest, nonce replay, expiry, wrong signer |
| `QuantbitSafeEmergency.t.sol` | 180-day delay, receipt burn, budget clear, available-at view |
| `QuantbitSafeReplay.t.sol` | Used-proof reuse, calldata observation, attacker with proof, fuzz |
| `QuantbitSafeIsolation.t.sol` | One token cannot affect another; emergency only drains listed tokens |
| `QuantbitSafeFlow.t.sol` | Full lifecycle |
| `QuantbitSafeFactory.t.sol` | Clone creation, one Safe per owner, implementation checks |
| `SafeReceiptToken.t.sol` | Non-transferability, vault-only mint/burn, metadata, decimals |
| `VectorConsistency.t.sol` | Commit-hash vectors match the contract helpers; EIP-712 vector |
| `QuantbitSafeInvariant.t.sol` | 64 runs × 64 depth conservation invariants |

## Fuzz and invariants

- `testFuzz_UsedProofCannotBeReused(uint96)` — a spent proof cannot be committed and revealed again
  for a different amount.
- `invariant_ReceiptSupplyPlusAirEqualsVaultBalance`
- `invariant_AirBudgetNeverExceedsVaultBalance`
- `invariant_ReceiptSupplyMatchesOwnerBalance`

The handler exercises deposits, withdrawals, transfers, air-budget funding/reclaim and emergency
exits through the real commit-reveal path, so the invariants cover the state machine, not only
arithmetic.

## Shared vectors

`npm run check:vectors` regenerates and compares:
`spec/vectors/commit-hashes.json`, `spec/vectors/otp-chain.json`, `spec/vectors/eip712.json`,
`spec/vectors/backup-v1.json`, `spec/vectors/storage-layout.json`. `npm run verify:backups` checks
the Backup v1 KDF and AEAD against the reference implementation. CI runs both.

## Gaps

- No formal verification.
- No fork test against the live testnet (not deployed yet).
- The script and the export tool are not covered; they are exercised in the dry run only.
- Gas snapshots are not part of the gate.
