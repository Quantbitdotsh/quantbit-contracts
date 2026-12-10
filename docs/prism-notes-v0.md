# Prism Notes v0 — design

Status: **Research. Design only.** No contract code until the owner approves this document.
Classical cryptography (ECDSA/EIP-712) in v0. Not post-quantum; the hybrid identity signature is the
target suite, not the current implementation.

## Problem

Settlement transfers need a gateway. Two people with no connectivity at all cannot wait for one.
Prism Notes let a funded escrow issue bearer notes offline; the recipient verifies and accepts
instantly, and the escrow bounds the worst case.

## Goals

- Instant, connection-free payment between two devices.
- A recipient can verify a note offline: signature, escrow certificate, cap, expiry, sequence.
- The recipient's maximum loss is visible before accepting and is bounded by the escrow.
- Double-spend is provable on-chain, and honest recipients are paid before the cheater's remainder
  is forfeited.

## Non-goals

- No unlimited amounts; a note is capped by the escrow.
- No anonymity claims for redemption; the recipient address is visible on-chain.
- No post-quantum note signature in v0.
- Not a replacement for the OTP second factor on the Safe; the escrow funding action still uses it.

## Actors

| Actor | Role |
|---|---|
| Safe owner | Funds the escrow through a Safe action; can reclaim the remainder after expiry. |
| Note signer | A key that signs notes. Separate from the wallet key (see below). |
| Recipient | Holds a note offline, verifies it, redeems it later. |
| Fraud prover | Anyone holding two notes with the same sequence. |

## Escrow lifecycle

1. **Create.** The Safe calls the escrow factory with `token`, `cap`, `expiry`, `noteSigner` and a
   `claimWindow`. The escrow is owned by the Safe.
2. **Fund.** The Safe moves `cap` of `token` into the escrow through a commit-reveal Safe action
   (a new action type, so the OTP proof binds to it). The escrow holds the full cap, which is what
   bounds honest payouts.
3. **Issue (offline).** The note signer signs notes against the escrow. No chain interaction.
4. **Redeem.** A recipient submits the note to the escrow; the escrow pays `amount` and marks the
   sequence used.
5. **Reclaim.** After `expiry`, the Safe reclaims `balance - redeemed`. If a fraud proof is open,
   reclaim waits for the claim window to close.
6. **Fraud.** A duplicate sequence freezes the escrow into a claim window; honest notes redeem
   first; the unclaimed remainder is forfeited.

## Escrow certificate

A small document the Safe owner signs (EIP-712) and the recipient stores with the note:

```
{
  chainId, escrow, token, cap, expiry, noteSigner, createdAt
}
```

Offline verification trusts this certificate plus the note signature. The recipient can refresh it
from chain state when online (the escrow exposes the same fields).

## Note format

EIP-712 typed data, domain `{name: "QuantbitPrismNote", version: "0", chainId, verifyingContract: escrow}`:

```
Note {
  bytes32 escrowId,
  address recipient,
  address token,
  uint256 amount,
  uint64  sequence,
  uint64  expiry,
  bytes32 memoHash
}
```

- `recipient` binds the note; the escrow pays only that address.
- `sequence` is monotonic per escrow and starts at 1.
- `expiry <= escrow.expiry`. A note presented after expiry is invalid.
- `memoHash` commits to an optional encrypted memo delivered out of band (same content as a Shield
  Wrap inner layer); the memo itself never goes on-chain.
- The signature is a 65-byte ECDSA signature by `noteSigner`.

## Note-signing key

Recommendation: **a separate key per escrow**, generated on the device and sealed with DPAPI next
to the wallet key, never derived from it.

| Option | Trade-off |
|---|---|
| Separate key (recommended) | A compromised note key can only issue notes up to the escrow cap and expiry; the wallet key never leaves the vault. One more secret to back up. |
| Derived from the wallet key | One backup, but any device that can sign notes can also sign wallet transactions, and rotation is coupled. |
| Same as the wallet key | Simplest, worst blast radius. Rejected. |

The escrow stores only the note signer's address. Rotating the signer requires a new escrow; v0
does not support in-place rotation.

Backup: the note key is included in `Quantbit Safe Backup v2` (a future format). Until then it is
sealed separately and the UI must warn that losing it makes unredeemed notes unspendable but does
not touch the Safe balance.

## Offline verification (recipient)

The recipient device checks, in order:

1. The certificate signature and that `escrow`, `token`, `cap`, `expiry`, `noteSigner` match the note.
2. `chainId` is the expected network and `now < expiry <= escrow.expiry`.
3. The note signature recovers `noteSigner`.
4. `recipient` equals the accepting address.
5. `amount > 0` and `amount <= cap`.
6. The sequence is not already seen for this escrow. A sequence lower than the highest seen is
   allowed but flagged (offline notes can arrive out of order).
7. Worst-case loss shown before accepting: `min(amount, cap - knownRedeemed)`, with the caveat that
   `knownRedeemed` may be stale offline.

Acceptance is local and reversible until redemption. The UI must not say "settled"; it says
**Accepted offline — redeemable up to the escrow cap**.

## Redemption

```
redeem(Note note, bytes signature)
```

The escrow verifies the certificate fields, signature, expiry, `msg.sender == note.recipient`,
`sequence` unused, `amount <= balance`, then marks the sequence used and transfers `amount`.
Redemption is the only point where a note becomes settled. Redemption is permissionless in the sense
that only the bound recipient can trigger it, and anyone may pay the gas for them if the escrow
supports a relayer; v0 requires the recipient to send it.

## Fraud proof

```
proveFraud(Note a, bytes sigA, Note b, bytes sigB)
```

- Both notes must verify against `noteSigner`, share `escrowId` and `sequence`, and differ in
  `amount` or `recipient` (otherwise it is the same note).
- On success the escrow enters `FRAUD` and records `fraudSequence`. Redemptions of notes with other
  sequences continue during `claimWindow` (honest recipients first).
- Notes with the disputed sequence cannot be redeemed; whichever note was paid first, if any, is
  already recorded.
- After `claimWindow`, the unclaimed remainder is paid to the fraud prover as a bounty, capped by
  the remaining balance. The Safe cannot reclaim it. The cheater's unclaimed remainder is forfeited,
  matching the whitepaper.
- If no honest notes remain, the prover receives the remainder.

Open design risk: a griefer can prove fraud on a self-created duplicate to freeze the escrow and
claim the remainder after the window, denying later honest notes. Mitigation: the claim window must
be long enough for honest holders to redeem, and the UI should redeem any received note promptly.
Alternative: pay the prover only the amount that would otherwise return to the Safe, and return the
rest to the Safe after the window. This needs an owner decision.

## Proposed contract surface (not implemented)

| Function | Purpose |
|---|---|
| `createEscrow(token, cap, expiry, noteSigner, claimWindow)` | Called by the Safe; deploys/records an escrow |
| `fundEscrow(bytes32 escrowId)` | Safe action; moves `cap` into the escrow |
| `redeem(...)` | Recipient payout |
| `proveFraud(...)` | Freeze + bounty |
| `reclaim(bytes32 escrowId)` | Safe, after expiry and no open fraud |
| `escrowCertificate(bytes32 escrowId)` | View for offline refresh |

Safe action hashes gain `fundPrismNotes` and `reclaimPrismNotes` with their own action constants,
following the existing commit-reveal pattern.

## Threat model and limits

| Threat | Mitigation | Residual |
|---|---|---|
| Double-spend offline | Sequence + fraud proof + escrow cap | Recipient can lose up to the note amount if the signer cheats and the escrow is drained by earlier notes |
| Stolen note key | Separate key, per-escrow cap/expiry | Attacker can issue notes up to the remaining cap |
| Replay after redemption | On-chain used-sequence record | None on-chain; off-chain duplicates are a fraud proof |
| Clock manipulation | `now < expiry` checked against device time; UI warns | A recipient with a wrong clock may accept an expired note; the escrow rejects it |
| Censorship at redemption | Redemption is direct to the escrow | Requires a connection eventually |
| Post-quantum | None in v0 | Classical ECDSA/EIP-712 |

## Open questions (owner decisions)

1. **Claim window length** and whether the prover bounty comes from the remainder or only from the
   amount that would otherwise return to the Safe.
2. **Note key backup**: extend `Quantbit Safe Backup` to v2 now, or ship the key separately first?
3. **Recipient address type**: EOA only in v0, or also a Safe (which needs a different payout path)?
4. **Escrow granularity**: one escrow per token per Safe, or one per payment session?
5. **Relayer**: allow a third party to submit `redeem` for a recipient who is offline, or keep it
   recipient-only?
6. **Sequence export**: should the recipient publish the highest seen sequence to the escrow to make
   fraud detection cheaper? It leaks activity.
7. **Quantum path**: replace ECDSA with the hybrid identity signature when QB-PQ1 ships; the note
   format would need a version bump and a new escrow.

## Approval

This document is the B10 gate. No Solidity, vectors or client code are written until the owner
approves the design (and, per the current plan, contract work resumes after the deferred phase).
