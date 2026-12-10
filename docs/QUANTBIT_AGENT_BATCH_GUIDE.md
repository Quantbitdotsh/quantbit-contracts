# Quantbit Value Layer — Panduan Batch untuk AI Coding Agent

> Pelengkap `QUANTBIT_VALUE_LAYER_PLAN.md`. File ini menggantikan bagian rencana yang menyebut Sepolia: **chain target sekarang Robinhood Chain** (testnet `46630` → mainnet `4663`).
> Penjelasan dalam Bahasa Indonesia. Prompt dalam bahasa Inggris (sesuai konvensi repo dan aturan "frontend full English").

---

## A. Goals

**Goal utama:** Quantbit punya Value Layer yang benar-benar berjalan — sebuah vault on-chain (Quantbit Safe) dengan faktor kedua berbasis hash, bisa dipakai dari website (dApp) dan aplikasi desktop, dan transaksinya bisa ditandatangani offline lalu dibawa lewat relay ke gateway.

**Hasil akhir yang terlihat:**
1. Kontrak Quantbit Safe terverifikasi di Robinhood Chain Testnet (lalu mainnet setelah audit).
2. `quantbit.sh/app` — dApp untuk membuat Safe, setor, transfer, tarik.
3. Quantbit Desktop v0.3.0 — Vault di aplikasi Windows, memakai seed yang sama.
4. Shield Wrap: transaksi ditandatangani offline di desktop, dikirim via relay, disiarkan oleh gateway.
5. Website + whitepaper v1.1 memperlihatkan status setiap fitur dengan jujur.

**Prinsip yang tidak boleh dilanggar di batch mana pun:**
- Tidak ada server yang wajib untuk operasi vault. Seed OTP tidak pernah dikirim ke server.
- Seed OTP = 32 byte acak dari device, bukan password pendek.
- UI dan copy hanya mengklaim apa yang sudah diimplementasi dan diuji.
- Nama/merek Qryptum tidak dipakai di kode, UI, atau copy. Notice MIT dipertahankan di repo.
- Tidak ada private key asli atau dana asli di agent, test, atau commit.

---

## B. Peta repo & infrastruktur

| Repo | Status | Isi |
|---|---|---|
| `Quantbitdotsh/quantbit-contracts` | **baru** | Kontrak Solidity (Foundry), ABI, alamat deployment, spec & test vector bersama |
| repo website Anda (mis. `quantbit-web`) | ada | Next.js di Vercel — tambah section Value Layer, whitepaper v1.1, dan dApp di `/app` |
| `Quantbitdotsh/quantbit-desktop` | ada | Modul `valueCore` (Kotlin) + layar Vault |
| `Quantbitdotsh/quantbit-relay` | **baru** | Konfigurasi relay Nostr-compatible untuk Shield Wrap (deploy di Railway/VPS) |
| `Quantbitdotsh/quantbit-android` | ada | Nanti (setelah desktop stabil) |

**Infrastruktur yang dibutuhkan — dan yang tidak:**

| Kebutuhan | Perlu? | Dipakai di batch |
|---|---|---|
| Vercel (website + dApp) | Ya, sudah ada | B4–B6 |
| RPC provider (Alchemy/dRPC) untuk Robinhood Chain | Ya. Public RPC ada tapi dibatasi rate. API key disembunyikan di route server Next.js. | B5+ |
| Wallet deployer testnet + ETH testnet dari faucet | Ya | B2 |
| GitHub CLI login + izin push untuk agent | Ya | semua |
| **Database (Postgres)** | **Tidak di awal.** State vault ada on-chain; riwayat dibaca dari event log via RPC. Indexer baru dipertimbangkan kalau `eth_getLogs` terlalu lambat. | — |
| **Railway / VPS** | Ya, **hanya untuk relay** (relay punya storage sendiri, tidak butuh Postgres) | B9 |
| Auditor independen | Ya, sebelum mainnet | B11 |

**Struktur "single source of truth":** `quantbit-contracts` memegang `abi/`, `deployments/46630.json`, dan `spec/vectors/*.json`. Web dan desktop menyalinnya dengan skrip `sync-spec` (bukan menulis ulang alamat atau ABI dengan tangan).

---

## C. Cara memakai panduan ini

