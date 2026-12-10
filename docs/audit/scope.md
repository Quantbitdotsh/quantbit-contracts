# Scope

## In scope

| File | Lines | Purpose |
|---|---|---|
| `src/QuantbitSafe.sol` | ~345 | Per-owner vault: OTP hash-chain second factor, commit-reveal actions, receipt-token accounting, air-budget vouchers, emergency exit |
| `src/QuantbitSafeFactory.sol` | ~40 | One clone per owner, implementation deployed once |
| `src/SafeReceiptToken.sol` | ~40 | Non-transferable receipt token minted/burned only by its vault |

Dependencies in scope for behaviour: OpenZeppelin 5.7.0 `ERC20`, `SafeERC20`, `ReentrancyGuard`,
`ECDSA`, `EIP712`, `Clones` (vendored, unmodified).

## Out of scope

- The website dApp (`quantbit-web`), desktop client (`quantbit-desktop`), relay configuration
  (`quantbit-relay`), and the off-chain simulation.
- Prism Notes: design only (`docs/prism-notes-v0.md`), no code.
- The upstream Qryptum repository and any code not merged into this repository.
- Deployment scripts (`script/`) are tooling, not audited protocol code.
- Robinhood Chain itself, the JSON-RPC providers, and the token contracts users deposit.

## Commit and build

- Commit: `f9b3818` on `main`.
- Solc `0.8.34`, optimizer enabled with 999 runs, `paris` EVM target.
- `forge build` and `forge test` are reproducible from a clean `npm ci`-free checkout; Foundry
  vendors dependencies under `lib/`.

## Deployment status

No testnet or mainnet deployment exists at this commit. The deployer address and the exact
commands are in [deployments.md](deployments.md). Any later deployment must repeat the full test,
coverage and static-analysis suite against the deployed commit.
