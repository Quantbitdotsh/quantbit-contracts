# Quantbit × Qryptum — Rencana Integrasi Value Layer

> Tujuan: memasukkan mekanisme on-chain Qryptum (vault, qToken, OTP chain, voucher offline, broadcaster) ke Quantbit sebagai implementasi **§7 Value Layer** whitepaper Quantbit.
> Dibuat dari pembacaan langsung: `Quantbitdotsh/quantbit-desktop` (v0.2.0-pilot) dan 7 repo `Qryptumorg` (lihat `QRYPTUM_RESEARCH_v2.md`).
> Taruh file ini di `docs/` repo dan rujuk dari `AGENTS.md` agar setiap sesi agent membacanya.

---

## 0. Jawaban singkat

**Mungkin, dan cocoknya bagus** — tapi bukan dengan "menyalin semua Qryptum". Whitepaper Quantbit sudah mendefinisikan Value Layer (Vault, Shield Wrap, Prism Notes, Gateway) yang statusnya masih *Specified*/*Research* dan **belum punya komponen on-chain**. Qryptum menyediakan persis bagian itu: kontrak vault yang sudah diuji di 6 versi. Jadi integrasinya adalah: **ambil kontraknya, port logika kliennya ke Kotlin, dan perbaiki bagian yang bertentangan dengan prinsip Quantbit.**

Yang membuatnya **tidak sesederhana copy-paste**:

| Hambatan | Penjelasan | Solusi |
|---|---|---|
| Beda platform | Klien Qryptum = React/TypeScript web. Quantbit = Kotlin native (Compose). | Kontrak dipakai hampir apa adanya; logika klien (~1.000 baris TS) di-port ke Kotlin. BouncyCastle yang sudah ada di Quantbit menyediakan keccak, secp256k1, Argon2. |
| Ketergantungan server | Qryptum menurunkan seed OTP di server (`POST /generate-h0`, PBKDF2 + `PROOF_SALT` rahasia). Ini melanggar prinsip Quantbit #1 (no accounts/server) dan #4 (offline first). | Seed OTP = **32 byte acak dibuat di device**, disegel DPAPI/Keystore seperti identity key. Bukan password 6 karakter. |
| Klaim berlebihan | Copy Qryptum mengklaim hal yang tidak sesuai kode (mis. "vault proof never touches any server", "front-running structurally impossible"). Prinsip #5 Quantbit dan `AGENTS.md` melarang klaim tanpa implementasi. | Jangan impor copy/marketing Qryptum. Tulis ulang dengan aturan "route truth". |
| Celah desain kontrak | Beberapa jalur di kontrak V6 belum sekuat ancaman yang diklaimnya sendiri (detail §3). | Perbaiki di fork Anda sebelum mainnet, lalu audit. |
| Railgun | SDK Railgun hanya JavaScript/WASM; tidak ada versi Kotlin. | Tunda. Jadikan fase opsional terakhir. |

**Lisensi:** Qryptum MIT → boleh dimasukkan ke proyek GPL-3.0 Quantbit, asalkan notice MIT dipertahankan di `THIRD_PARTY_NOTICES.md`/`NOTICE.md` (pola yang sama sudah Anda pakai untuk dependensi lain). Nama/merek "Qryptum", "QryptSafe", "$QRYPT" bukan bagian lisensi — gunakan nama Quantbit sendiri.

> Catatan: kalau maksud "menggabungkan" adalah **kerja sama dengan tim Qryptum** (bukan fork), itu jalur bisnis terpisah — hubungi mereka via x.com/qryptumorg atau t.me/qryptumorg. Rencana di bawah tetap berlaku untuk sisi teknis.

---

## 1. Pemetaan Qryptum → Quantbit

| Qryptum | Jadi apa di Quantbit | Bagian whitepaper | Sumber Qryptum |
|---|---|---|---|
| QryptSafe vault + factory (EIP-1167) | **Quantbit Safe** — vault on-chain milik Quantbit Vault | §7.1 | [`contracts-mainnet/contracts/QryptSafe.sol`](https://github.com/Qryptumorg/contracts/blob/main/contracts-mainnet/contracts/QryptSafe.sol), [`QryptSafeFactory.sol`](https://github.com/Qryptumorg/contracts/blob/main/contracts-mainnet/contracts/QryptSafeFactory.sol) |
| OTP hash chain (keccak) | Faktor otorisasi kedua berbasis hash (tahan kuantum), seed dari device | §7.1, §4.1 | [`app/src/lib/password.ts`](https://github.com/Qryptumorg/app/blob/main/src/lib/password.ts) |
| qToken (non-transferable) | Tanda terima saldo di Safe (nama baru, mis. `qb`+simbol) | §7.1 | [`ShieldToken.sol`](https://github.com/Qryptumorg/contracts/blob/main/contracts-mainnet/contracts/ShieldToken.sol) |
| Transfer commit-reveal | Transfer online dari Safe | §7.3 | `initTransfer` / `finalizeTransfer` |
| QryptAir (airBags + voucher EIP-712) | **Prism Notes v0** — escrow + note offline | §7.4 | `mintOffToken` / `claimAirVoucher`, repo [`qryptair`](https://github.com/Qryptumorg/qryptair) |
| QryptumSigner (server broadcaster) | **Gateway** — device mana pun yang online, bukan server pusat | §5.3, §7.2 | [`api/src/routes/shield.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/shield.ts) |
| QryptShield (Railgun) | Opsional: "private settlement" | §8.2 (on-chain privacy di luar cakupan) | [`app/src/lib/railgun.ts`](https://github.com/Qryptumorg/app/blob/main/src/lib/railgun.ts) |
| API indexer, WebSocket `/sync`, AI chat | **Tidak dipakai.** Quantbit pakai RPC langsung + relay sendiri. | — | [`api/src/routes/`](https://github.com/Qryptumorg/api/tree/main/src/routes) |
| `/generate-h0` (server PBKDF2) | **Dibuang.** Diganti seed lokal. | §2 prinsip 1 & 4 | [`api/src/routes/proof.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/proof.ts) |

---

## 2. Arsitektur target

```
quantbit-contracts (repo BARU, Solidity)
  QuantbitSafeFactory ─clone─► QuantbitSafe ─deploy─► SafeReceiptToken (per ERC-20)
                                     │
                                     └── NoteEscrow (Prism Notes, fase 5)

quantbit-desktop (repo ADA)
  desktopApp/                 ← UI Compose (tetap)
  valueCore/   (modul BARU, Kotlin murni, tanpa Compose)
     chain/     RPC JSON-RPC client, nonce/fee cache, receipt polling
     abi/       ABI encode/decode, EIP-712 hashing
     otp/       seed lokal, hash chain, posisi, resync dari storage slot
     safe/      operasi Safe: create, deposit, transfer, withdraw, recharge
     notes/     Prism Notes (fase 5)
     wrap/      Shield Wrap: amplop tx ditandatangani → relay/mesh (fase 4)

quantbit-android (repo ADA) ← pakai ulang valueCore setelah stabil (fase 6)
```

Aturan `AGENTS.md` Anda sudah mendukung ini: "Keep protocol logic separate from Compose code." `valueCore` adalah modul protokol; Compose hanya memanggilnya.

**Keputusan yang perlu Anda ambil sebelum fase 1** (rekomendasi saya dalam tanda kurung):
1. **Chain target pertama** — (Sepolia untuk semua pengembangan; mainnet diputuskan setelah audit. Ethereum L1 mahal untuk pembayaran kecil; L2 seperti Base/Arbitrum lebih masuk akal untuk "offline payment", dan kontrak EIP-1167 ini bisa di-deploy ke L2 tanpa ubahan.)
2. **Nama komponen** — (Quantbit Safe, receipt token `qb<SYMBOL>`, Prism Notes.)
3. **Lisensi repo kontrak** — (MIT, sama dengan upstream; aplikasi tetap GPL-3.0.)
4. **Framework kontrak** — (Foundry untuk test yang cepat dan fuzzing; atau tetap Hardhat jika ingin memakai ulang test JS Qryptum apa adanya.)

---

## 3. Perubahan wajib pada kontrak sebelum dipakai

Model ancaman Qryptum sendiri adalah "penyerang sudah punya private key". Dibaca terhadap model itu, kontrak V6 punya celah desain yang harus ditutup di fork Anda. Ini daftar perbaikan, bukan cara menyerang:

1. **Proof tidak terikat ke aksi.** Setiap proof OTP berlaku untuk fungsi mana pun. Begitu proof muncul di mempool publik, pemegang private key bisa memakainya lebih dulu di fungsi lain. **Perbaikan:** ikat proof ke aksi — mis. semua operasi yang memindahkan dana memakai pola commit-reveal di mana hash commit memuat proof + jenis aksi + parameter, dan reveal hanya sah untuk aksi itu. Tambahan: kirim transaksi via private submission (mis. Flashbots Protect), seperti yang Qryptum sendiri lakukan di hack contest.
2. **Dana voucher hanya dijaga ECDSA.** Setelah budget QryptAir terisi, klaim voucher cukup dengan tanda tangan owner — faktor OTP tidak ikut. **Perbaikan:** untuk Prism Notes, escrow punya cap, expiry, dan nomor urut; pertimbangkan kunci penanda-tangan note terpisah dari kunci wallet.
3. **`rechargeChain` tidak mengkonsumsi chain** dan memakai proof yang sama yang terlihat publik. **Perbaikan:** jadikan recharge dua langkah (commit-reveal) atau ikat ke proof khusus yang tidak pernah dipakai di tempat lain.
4. **`emergencyWithdraw` hanya butuh private key** setelah 180 hari. Itu sesuai desain (pemulihan), tapi tulis dengan jujur di UI dan whitepaper bahwa jalur ini adalah satu-faktor.
5. **Prism Notes butuh properti yang tidak ada di QryptAir:** nomor urut per note, bukti fraud (dua note bernomor sama = bukti), dan penerima bisa memverifikasi cap/expiry escrow secara offline.

Wajib: test untuk setiap perbaikan, fuzz test invariant (saldo konservasi), lalu **audit independen sebelum mainnet** — selaras dengan §11 whitepaper Anda.

---

## 4. Rencana bertahap

Setiap fase = beberapa sesi agent. Satu sesi = satu tugas kecil dengan kriteria selesai yang bisa diuji. Jangan pindah fase sebelum kriteria fase sebelumnya hijau.

### Fase 0 — Persiapan (1–2 hari)
- Buat repo `Quantbitdotsh/quantbit-contracts`.
- Salin file ini + `QRYPTUM_RESEARCH_v2.md` ke `docs/` di kedua repo.
- Tambahkan bagian "Value layer" ke `AGENTS.md` desktop (teks siap pakai di §6).
- Tulis `docs/value-layer-spec.md`: keputusan dari §2, daftar fungsi kontrak final, format seed OTP, status per kapabilitas.

**Selesai jika:** repo kontrak ada, spec ditinjau dan Anda setujui.

### Fase 1 — Kontrak (1–2 minggu)
1. Fork 3 kontrak mainnet Qryptum, ganti nama, pertahankan notice MIT.
2. Port test V6 Qryptum ([`test/QryptSafeV6.test.js`](https://github.com/Qryptumorg/contracts/blob/main/test/QryptSafeV6.test.js)) → harus hijau sebelum mengubah apa pun.
3. Terapkan perbaikan §3 satu per satu, masing-masing dengan test baru.
4. Fuzz/invariant test.
5. Deploy ke Sepolia, verifikasi di Etherscan, catat alamat di `docs/deployments.md`.

**Selesai jika:** semua test hijau, kontrak terverifikasi di Sepolia, tidak ada fungsi admin.

### Fase 2 — `valueCore` dasar di Kotlin (1–2 minggu)
1. Buat modul Gradle `valueCore` (JVM, tanpa Compose).
2. Keccak256, ABI encoding, EIP-712 — **diuji dengan test vector** (bandingkan dengan output viem/ethers yang Anda hasilkan sekali dari repo Qryptum).
3. Kunci EVM: secp256k1 via BouncyCastle, disegel DPAPI (pola `DpapiIdentityStore` yang sudah ada), fail-closed.
4. OTP chain: seed acak 32 byte → `H100 = keccak^100(seed)`; posisi tersimpan lokal; resync dari storage slot 1 kontrak (logika `syncChainPosition` di `password.ts`).
5. RPC client (OkHttp yang sudah ada): `eth_call`, `eth_getStorageAt`, `eth_sendRawTransaction`, receipt polling, fee/nonce cache dengan tanda kesegaran (§7.3 whitepaper).

**Selesai jika:** test vector cocok 100% dengan implementasi TS Qryptum; test integrasi terhadap Anvil/Hardhat lokal lolos (deploy → create Safe → deposit → withdraw).

### Fase 3 — UI Vault online di desktop (1–2 minggu)
- Layar baru: buat Safe, setor, transfer (commit-reveal, hitung mundur 10 menit), tarik, status chain OTP (sisa proof, recharge).
- Status transaksi mengikuti "route truth": *Signed → Submitted → Included → Confirmed*. Jangan tampilkan "terkirim" sebelum receipt.
- Backup seed OTP: tampilkan peringatan jelas bahwa seed ini adalah faktor kedua; arahkan ke recovery key (§4.3).

**Selesai jika:** alur lengkap berjalan di Sepolia dari aplikasi Windows; test Compose untuk tiap state.

### Fase 4 — Shield Wrap + Gateway via relay (2–3 minggu)
- Format amplop Shield Wrap v0 di atas NIP-17 gift wrap yang sudah ada: lapisan dalam (tx + memo ke penerima), lapisan broadcast (raw tx ke gateway).
- Mode gateway di desktop: terima amplop broadcast, kirim `eth_sendRawTransaction`, kirim balik receipt bertanda tangan.
- Alur offline nyata: tanda tangan tanpa koneksi dengan state chain cache → antre → dikirim saat relay tersedia.
- Catatan jujur: enkripsi saat ini masih suite klasik (NIP-44). Label PQ baru boleh dipakai setelah QPX hybrid selesai.

**Selesai jika:** dua klien demo (pola `runPrivateRelayDemo`) — A menandatangani offline, B bertindak sebagai gateway, transaksi terkonfirmasi di Sepolia, A menerima receipt.

### Fase 5 — Prism Notes v0 (3–4 minggu, status Research)
- Kontrak `NoteEscrow` (dari airBags/voucher Qryptum + perbaikan §3.2 & §3.5).
- Note ditandatangani offline, ditransfer via QR atau relay, diverifikasi offline oleh penerima, ditebus saat online.

**Selesai jika:** test fraud proof hijau; demo dua device dengan batas kerugian yang terlihat di UI penerima.

### Fase 6 — Android + mesh
- Ekstrak `valueCore` jadi library bersama, pakai di `quantbit-android`.
- Gateway via BLE mesh setelah mesh Quantbit selesai (status *Specified*).

### Fase 7 — Audit & mainnet
- Audit kontrak + `valueCore` oleh pihak independen. Publikasikan laporannya.
- Baru setelah itu: deploy mainnet/L2 dan ubah status di whitepaper menjadi *Live*.

### (Opsional) Fase 8 — Private settlement via Railgun
- Hanya jika benar dibutuhkan. Butuh runtime JS/WASM di dalam aplikasi atau layanan pendamping. Evaluasi ulang setelah fase 7.

---

## 5. Pembaruan proyek Quantbit di luar kode

| Item | Perubahan |
|---|---|
| Whitepaper v1.1 | Tambah subbagian "Quantbit Safe" di §7.1 (vault on-chain + OTP hash chain); perbarui tabel §10 per fase; tulis jujur bahwa enkripsi PQ dan Safe adalah dua lapisan berbeda. |
| `quantbit.sh` | Halaman/section Value Layer dengan status per kapabilitas (Live/In development/Specified/Research) — sama dengan tabel whitepaper, jangan lebih. |
| `THIRD_PARTY_NOTICES.md` | Notice MIT untuk kode turunan Qryptum. |
| Konten X/video | Hanya tampilkan fitur yang sudah ada di build publik. |

---

## 6. Cara kerja dengan AI agent (Claude Code dsb.)

### 6.1 Tambahan untuk `AGENTS.md` (copy-paste)

```markdown
## Value layer (Quantbit Safe)

- Spec: docs/value-layer-spec.md. Upstream reference: docs/QRYPTUM_RESEARCH_v2.md (Qryptum, MIT). Keep MIT notices for derived code in THIRD_PARTY_NOTICES.md. Do not use Qryptum names or branding in code, UI or copy.
- All value-layer protocol logic lives in the `valueCore` module. No Compose imports there.
- The OTP seed is 32 random bytes generated on the device and sealed like the identity key. Never derive it from a short password and never send it, or anything derived from it, to a server.
- No server is required for any value-layer operation. Talk to chains through JSON-RPC only.
- Every crypto primitive (keccak, ABI, EIP-712, secp256k1) must have test vectors checked against a reference implementation.
- Tests use Sepolia fixtures or a local Anvil/Hardhat node only. Never use mainnet keys, real funds or personal addresses.
- Transaction UI states: Signed, Submitted, Included, Confirmed. Never show a transfer as settled before a confirmed receipt.
- Do not claim post-quantum protection for the value layer until the hybrid suite is implemented and validated.
```

### 6.2 Aturan main sesi
1. **Satu sesi = satu tugas** dari daftar fase. Bukan "kerjakan fase 2".
2. **Test dulu.** Minta agent menulis test yang gagal, lalu implementasi.
3. **Minta ringkasan dan diff** di akhir sesi; Anda review sebelum commit.
4. **Jalankan `./gradlew :desktopApp:check`** (atau test kontrak) di akhir setiap sesi.
5. **Jangan beri agent private key asli.** Pakai akun Sepolia sekali pakai.

### 6.3 Contoh prompt

**Fase 1, sesi pertama:**
```
Read docs/value-layer-spec.md and docs/QRYPTUM_RESEARCH_v2.md section 4.
In this repo, set up Foundry. Copy the three Qryptum mainnet contracts
(QryptSafe.sol, QryptSafeFactory.sol, ShieldToken.sol from
github.com/Qryptumorg/contracts/tree/main/contracts-mainnet/contracts),
rename them to QuantbitSafe, QuantbitSafeFactory and SafeReceiptToken,
keep the MIT header and add the upstream notice to THIRD_PARTY_NOTICES.md.
Do not change any logic yet. Port the behaviour covered by Qryptum's
test/QryptSafeV6.test.js into Foundry tests and make them pass.
Report: files changed, test results, anything that did not port cleanly.
```

**Fase 2, sesi OTP:**
```
Read docs/value-layer-spec.md (OTP section) and AGENTS.md (Value layer).
In valueCore, implement otp/OtpChain.kt: generate a 32-byte seed with
SecureRandom, compute keccak^n, initial head = keccak^100(seed), track
position, and resync position from a given on-chain head by scanning
99..0. Use BouncyCastle Keccak-256. Write tests first, including vectors
that match Qryptum's computeChainHash in app/src/lib/password.ts for the
same input. No Compose imports, no network calls in this task.
```

**Fase 1, perbaikan desain (contoh untuk §3.1):**
```
Read docs/value-layer-spec.md section "Contract changes", item 1.
Change QuantbitSafe so that an OTP proof is only valid for the action it
was committed to. Write failing tests first that show a proof committed
for one action cannot be used for another action, then implement.
Keep all existing tests green. Explain the change in docs/contract-changes.md.
```

---

## 7. Perkiraan waktu (satu builder + AI agent)

| Fase | Perkiraan |
|---|---|
| 0 Persiapan | 1–2 hari |
| 1 Kontrak + perbaikan | 1–2 minggu |
| 2 valueCore | 1–2 minggu |
| 3 UI Vault online | 1–2 minggu |
| 4 Shield Wrap + gateway | 2–3 minggu |
| 5 Prism Notes v0 | 3–4 minggu |
| 6 Android/mesh | bergantung status mesh |
| 7 Audit | bergantung auditor |

Fase 0–3 (sekitar 4–6 minggu) sudah menghasilkan sesuatu yang nyata dan bisa didemokan: Quantbit Safe yang berjalan di aplikasi Windows di Sepolia.