1. Kerjakan batch **berurutan**. Jangan mulai batch berikutnya sebelum checklist "Cek sebelum lanjut" hijau.
2. Satu batch bisa butuh beberapa sesi agent. Kalau agent kehabisan konteks, mulai sesi baru dengan **Session Preamble** + "Continue batch Bx from the last commit; read the PR description for progress."
3. Setiap batch dikerjakan di branch sendiri dan berakhir dengan **Pull Request**. Anda review dan merge sendiri.
4. Tempel **Session Preamble** di awal setiap sesi, lalu prompt batch.

### Session Preamble (tempel di awal setiap sesi)

```
You are working on Quantbit, a post-quantum P2P messenger and value-transfer project.
Before doing anything:
1. Read AGENTS.md and every file in docs/ that this prompt names.
2. Restate in 5 bullet points what you will do and what you will not do in this session.
Rules for this session:
- Work on the branch named in the batch prompt. Small conventional commits. Push the branch and open a PR at the end; never push to main.
- Write failing tests first, then the implementation.
- Never commit secrets, private keys, .env files or RPC API keys. Use .env.example with placeholders.
- Never use real funds, mainnet keys or personal data. Testnet and synthetic fixtures only.
- Do not use the names Qryptum, QryptSafe, QryptAir or QRYPT in code, UI or copy. Keep upstream MIT notices in THIRD_PARTY_NOTICES.md.
- Do not claim features, security properties or post-quantum protection that are not implemented and tested.
- If something in the prompt is unclear or conflicts with AGENTS.md, stop and ask instead of guessing.
End every session with a report: what changed (files), test results (exact command and output summary), what is left, open questions, PR link.
```

---

## D. Batch

### B0 — Fondasi & keputusan

**Tujuan:** semua repo siap, keputusan tertulis, agent punya konteks yang sama.

**Yang Anda kerjakan sendiri (tidak lewat agent):**
- Buat repo `quantbit-contracts` dan `quantbit-relay` di org `Quantbitdotsh`.
- Login `gh auth login` di mesin agent; pastikan agent bisa push branch dan membuat PR.
- Buat akun Alchemy (atau dRPC), buat app Robinhood Chain Testnet, simpan API key.
- Buat wallet deployer **khusus testnet**, isi ETH testnet dari faucet Robinhood Chain.
- Salin `QRYPTUM_RESEARCH_v2.md`, `QUANTBIT_VALUE_LAYER_PLAN.md`, dan file ini ke `docs/` di ketiga repo.

**Prompt (repo `quantbit-contracts`, branch `chore/b0-foundation`):**
```
Read docs/QUANTBIT_VALUE_LAYER_PLAN.md, docs/QUANTBIT_AGENT_BATCH_GUIDE.md and docs/QRYPTUM_RESEARCH_v2.md.
Create the project foundation for quantbit-contracts:
1. AGENTS.md for this repo: purpose, Foundry commands, the rules from section A of the batch guide, how deployments/, abi/ and spec/ are the single source of truth for the web and desktop clients.
2. docs/value-layer-spec.md with these sections, filled from the plan and the research doc:
   - Target chains: Robinhood Chain Testnet (46630) for development, Robinhood Chain mainnet (4663) only after audit.
   - Component names: QuantbitSafe, QuantbitSafeFactory, SafeReceiptToken (symbol prefix "qb").
   - Contract functions (initial list ported from the upstream mainnet contracts, with the planned changes from plan section 3 marked as TODO).
   - OTP seed: 32 random bytes, chain depth 100, head = keccak^100(seed), seed never leaves the device unencrypted and is never sent to any server.
   - Backup format: placeholder section, to be defined in B3.
   - Status table: every capability with status Specified.
3. README.md (English), LICENSE (MIT), THIRD_PARTY_NOTICES.md with the upstream MIT notice for the vault design, .gitignore, .env.example (RPC_URL_46630, DEPLOYER_PRIVATE_KEY, EXPLORER_API_KEY as empty placeholders).
No Solidity code in this batch. Open a PR.
```

