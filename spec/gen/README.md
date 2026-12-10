# Vector generator

`spec/vectors/` is generated. Do not edit it by hand.

```bash
npm ci
npm run gen:vectors     # writes spec/vectors
npm run check:vectors   # fails if the committed files differ
npm run verify:backups  # derives, decrypts and checks every backup vector
```

`check:vectors` is enforced in CI (`.github/workflows/vectors.yml`). A vector change must be intentional and reviewed, because web and desktop clients depend on these bytes.

## Contents

| File | What it pins |
|---|---|
| `otp-chain.json` | Five seeds with H0, H1, H99 and H100 (`keccak^i(seed)`, depth 100) |
| `commit-hashes.json` | The exact commit hash for every action type, using `abi.encode` |
| `eip712.json` | Voucher domain, types, digest and signature from a public test key |
| `backup-v1.json` | Three backup cases with passphrase, salt, nonce, derived key, AAD and ciphertext |
| `storage-layout.json` | `forge inspect QuantbitSafe storageLayout`; the OTP head is slot 1 |

## Dependencies

- `viem` — keccak, ABI encoding, EIP-712 hashing and signing.
- `hash-wasm` — Argon2id (memory 65536 KiB, iterations 3, parallelism 1, 32-byte key).
- `@noble/ciphers` — XChaCha20-Poly1305 (24-byte nonce, 16-byte tag).

The generator is deterministic. It must be run with the Foundry toolchain installed, because the storage layout comes from `forge inspect`.
