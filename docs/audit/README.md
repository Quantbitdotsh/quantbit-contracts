# Quantbit value layer — audit package

Prepared 2026-12-11 for the B11 gate. **Testnet only. Not audited. No production deployment.**

| File | Contents |
|---|---|
| [scope.md](scope.md) | Files, commit, compiler, dependencies, out of scope |
| [architecture.md](architecture.md) | Contracts, roles, flows, storage, invariants |
| [threat-model.md](threat-model.md) | Assets, actors, threats, mitigations, residual risk |
| [limitations.md](limitations.md) | Known limitations the auditor and users must see |
| [design-changes.md](design-changes.md) | Every change from the upstream base and why |
| [tests-coverage.md](tests-coverage.md) | Test inventory, fuzz/invariant runs, coverage |
| [slither.md](slither.md) | Static-analysis findings and disposition |
| [deployments.md](deployments.md) | Testnet addresses (pending) and deploy commands |

## Snapshot

| Item | Value |
|---|---|
| Repository | `Quantbitdotsh/quantbit-contracts` |
| Commit | `f9b3818` (B3 vectors merged; B10 design is docs-only) |
| Solidity | `0.8.34`, optimizer on, 999 runs, `evm_version = paris` |
| Framework | Foundry 1.10.1 |
| OpenZeppelin | 5.7.0 (vendored under `lib/`) |
| Tests | 103 passing (12 suites, 3 invariants, fuzz) |
| Coverage | 96.16% lines, 96.94% statements, 87.64% branches, 95.65% functions |
| Static analysis | Slither 0.11.6, 102 detectors, 26 findings after excluding `lib/`, `test/`, `script/` |
| Deployment | Robinhood Chain Testnet 46630: **not deployed** (faucet ETH pending) |
| Mainnet | Never touched |

## Reproduce

```bash
forge build
forge test -vv
forge coverage --report summary
python -m slither . --compile-force-framework foundry \
  --filter-paths "test/|script/" --exclude-dependencies \
  --json docs/audit/slither-report.json
npm run verify:backups    # shared vectors and Backup v1
```

## Disposition

No contract behaviour changed in this package: the owner deferred contract work after B9. Every
Slither finding is documented in [slither.md](slither.md) with a recommendation for the next
contract change. The audit scope is the code at the commit above, not a later branch.