**Prompt (repo `quantbit-desktop`, branch `chore/b0-agents-value-layer`):**
```
Read docs/QUANTBIT_VALUE_LAYER_PLAN.md section 6.1 and docs/QUANTBIT_AGENT_BATCH_GUIDE.md section A.
Append a "Value layer" section to AGENTS.md using the text from plan section 6.1, but replace every mention of Sepolia with Robinhood Chain Testnet (chain id 46630). Do not change any code. Open a PR.
```

**Prompt (repo website, branch `chore/b0-agents-value-layer`):**
```
Read docs/QUANTBIT_AGENT_BATCH_GUIDE.md section A and B.
Inspect this Next.js repo and write docs/site-map.md: every route, every home page section with its component file, where copy lives, how the whitepaper page is rendered (markdown file or components), the styling system, and the deploy setup. Then append a "Value layer and dApp" section to AGENTS.md: the dApp will live under /app, wallet and chain logic must stay out of marketing components, RPC API keys are only read in server route handlers, and copy must match the status table in docs/value-layer-spec.md. No feature work. Open a PR.
```

**Cek sebelum lanjut:** tiga PR merged; `docs/value-layer-spec.md` sudah Anda baca dan setujui; `docs/site-map.md` akurat.

---

### B1 — Kontrak: fork & port test

**Tujuan:** kontrak upstream berjalan di repo Anda dengan test yang setara, **belum ada perubahan logika**.

**Prompt (`quantbit-contracts`, branch `feat/b1-fork-contracts`):**
```
Read AGENTS.md, docs/value-layer-spec.md and docs/QRYPTUM_RESEARCH_v2.md sections 4 and 5.
1. Set up Foundry with OpenZeppelin contracts v5 and solc 0.8.34 (optimizer runs 999, evm paris) to match upstream.
2. Copy QryptSafe.sol, QryptSafeFactory.sol and ShieldToken.sol from
   https://github.com/Qryptumorg/contracts/tree/main/contracts-mainnet/contracts
   Rename contracts, files, events and revert strings to QuantbitSafe, QuantbitSafeFactory and SafeReceiptToken. Receipt token names use the prefix "qb". Keep the MIT header. Do not change any logic.
3. Port the behaviour covered by upstream test/QryptSafeV6.test.js into Foundry tests (one test file per contract plus an end-to-end flow test). Add a MockERC20 with 6 and 18 decimals.
4. Add a test helper that builds an OTP chain from a seed (keccak^n) so tests can consume proofs in order.
All tests must pass. In the PR description, list every upstream test and the Foundry test that covers it, and anything that could not be ported.
```

**Cek sebelum lanjut:** `forge test` hijau; tabel pemetaan test di PR lengkap; `git diff` terhadap upstream hanya berisi rename.

---

### B2 — Kontrak: hardening & deploy testnet

**Tujuan:** tutup celah desain (plan §3), sesuaikan dengan Robinhood Chain, deploy dan verifikasi di testnet, ekspor artefak.

**Catatan penting untuk Robinhood Chain:** ini Arbitrum Orbit L2. Di chain Arbitrum, `block.number` di dalam kontrak **tidak** sama dengan nomor blok L2 (mengikuti blok chain induk). Kontrak upstream memakai `block.number` untuk jeda commit-reveal dan `EMERGENCY_DELAY_BLOCKS`. Agent harus memverifikasi perilaku ini di dokumentasi Arbitrum dan beralih ke `block.timestamp` untuk semua jeda waktu.

**Prompt 1 (`quantbit-contracts`, branch `feat/b2-hardening`):**
```
Read AGENTS.md, docs/value-layer-spec.md and docs/QUANTBIT_VALUE_LAYER_PLAN.md section 3.
Apply these changes one at a time. For each: write failing tests first, implement, keep all other tests green, and document the change in docs/contract-changes.md (problem, change, test names).
1. Bind every OTP proof to one action. Any function that moves funds or changes the chain head must use a commit then reveal pattern where the commit hash includes the proof, an action type, and all parameters, so a proof committed for one action cannot be used for any other action or parameters.
2. Recharge: make rechargeChain follow the same commit then reveal rule and consume the proof.
3. Time: Robinhood Chain is an Arbitrum Orbit chain. Check the Arbitrum documentation for how block.number behaves in contracts there, record what you find with the link in docs/contract-changes.md, and replace every block-number delay (commit wait, commit expiry, emergency delay) with block.timestamp-based delays. Emergency delay: 180 days.
4. Air budget (the offline voucher budget): leave the voucher logic as is for now but add a clear NatSpec warning that voucher claims are authorised by the owner signature alone; Prism Notes in a later batch will replace it.
5. Add invariant/fuzz tests: total receipt-token supply per asset equals the asset balance held for the owner minus the air budget; a used proof can never be accepted again.
Update the status table in docs/value-layer-spec.md. Open a PR.
```

