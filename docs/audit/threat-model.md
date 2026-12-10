# Threat model

## Assets

- Underlying ERC20 balances held by each Safe.
- Receipt balances (claim on the Safe's underlying) and air-budget balances.
- The OTP seed (off-chain) and the wallet private key (off-chain).
- Voucher integrity: only owner-signed vouchers may be claimed.

## Actors and trust

| Actor | Trust |
|---|---|
| Safe owner | Trusted for its own funds; a compromised owner key is the top risk |
| Recipient | Untrusted; receives receipt balances or voucher payouts |
| Voucher claimer | Untrusted; must present an owner signature and unused nonce |
| Token contract | Untrusted; can lie about decimals/name or reenter |
| Factory / clone | Trusted code; no admin keys, no upgradeability |
| RPC / chain | Trusted for liveness and ordering; transactions can be censored or reordered |
| Relay / gateway | Untrusted for confidentiality; cannot spend, only broadcast owner-signed transactions |

## Threats

| # | Threat | Mitigation | Residual |
|---|---|---|---|
| 1 | Stolen wallet key | OTP proof required for every fund move; commit binds the proof to the action and parameters | Attacker who also observes a proof in the mempool can race with the same proof, but only for the same committed action. H0 is reserved for recharge. |
| 2 | Proof replay across actions | Commit hash includes the action type, proof and all parameters; commit is single-use | None found |
| 3 | Proof replay after use | `_consumeProof` stores the proof as the head; old proofs fail | None found |
| 4 | Mempool front-running | Two-step commit-reveal; the reveal binds to the committed hash | A miner can delay; a reveal expires after 600 s |
| 5 | Voucher replay | EIP-712 domain includes chain id; nonce marked used; deadline | Voucher path is one-factor: the owner key alone authorises it |
| 6 | Malicious token | `SafeERC20`, balance-delta accounting on deposit, receipt token per token | A token that blocks transfers can lock its own accounting; other tokens are isolated |
| 7 | Reentrancy | `nonReentrant` on the emergency exit; state (action used, proof head, receipt balances) updated before external calls in the value path | Residue: a malicious token can reenter other public functions, but every fund move still needs an owner commit and a valid proof |
| 8 | Timestamp manipulation | Windows are 1 s / 600 s / 180 days; no randomness uses timestamps | Miner drift of a few seconds is tolerated by design |
| 9 | Safe takeover via clone init | Factory calls `initialize` in the same transaction; `initialized` guard; one Safe per address | Direct clone initialization is impossible via the factory; a zero owner is not checked (see Slither finding 6) |
| 10 | Emergency path abuse | 180-day inactivity delay, owner-only, burns receipt supply before withdrawal | One-factor by design; documented in UI and whitepaper |
| 11 | Fee-on-transfer tokens | Deposit mints the measured balance delta | Receipt amount may differ from the requested amount; events report the received amount |
| 12 | Quantum attacker | None for the account signature; OTP chain is hash-based but the wallet is ECDSA | Explicitly out of scope until a hybrid account scheme ships |
| 13 | Off-chain seed leak | Seed never leaves the device; backups are Argon2id + XChaCha20-Poly1305 | A stolen backup plus passphrase allows note issuance/recharge |
| 14 | Relay/gateway censorship | Any gateway can broadcast; the envelope is self-contained | Liveness depends on finding a gateway |
| 15 | Malicious gateway | Only broadcasts owner-signed transactions; target allowlist; receipts are advisory | A gateway can withhold a receipt; the chain is the source of truth |

## Out-of-scope threats

- Consensus-level attacks on Robinhood Chain.
- Compromise of the user's operating system or DPAPI.
- Social engineering of the owner.
- Post-quantum attacks on ECDSA or EIP-712.
- Prism Notes double-spend: design only, not implemented.

## Security assumptions

1. Keccak256 and ECDSA are secure in the classical model.
2. The owner keeps the backup file and passphrase separate from the device.
3. The OTP seed has 256 bits of entropy from a CSPRNG.
4. Block timestamps advance monotonically enough for 1-second waits.
5. The deployer deploys the audited commit and publishes the address.
