# Known limitations

These are deliberate for the testnet pilot. They must stay visible in status copy and UI.

## Cryptographic

1. **Classical account signature.** The Safe owner signs with ECDSA (secp256k1). The OTP chain is
   hash-based but does not replace the account signature. There is no post-quantum guarantee.
2. **Classical backup.** `Quantbit Safe Backup v1` uses Argon2id (64 MiB, 3 iterations, 1 lane) and
   XChaCha20-Poly1305. It is not hybrid-sealed; a copy taken today could be opened by a future
   quantum computer if the passphrase is weak.
3. **Hash-based second factor only.** The OTP chain proves possession of a seed; it is not a
   signature scheme and does not authenticate the destination beyond the commit hash.
4. **No post-quantum transport.** Shield Wrap v0 uses NIP-44 (X25519 + ChaCha20). The whitepaper
   marks the hybrid suite as in development.

## Protocol

5. **99 actions per seed.** `H0` is reserved for recharge, so a seed authorises 99 fund moves;
   recharge requires an on-chain commit-reveal and a new backup.
6. **Commit window.** A reveal must land after at least 1 second and within 600 seconds. A delayed
   or censored reveal expires and the action must be re-committed (a new proof is not needed until
   the reveal consumes it, but the commit is lost).
7. **Voucher path is one-factor.** Air-budget vouchers are authorised by the owner's EIP-712
   signature alone. The OTP proof does not participate. This path is testnet-only and is slated to
   be replaced by Prism Notes.
8. **Emergency path is one-factor.** After 180 days of inactivity the wallet key alone can exit. The
   OTP chain cannot stop it. This is shown in the UI and whitepaper, not hidden.
9. **Receipt tokens are non-transferable.** Only the vault can mint or burn; transfers and approvals
   revert. A receipt balance is a claim on the vault, not a tradable token.
10. **No upgradeability.** Contracts are immutable clones; a bug requires a new deployment and a
    migration. There is no pause or admin key.
11. **One Safe per address.** A second `createSafe` from the same address reverts; a lost wallet key
    plus no backup means the emergency path is the only exit.
12. **Token assumptions.** Rebasing tokens and tokens that block transfers can break accounting for
    that token; other tokens are isolated. Fee-on-transfer deposits mint the received amount.

## Operations

13. **Not audited.** This package prepares an audit; it is not an audit report. Do not describe the
    contracts as audited.
14. **Testnet only.** No mainnet deployment. Chain id 46630 only; chain id 4663 requires a separate
    review and deploy.
15. **Deployer centralisation.** The deployer key funds and deploys the factory. It has no ongoing
    privileges after deployment.
16. **RPC dependency.** Clients need a JSON-RPC endpoint; the public testnet endpoint can be
    unavailable or rate-limited.

## Prism Notes

17. **Research only.** No contract code. The design lists seven owner decisions and a known griefing
    risk in the fraud-proof bounty.