**Prompt 2 (`quantbit-contracts`, branch `feat/b2-deploy-testnet`, setelah Prompt 1 merged):**
```
Read AGENTS.md and docs/value-layer-spec.md.
1. Write a Foundry deploy script for QuantbitSafeFactory that reads RPC_URL_46630 and DEPLOYER_PRIVATE_KEY from the environment. Never print the key.
2. Find out from the official Robinhood Chain docs which verification method the testnet explorer supports (Blockscout API or Etherscan-compatible) and add a verify script for it. Put the docs link in docs/deployments.md.
3. Add a script that exports, after deployment: abi/*.json for every public contract, deployments/46630.json (factory address, implementation address, deploy block, tx hash, compiler settings, git commit).
4. Do not run the deployment yourself. Print the exact commands I should run and stop.
Open a PR.
```

**Yang Anda kerjakan:** jalankan perintah deploy yang diberikan agent dengan kunci deployer testnet Anda, lalu minta agent mengekspor artefak dan commit `deployments/46630.json` + `abi/`.

**Cek sebelum lanjut:** semua test + fuzz hijau; kontrak terverifikasi di explorer testnet; `docs/contract-changes.md` bisa Anda pahami; artefak ter-commit.

---

### B3 — Spec bersama & test vector

**Tujuan:** web (TypeScript) dan desktop (Kotlin) menghasilkan byte yang **identik**. Ini mencegah bug paling mahal: seed yang dibuat di web tidak bisa dipakai di desktop.

**Prompt (`quantbit-contracts`, branch `feat/b3-spec-vectors`):**
```
Read AGENTS.md, docs/value-layer-spec.md and docs/contract-changes.md.
Define the client-side protocol in docs/value-layer-spec.md and generate test vectors in spec/vectors/ using a small TypeScript script (viem) under spec/gen/:
1. OTP chain: seed (32 bytes) -> H0 = seed, Hn = keccak^n(seed), head = H100. Proof order H99 down to H1; H0 is reserved for recharge. Vectors: 5 seeds with H0, H1, H99, H100.
2. Commit hashes for every action defined in B2, exactly as the contract computes them. Vectors for each action type.
3. EIP-712 typed data used by the contract (domain and every struct). Vectors with digest and a signature from a fixed test key.
4. Backup format "Quantbit Safe Backup v1": JSON with version, chain id, safe address, owner address, encrypted seed. Encryption: Argon2id (state the exact parameters: memory, iterations, parallelism, salt length) to derive a key from a user passphrase, then XChaCha20-Poly1305 (state nonce length). The passphrase only protects the local copy; it never derives the on-chain secret. Vectors: 3 backups with known passphrase and seed.
5. Storage-slot layout of QuantbitSafe as compiled (use forge inspect), so clients can read the chain head with eth_getStorageAt.
6. A sync script (scripts/sync-spec.sh) that copies abi/, deployments/ and spec/vectors/ into a target directory, for the web and desktop repos to use.
Add a CI check that regenerates vectors and fails if they change unexpectedly. Open a PR.
```

**Cek sebelum lanjut:** semua vector ter-commit; Anda paham format backup (ini yang akan dipegang pengguna).

---

### B4 — Website: section Value Layer, roadmap, whitepaper v1.1

**Tujuan:** website memberitahu apa yang sedang dibangun, **dengan status jujur**, sebelum dApp ada. Tidak ada tombol yang menjanjikan fitur yang belum jalan.

**Yang Anda siapkan:** whitepaper v1.1 (markdown). Saran isi perubahan: subbagian "Quantbit Safe" di §7.1, Robinhood Chain di §7.5, tabel §10 diperbarui. Anda bisa minta agent menyusun draft dulu (Prompt 1) lalu Anda edit.

**Prompt 1 (repo website, branch `feat/b4-whitepaper-v1-1`):**
```
Read AGENTS.md, docs/site-map.md, docs/value-layer-spec.md and docs/contract-changes.md.
Draft whitepaper v1.1 as docs/whitepaper-v1.1-draft.md based on the current whitepaper content in this repo:
- New subsection in section 7.1 "Quantbit Safe": an on-chain vault per user, receipt tokens that cannot be transferred, and a second authorisation factor from a hash chain generated from a random device seed. State clearly what it protects against and what it does not (for example: the emergency path after 180 days is authorised by the wallet key alone; on-chain signatures are set by the chain, not by Quantbit).
- Section 7.5 Networks: Robinhood Chain (Arbitrum Orbit L2, chain id 4663, testnet 46630) as the first settlement network.
- Section 10 status table: add Quantbit Safe (In development), web dApp (In development), Shield Wrap via relay (Specified), Prism Notes (Research). Do not mark anything Live that is not in a public build.
- Version line: Version 1.1, and a short changelog at the end.
Do not publish it on the site yet. Open a PR so I can edit the draft.
```

**Prompt 2 (repo website, branch `feat/b4-value-layer-section`, setelah draft Anda final):**
```
Read AGENTS.md, docs/site-map.md and docs/whitepaper-v1.1-draft.md (final version I edited).
1. Replace the whitepaper page content with v1.1, keeping the existing page design. Add the version and date at the top and the changelog at the bottom.
2. Add a home page section "Value layer" between the existing sections that fits the current narrative order (propose the position in the PR). Content: what Quantbit Safe is in three short points, the Robinhood Chain network, and a status list that reads its values from one data file shared with the roadmap section, so statuses cannot drift.
3. Update the roadmap section with the new items and statuses from the same data file.
4. Match the existing visual system exactly (Prism Lattice, fonts, spacing, motion with reduced-motion support). Reuse existing components before creating new ones.
5. No "Launch app" button yet. If you add a call to action, it links to the whitepaper section.
Run the build and lint. Attach screenshots of desktop and mobile widths to the PR.
```

**Cek sebelum lanjut:** preview Vercel dicek di desktop dan mobile; setiap klaim di section cocok dengan tabel status; tidak ada kata "secure"/"quantum-proof" tanpa penjelasan.

---

### B5 — dApp: fondasi `/app`

**Tujuan:** kerangka dApp di website: connect wallet, guard chain, baca status Safe. Belum ada transaksi.

**Prompt (repo website, branch `feat/b5-dapp-foundation`):**
```
Read AGENTS.md, docs/site-map.md and docs/value-layer-spec.md.
1. Run scripts/sync-spec.sh from quantbit-contracts (I will provide the path) to copy abi/, deployments/ and spec/vectors/ into src/value/generated/. Add a README in that folder saying it is generated.
2. Add wagmi + viem. Define Robinhood Chain Testnet (46630) and Robinhood Chain (4663) as custom chains with values taken from the official Robinhood Chain docs (link them in a comment). Only 46630 is enabled for now through a feature flag.
3. Wallet connection: use one connector library compatible with the existing stack (propose WalletConnect/Reown or RainbowKit in the PR with reasons; injected wallets must work without a WalletConnect project id).
4. RPC: a Next.js route handler /api/rpc that forwards JSON-RPC to the provider using a server-only env var, allows only the read methods the dApp needs plus eth_sendRawTransaction, limits request size, and never logs request bodies. The client uses this route, with the public Robinhood Chain RPC as fallback.
5. /app route (outside the marketing layout or with a minimal app shell in the same visual system): connect, wrong-network screen with a switch button, and a read-only Safe panel: has a Safe or not, Safe address, receipt-token balances for a configurable token list, OTP chain head from the storage slot in spec/.
6. All chain logic lives in src/value/ (pure TypeScript, unit tested with vitest against spec/vectors). Components only call hooks.
Add .env.example entries. Run build, lint and tests. Screenshots in the PR.
```

**Yang Anda kerjakan:** isi env var RPC di Vercel (Preview + Production).

**Cek sebelum lanjut:** buka preview, connect wallet, ganti network, lihat panel read-only; API key tidak muncul di bundle browser (cek di DevTools Network/Sources).

---

### B6 — dApp: operasi Safe

**Tujuan:** pengguna bisa membuat Safe, menyimpan backup, setor, transfer, tarik, dan recharge dari browser.

**Prompt (repo website, branch `feat/b6-dapp-safe-ops`):**
```
Read AGENTS.md, docs/value-layer-spec.md (OTP, commit hashes, backup format) and docs/contract-changes.md.
Implement in src/value/ (logic, tested against spec/vectors) and in /app (UI):
1. Create Safe: generate the 32-byte seed with crypto.getRandomValues, compute head = keccak^100(seed), call the factory. Before the transaction, force the user through backup: ask for a passphrase, produce a "Quantbit Safe Backup v1" file exactly as specified, require a download and a re-entry check. Store the encrypted backup in IndexedDB; keep the decrypted seed only in memory for the session.
2. Unlock: on return visits, decrypt with the passphrase. Import: load a backup file. Resync the OTP position from the on-chain head by scanning as the spec describes.
3. Deposit, transfer, withdraw, recharge using the commit then reveal flow from B2. Show the waiting period with a countdown based on chain time, not the local clock.
4. Transaction states exactly: Signed, Submitted, Included, Confirmed. Never show a transfer as complete before a confirmed receipt. Handle rejection, revert reasons, replaced and dropped transactions.
5. Never advance the stored OTP position until the transaction that used the proof is confirmed; on failure, resync from chain.
6. History: read the Safe's events with eth_getLogs from the deploy block in deployments/46630.json, paginated. No database.
7. Honest copy on every screen: the seed is the second factor; losing both the backup file and the passphrase means only the emergency path after 180 days, which needs the wallet key.
Unit tests for src/value, component tests for each state, and one end-to-end test against a local anvil node with the contracts deployed (document how to run it). Screenshots in the PR.
```

**Cek sebelum lanjut:** Anda sendiri melakukan alur lengkap di testnet (buat Safe → backup → setor token test → transfer ke wallet kedua → tarik → hapus data browser → import backup → lanjut transaksi). Semua status tampil benar.

---

### B7 — Desktop: modul `valueCore`

**Tujuan:** logika vault di Kotlin, menghasilkan byte identik dengan web.

**Prompt (`quantbit-desktop`, branch `feat/b7-value-core`):**
```
Read AGENTS.md (including the Value layer section) and docs/value-layer-spec.md.
1. Add a Gradle JVM module valueCore with no Compose dependency. Copy abi/, deployments/ and spec/vectors/ into valueCore/src/main/resources/generated via sync-spec.sh.
2. Implement with BouncyCastle (already a dependency) and OkHttp: Keccak-256; ABI encoding for the functions in abi/; EIP-712 hashing; secp256k1 keys and EIP-1559 transaction signing for chain 46630; the OTP chain; commit hashes; Quantbit Safe Backup v1 encrypt/decrypt (Argon2id + XChaCha20-Poly1305 exactly as specified).
3. Every function above must pass every vector in spec/vectors. Add a test that fails if a vector file is missing.
4. EVM key and OTP seed storage: seal with the existing DPAPI pattern (see DpapiIdentityStore), fail closed on corrupt data.
5. JSON-RPC client: eth_call, eth_getStorageAt, eth_getLogs, eth_estimateGas, eth_feeHistory, eth_getTransactionCount, eth_sendRawTransaction, receipt polling with timeouts. Cache nonce, fee estimate and a recent block reference with a timestamp so offline signing can show how fresh they are.
6. An integration test against a local anvil node (skipped unless an env var points to it): create Safe, deposit, transfer, withdraw.
Run ./gradlew check. Open a PR.
```

**Cek sebelum lanjut:** `./gradlew check` hijau; semua vector lolos; backup yang dibuat di web (B6) bisa didekripsi oleh test desktop.

---

### B8 — Desktop: layar Vault

**Tujuan:** pengguna desktop bisa memakai Safe yang sama dengan web.

**Prompt (`quantbit-desktop`, branch `feat/b8-vault-ui`):**
```
Read AGENTS.md and docs/value-layer-spec.md.
Add a Vault area to the desktop app using valueCore only (no chain logic in Compose code):
1. Import a Quantbit Safe Backup v1 file, or create a new Safe with the same forced-backup flow as the web dApp.
2. Panels: Safe address, balances, OTP proofs remaining, recharge, deposit, transfer (commit then reveal with countdown), withdraw, history from logs.
3. States: Signed, Submitted, Included, Confirmed, with the same rules as the web dApp. Only observed states are shown.
4. Follow the visual rules in AGENTS.md (Prism ground, fonts, 2 dp corners, 44 dp targets, reduced motion, accessible names). Copy goes in strings.xml.
5. Compose tests for every state; update docs/desktop-support-matrix.md.
Run ./gradlew check and the packaging task. Screenshots in the PR.
```

**Cek sebelum lanjut:** satu Safe dipakai bergantian dari web dan desktop tanpa error sinkron posisi OTP.

---

### B9 — Relay, Shield Wrap, Gateway

**Tujuan:** transaksi ditandatangani tanpa koneksi di desktop, dibawa via relay, disiarkan oleh gateway, dan receipt-nya kembali.

**Yang Anda siapkan:** akun Railway (atau VPS) dengan volume persisten; domain/subdomain untuk relay (mis. `relay.quantbit.sh`).

**Prompt 1 (`quantbit-relay`, branch `feat/b9-relay`):**
```
Read docs/QUANTBIT_AGENT_BATCH_GUIDE.md sections A and B9.
Set up a deployable Nostr-compatible relay for Quantbit:
1. Compare two open-source relays (for example strfry and nostr-rs-relay) for: NIP-17 gift-wrap support, NIP-42 auth, rate limiting, storage needs, Docker image size, licence. Recommend one in the PR.
2. Provide a Dockerfile and a Railway configuration with a persistent volume, plus a docker-compose file for local runs.
3. Configuration: accept only the event kinds Quantbit uses (list them from quantbit-desktop), size limits, rate limits per IP, retention period, no request-body logging.
4. docs/operations.md: deploy steps on Railway, backups of the volume, how to rotate settings, how to check health.
5. A smoke test script that publishes and reads a synthetic event against a given relay URL.
Do not deploy. Print the commands I should run. Open a PR.
```

**Yang Anda kerjakan:** deploy ke Railway sesuai `docs/operations.md`, arahkan domain, jalankan smoke test.

**Prompt 2 (`quantbit-desktop`, branch `feat/b9-shield-wrap-gateway`):**
```
Read AGENTS.md, docs/value-layer-spec.md and the whitepaper sections on Shield Wrap and gateways.
1. Spec first: add "Shield Wrap v0" to docs/value-layer-spec.md (in quantbit-contracts, via a separate PR I will merge) or locally in docs/shield-wrap-v0.md: inner layer (signed tx + memo sealed to the recipient), broadcast layer (raw signed tx sealed to the gateway), outer layer reusing the existing NIP-17 gift wrap. State clearly that the current suite is classical (NIP-44), not post-quantum.
2. Offline signing: let the user sign a Safe transaction with cached nonce, fee and block reference while offline; show how old the cache is; queue the wrapped envelope.
3. Relay transport: send queued envelopes when a relay is reachable; configurable relay URL list.
4. Gateway mode (opt-in setting): receive broadcast layers, submit with eth_sendRawTransaction, return a signed settlement receipt (tx hash, confirmations).
5. States for the sender and recipient: Signed, Wrapped, Accepted by relay, Broadcast, Confirmed. Relay acceptance is never shown as delivery.
6. Extend runPrivateRelayDemo into a demo with client A offline-signing and client B acting as gateway against a local anvil node.
Tests for every state. Run ./gradlew check. Open a PR.
```

**Cek sebelum lanjut:** demo dua klien berhasil di testnet memakai relay Railway; status di layar persis sesuai yang benar-benar terjadi.

---

### B10 — Prism Notes v0 (status Research)

**Tujuan:** pembayaran offline tatap muka dengan risiko terbatas, menggantikan voucher air budget.

**Prompt (`quantbit-contracts`, branch `feat/b10-prism-notes`):**
```
Read docs/value-layer-spec.md, the whitepaper Prism Notes section and docs/contract-changes.md item 4.
Design first, code second:
1. docs/prism-notes-v0.md: escrow funded from the Safe with a cap and an expiry; notes signed offline, numbered sequentially, bound to a recipient; offline verification by the recipient (signature, escrow certificate, cap, expiry, sequence); redemption; fraud proof when two notes share a sequence number (honest recipients first, cheater's remainder forfeited). Consider a note-signing key separate from the wallet key and explain the choice. List open questions.
2. Stop and wait for my approval of the design.
3. After approval: implement NoteEscrow with tests, fuzz tests for double-spend and cap, deploy scripts, vectors in spec/vectors for note signing and verification.
Open a PR at each stage.
```

Lalu dua prompt pendek di web dan desktop: "Implement Prism Notes v0 issuance and verification according to docs/prism-notes-v0.md and spec/vectors; QR transfer between devices; status Research shown in the UI."

**Cek sebelum lanjut:** test fraud proof hijau; batas kerugian maksimum terlihat jelas di layar penerima sebelum menerima note.

---

### B11 — Hardening, audit, rilis

**Tujuan:** siap diaudit dan rilis publik testnet.

**Prompt (`quantbit-contracts`, branch `chore/b11-audit-package`):**
```
Prepare an audit package in docs/audit/: scope (contract files and commit), architecture overview, threat model, list of known limitations, every design change with its reason (from docs/contract-changes.md), test and coverage report (forge coverage), deployed testnet addresses. Run slither and fix or document every finding. Do not change contract behaviour without a test and a note in contract-changes.md. Open a PR.
```

**Prompt (`quantbit-desktop`, branch `release/v0.3.0`):**
```
Prepare release v0.3.0-pilot: update version, release notes (only features present and tested, with their statuses), support matrix, README, runtime licence audit, packaging, SHA256SUMS. Follow docs/publication.md. Do not publish the release; give me the checklist and commands.
```

**Prompt (repo website, branch `feat/b11-launch-app`):**
```
Update the status data file to match what is actually released (desktop v0.3.0-pilot, web dApp on Robinhood Chain Testnet). Add an "Open app (testnet)" call to action to /app with a visible Testnet label. Add a download link for desktop v0.3.0-pilot with its checksum. Open a PR with screenshots.
```

**Yang Anda kerjakan:** kirim paket audit ke auditor; publikasi rilis; umumkan dengan copy yang sesuai status.

### B12 — Mainnet (hanya setelah audit selesai dan temuan ditutup)
Deploy ke Robinhood Chain mainnet (4663) dengan skrip yang sama, `deployments/4663.json`, aktifkan flag chain 4663 di web dan desktop, ubah status di whitepaper dan website. Prompt-nya pola yang sama dengan B2 Prompt 2 + B11 website.

---

## E. Checklist keamanan untuk Anda (bukan agent)

- Kunci deployer testnet berbeda dari kunci mainnet. Kunci mainnet tidak pernah ada di mesin agent.
- Review setiap PR yang menyentuh: `src/value/`, `valueCore`, kontrak, `/api/rpc`, format backup.
- Cek bundle web tidak berisi API key; cek repo tidak berisi `.env`.
- Jangan menghubungkan $QBIT ke Safe dalam copy atau tokenomics kecuali ada fungsi on-chain yang benar-benar dibangun dan diuji untuk itu.
- Klaim "post-quantum" untuk Value Layer hanya setelah suite hybrid Quantbit benar-benar dipakai di jalur tersebut.

## F. Urutan dan perkiraan

| Batch | Repo | Perkiraan |
|---|---|---|
| B0 | semua | 1–2 hari |
| B1 | contracts | 2–4 hari |
| B2 | contracts | 1–2 minggu |
| B3 | contracts | 3–5 hari |
| B4 | website | 3–5 hari |
| B5 | website | 3–5 hari |
| B6 | website | 1–2 minggu |
| B7 | desktop | 1–2 minggu |
| B8 | desktop | 1 minggu |
| B9 | relay + desktop | 2–3 minggu |
| B10 | semua | 3–4 minggu |
| B11 | semua | 1 minggu + waktu auditor |

B4 bisa dikerjakan paralel dengan B1–B3 (repo berbeda). B7 bisa mulai setelah B3 selesai, paralel dengan B5–B6.
