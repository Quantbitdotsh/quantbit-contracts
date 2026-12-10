# QRYPTUM — Deep Research & Build Spec (v2, full-source)

> Rekonstruksi menyeluruh dari seluruh kode sumber open-source Qryptum. Dibedah langsung dari 7 repo di `github.com/Qryptumorg` + bundle produksi di `qryptum.eth.limo`.
> Setiap bagian menyertakan **link sumber**. Lisensi semua repo: MIT.

**Sumber utama:**
- Org GitHub: https://github.com/Qryptumorg
- Live app (ENS→IPFS): https://qryptum.eth.limo
- Repo: [`contracts`](https://github.com/Qryptumorg/contracts) · [`app`](https://github.com/Qryptumorg/app) · [`api`](https://github.com/Qryptumorg/api) · [`docs`](https://github.com/Qryptumorg/docs) · [`site`](https://github.com/Qryptumorg/site) · [`hack`](https://github.com/Qryptumorg/hack) · [`qryptair`](https://github.com/Qryptumorg/qryptair)

---

## 1. Konsep

**Qryptum** = *security layer* di atas ERC-20 di Ethereum L1. Tagline: *"The Security Layer Beyond Your Private Key."* Masalah: kalau private key bocor, aset langsung bisa dikuras. Qryptum menambah **faktor kedua** — *vault proof* (OTP) kriptografis wajib di tiap operasi vault — sehingga private key saja tidak cukup.

Alur: user deploy **QryptSafe** (vault pribadi, 1 per wallet) via factory → shield token ERC-20 ke vault → terima **qToken** non-transferable (`qUSDC`). Token hanya bisa pindah lewat vault dengan OTP proof valid. Tiga mode transfer: **QryptSafe** (commit-reveal anti-MEV), **QryptShield** (Railgun ZK), **QryptAir** (voucher EIP-712 offline + QR). Properti: non-custodial, zero admin keys, immutable (tanpa proxy), post-quantum oriented (keccak256).

**Identitas & token:** Qryptum / `$QRYPT` (ERC-20, Ethereum, total supply 100,000,000, launch 20 April 2026 15:00 UTC).
- Token CA: `0xcbB8299b383C8FB98A7FCcb5F2f96B14A0E8B829` — https://etherscan.io/token/0xcbB8299b383C8FB98A7FCcb5F2f96B14A0E8B829
- Dexscreener: https://dexscreener.com/ethereum/0xf81da48c15d2f9a855c2751800792e2ab3bbcecd
- Socials: https://x.com/qryptumorg · https://t.me/qryptumorg

*Sumber: [`site/src/pages/LandingPage.tsx`](https://github.com/Qryptumorg/site/blob/main/src/pages/LandingPage.tsx), [`api/src/routes/chat.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/chat.ts) (system prompt "Ask Qryptum").*

---

## 2. Alamat On-Chain

**Mainnet V6** *(sumber: [`contracts/README.md`](https://github.com/Qryptumorg/contracts/blob/main/README.md) + bundle `/app`)*
| Kontrak | Alamat | Etherscan |
|---|---|---|
| QryptSafeFactory | `0xE3583f8cA00Edf89A00d9D8c46AE456487a4C56f` | https://etherscan.io/address/0xE3583f8cA00Edf89A00d9D8c46AE456487a4C56f#code |
| QryptSafe (impl) | `0x9E73602079fCbB918D22A7a8b57C2d99F5D701b4` | https://etherscan.io/address/0x9E73602079fCbB918D22A7a8b57C2d99F5D701b4#code |
| $QRYPT token | `0xcbB8299b383C8FB98A7FCcb5F2f96B14A0E8B829` | https://etherscan.io/token/0xcbB8299b383C8FB98A7FCcb5F2f96B14A0E8B829 |

**Sepolia** *(semua terverifikasi; sumber `contracts/README.md`, base link `https://sepolia.etherscan.io/address/<addr>#code`)*
| Ver | Factory | Impl |
|---|---|---|
| V6 | `0xeaa722e996888b662E71aBf63d08729c6B6802F4` | — |
| V5 | `0xB757fb0511A6d305370a20a0647C751D7E76D2ce` | `0x06e29f9309Afa42A3f5E5640717bd8db952F12ba` |
| V4 | `0x611Ba6F93fAeC0203eBee1c3e35d72C1e5ba560F` | `0x8E0c9350CdF384a208F6005A2F632f35FB4e413E` |
| V3 | `0xd05F4fb3f24C7bF0cb482123186CF797E42CF17A` | `0x5E398e1E0Ba28f9659013B1212f24b8B43d69393` |
| V2 | `0x26BAb8B6e88201ad4824ea1290a7C9c7b9B10fCf` | `0x675f70646713D4026612c673E644C61ae3aa7725` |
| V1 | `0x88E8eAFafc99E83e687BCAbD53F783a92e51F75c` | `0x6aA7d78f4c61DBD93e9cE5E0D5Be68eBc4E11001` |
| Sepolia USDC (test) | `0x1c7D4B196Cb0C7B01d743Fbc6116a902379C7238` | |

Factory selector: `createQryptSafe(bytes32) = 0x7db67f4c`. OTP chain head tersimpan di **storage slot 1** vault (slot 0=owner, 1=proofChainHead, 2=initialized, 3=lastActivityBlock).

---

## 3. Arsitektur & Repo

```
MONOREPO (7 repo terpisah, semua MIT)
├── contracts   → Solidity (factory + vault + qToken), Hardhat, test V1-V6
├── app         → dApp utama React+Vite (/app) — dashboard, 3 mode transfer
├── site        → landing marketing (/site) + halaman "Sepolia Verified"
├── docs        → dokumentasi React (/docs) multi-bahasa (en/ru/zh) + AI "Ask Qryptum"
├── hack        → hack-contest UI (/hack)
├── qryptair    → PWA offline (service worker) khusus QryptAir
└── api         → backend Express+TS di Railway (indexer, H0, broadcaster, AI)

HOSTING: tiap frontend build → GitHub Pages (base path /app, /docs, /site, …)
         → di-pin ke IPFS (Pinata) → ENS `qryptum.eth` → gateway `.eth.limo`.
         Deploy via GitHub Actions (workflow deploy.yml tiap repo).
```

Stack frontend: React + Vite + TypeScript, wagmi + viem, Reown AppKit (WalletConnect v2), ethers v6 (EIP-712), `@railgun-community/wallet`+`engine` (ZK, snarkjs groth16 di-bundle sbg `public/snarkjs.min.js`), state lokal IndexedDB (`localDb.ts`) + localStorage.

Stack backend: Express 5, TypeScript, Drizzle ORM + PostgreSQL (`pg`), `ws` (WebSocket sync), `@anthropic-ai/sdk` (AI docs), ethers v6. Build via esbuild (`build.mjs`), deploy Railway (`nixpacks.toml` / `Dockerfile`).

*Sumber: [`app/.github/workflows`](https://github.com/Qryptumorg/app/tree/main/.github/workflows), [`qryptair/.github/workflows/deploy.yml`](https://github.com/Qryptumorg/qryptair/blob/main/.github/workflows/deploy.yml), [`api/package.json`](https://github.com/Qryptumorg/api/blob/main/package.json), [`app/package.json`](https://github.com/Qryptumorg/app/blob/main/package.json).*

---

## 4. Smart Contracts — Mainnet (kanonik untuk clone 1:1)

Solidity 0.8.34, optimizer runs=999, EVM paris. OZ: IERC20, SafeERC20, ReentrancyGuard, ECDSA, Clones.
*Sumber: [`contracts/contracts-mainnet/contracts/`](https://github.com/Qryptumorg/contracts/tree/main/contracts-mainnet/contracts)*

### 4.1 QryptSafeFactory — [source](https://github.com/Qryptumorg/contracts/blob/main/contracts-mainnet/contracts/QryptSafeFactory.sol)
```solidity
contract QryptSafeFactory {
    address public immutable qryptSafeImpl;        // di-deploy di constructor
    mapping(address => address) private vaults;     // wallet → vault
    event QryptSafeCreated(address indexed owner, address indexed vault);
    constructor(){ qryptSafeImpl = address(new QryptSafe()); }
    function createQryptSafe(bytes32 initialChainHead) external returns (address vault){
        require(vaults[msg.sender]==address(0), "QryptSafe already exists for this wallet");
        require(initialChainHead!=bytes32(0),   "Invalid chain head");
        vault = qryptSafeImpl.clone();              // EIP-1167 (~45 byte)
        QryptSafe(vault).initialize(msg.sender, initialChainHead);
        vaults[msg.sender]=vault;
        emit QryptSafeCreated(msg.sender, vault);
    }
    function hasQryptSafe(address w) external view returns(bool){ return vaults[w]!=address(0); }
    function getQryptSafe(address w) external view returns(address){ return vaults[w]; }
}
```
Satu vault per wallet. Tanpa Ownable/Pausable/admin. Immutable.

### 4.2 QryptSafe (impl) — [source](https://github.com/Qryptumorg/contracts/blob/main/contracts-mainnet/contracts/QryptSafe.sol)
State: `owner`, `proofChainHead` (private, slot 1), `initialized`, `lastActivityBlock`. Konstanta: `EMERGENCY_DELAY_BLOCKS=1_296_000` (~180hr), `COMMIT_EXPIRY_SECONDS=600`, `MINIMUM_SHIELD_AMOUNT=1e6`. Mapping: `qTokens`, `inits` (commit), `usedVoucherNonces`, `airBags` (budget QryptAir per token).

**OTP chain** (jantung keamanan):
```solidity
function _consumeProof(bytes32 proof) internal {
    require(keccak256(abi.encodePacked(proof)) == proofChainHead, "Invalid vault proof");
    proofChainHead = proof;           // maju satu link
}
```
Fungsi publik (penamaan **mainnet**):
| Fungsi | Signature | Catatan |
|---|---|---|
| `initialize` | `(address owner, bytes32 initialChainHead)` | sekali |
| `Qrypt` (shield) | `(address token, uint256 amount, bytes32 proof)` onlyOwner | consume; `amount>=1e6`; safeTransferFrom; auto-deploy qToken; mint(owner) |
| `unQrypt` | `(address token, uint256 amount, bytes32 proof)` onlyOwner | burn + safeTransfer ke owner |
| `initTransfer` | `(bytes32 initHash)` onlyOwner | commit fase 1 |
| `finalizeTransfer` | `(address token,address to,uint256 amount,bytes32 proof,uint256 nonce)` onlyOwner | `initHash=keccak(proof,nonce,token,to,amount)`; cek ada+belum used+`block>init.block`+belum expired(600s); burn+safeTransfer(to) |
| `rechargeChain` | `(bytes32 newHead, bytes32 currentProof)` onlyOwner | isi ulang OTP tanpa redeploy |
| `mintOffToken` | `(address token,uint256 amount,bytes32 proof)` onlyOwner | shielded → airBags |
| `reclaimOffToken` | `(address token, bytes32 proof)` onlyOwner | airBags → shielded |
| `claimAirVoucher` | `(token,amount,recipient,deadline,nonce,transferCodeHash,bytes sig)` | **callable siapa saja**; verif EIP-712 (signer==owner), nonce, deadline, budget; safeTransfer |
| `enterRailgun` | `(token,amount,proof,railgunProxy,bytes shieldCalldata)` payable onlyOwner | burn; approve(proxy); proxy.call{value}; approve(proxy,0) — atomic |
| `emergencyWithdraw` | `(address[] tokens)` onlyOwner | setelah 180 hr idle, tanpa proof |
| views | `getQTokenAddress`, `getQryptedBalance`, `getAirBags`, `getEmergencyWithdrawAvailableBlock` | |

EIP-712 QryptAir (domain **tanpa** `verifyingContract`):
```
EIP712Domain(string name,string version,uint256 chainId)   name="QryptAir" version="1"
Voucher(address token,uint256 amount,address recipient,uint256 deadline,bytes32 nonce,bytes32 transferCodeHash)
transferCodeHash = keccak256(transferCode)    // secret kedua, dikirim terpisah dari QR
```

### 4.3 ShieldToken (qToken) — [source](https://github.com/Qryptumorg/contracts/blob/main/contracts-mainnet/contracts/ShieldToken.sol)
`transfer()/transferFrom()/approve()` selalu `revert`. Hanya `vault` boleh `mint`/`burn` (modifier `onlyVault`). Nama/simbol `"q"+underlying`, desimal ikut underlying. Terlihat di MetaMask, tak bisa dipindah.

---

## 5. Evolusi Kontrak V1→V6 (penamaan & keamanan)

Repo menyimpan **tiga set penamaan** (penting dipahami agar tidak tertukar):
- **Mainnet** ([`contracts-mainnet/`](https://github.com/Qryptumorg/contracts/tree/main/contracts-mainnet)): `Qrypt / unQrypt / initTransfer / finalizeTransfer / enterRailgun / mintOffToken / reclaimOffToken / claimAirVoucher`.
- **Sepolia V6** ([`contracts/PersonalQryptSafeV6.sol`](https://github.com/Qryptumorg/contracts/blob/main/contracts/PersonalQryptSafeV6.sol)): `Qrypt / unqrypt / initTransfer / finalizeTransfer / railgun / fundAirBags / reclaimAirBags / claimAirVoucher`.
- **Kanonik/legacy** ([`contracts/PersonalQryptSafe.sol`](https://github.com/Qryptumorg/contracts/blob/main/contracts/PersonalQryptSafe.sol)): `shield / unshield / commitTransfer / revealTransfer / unshieldToRailgun / fundAirBudget / reclaimAirBudget / redeemAirVoucher`.

Evolusi (sumber: [`contracts/README.md`](https://github.com/Qryptumorg/contracts/blob/main/README.md) + file `PersonalQryptSafeV{2..6}.sol`):
| Ver | Perubahan | Tests | Source |
|---|---|---|---|
| V1 | Genesis. EIP-1167. Factory **Ownable+Pausable** (risiko admin). Proof = string, hash on-chain. Bug: qToken hardcode 18 desimal. | 12 | [QryptSafe.sol / PersonalQryptSafe](https://github.com/Qryptumorg/contracts/blob/main/contracts/PersonalVault.sol) |
| V2 | **Pausable dihapus.** Nonce commit (anti-dup). SafeERC20. Ownable tetap (`setMinShieldAmount`). Fix desimal. | 23 | [QryptSafeV2.sol](https://github.com/Qryptumorg/contracts/blob/main/contracts/QryptSafeV2.sol) |
| V3 | **Ownable dihapus total.** Rename QryptSafe/PersonalQryptSafe. `rotateProof`/`changeVaultProof` + `metaTransfer` (ECDSA EIP-712, relayer-executable). | 26/36 | [PersonalQryptSafeV3.sol](https://github.com/Qryptumorg/contracts/blob/main/contracts/PersonalQryptSafeV3.sol) |
| V4 | 13 custom errors (hemat gas 30-40%). Metadata on-chain. Partial unshield. | 47 | [PersonalQryptSafeV4.sol](https://github.com/Qryptumorg/contracts/blob/main/contracts/PersonalQryptSafeV4.sol) |
| V5 | `string`→**bytes32 proofHash** (hash client-side). `railgun()` atomic. QryptAir EIP-712 voucher. `veilTransfer/unveilTransfer`. | 51 | [PersonalQryptSafeV5.sol](https://github.com/Qryptumorg/contracts/blob/main/contracts/PersonalQryptSafeV5.sol) |
| V6 | **OTP chain** (single-use, anti-replay). `airBags` isolation. `rechargeChain`. | 67 | [PersonalQryptSafeV6.sol](https://github.com/Qryptumorg/contracts/blob/main/contracts/PersonalQryptSafeV6.sol) |

Test suite & deploy scripts: [`contracts/test/`](https://github.com/Qryptumorg/contracts/tree/main/test) (`QryptSafeV{2..6}.test.js`), [`contracts/scripts/`](https://github.com/Qryptumorg/contracts/tree/main/scripts) (`deploy-verify-v{2..6}.js`, `test-v{3..6}-e2e.js`, hasil di `test-v{5,6}-results.json`).

---

## 6. OTP Chain — Kriptografi lengkap (reproduksi 1:1)

**Sumber: [`app/src/lib/password.ts`](https://github.com/Qryptumorg/app/blob/main/src/lib/password.ts) + [`api/src/routes/proof.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/proof.ts)**

1. **Format vault proof:** 6 char = 3 huruf + 3 digit (posisi bebas). `validatePasswordFormat()`.
2. **Derivasi H0 (server-side, PBKDF2):**
   ```
   saltStr = vaultAddress.toLowerCase() + PROOF_SALT      // PROOF_SALT = secret env Railway
   H0 = PBKDF2-HMAC-SHA256(vaultProof, saltStr, iterations=200_000, keylen=32)   // → bytes32
   ```
   PROOF_SALT tidak pernah sampai ke frontend (hanya di env Railway). Ini "pepper" agar brute-force 17.5M kombinasi jadi sangat mahal + tak bisa precompute tanpa secret. **Catatan:** docs/README mengklaim "server never receives raw vault proofs", tapi endpoint `/generate-h0` memang menerima `vaultProof` plaintext — perbedaan ini perlu diputuskan saat rebuild (bisa dipindah ke client-side penuh).
3. **Rantai (client):** `CHAIN_DEPTH=100`. `computeChainHash(H0,n)=keccak^n(H0)`.
   - `initialChainHead = H100 = keccak^100(H0)` → dikirim ke `createQryptSafe(H100)`.
   - Proof ke-n = `H{position}`, konsumsi **mundur**: pakai H99 dulu, lalu H98, … H1. **H0 disimpan hanya untuk `rechargeChain`** (bukan operasi normal).
4. **Verifikasi kontrak:** `keccak(proof)==proofChainHead` → head mundur ke `proof`. Single-use (lihat H97 di mempool tak ungkap H96 karena keccak satu arah).
5. **State posisi:** `localStorage["qryptum:chain:<wallet>:position"]` + mirror IndexedDB (`localDb.ts`). Fresh = 99.
6. **Auto-sync / recovery:** `peekNextProof(..., autoSync)` baca `proofChainHead` dari storage slot 1 kontrak (`getStorageAt(slot=1)`), lalu scan `H99..H0` cari `keccak(Hp)==head` → pulihkan posisi (untuk device baru / localStorage terhapus). Fungsi: `syncChainPosition()`, `readChainHeadFromContract()`.
7. **Commit hash V6:** `keccak(abi.encodePacked(proof, nonce, token, to, amount))` (`buildCommitHashV6`).
8. **Recharge:** saat posisi=0, `getRechargeProof` = H0, panggil `rechargeChain(newHead, H0)`.

Klaim post-quantum: keccak256 (SHA-3) → Grover hanya 2^256→2^128 (masih ≥ minimum NIST). ECDSA rentan Shor, tapi vault proof terpisah dari private key.

---

## 7. User Flow (per mode)

**Sumber: [`app/src/pages/`](https://github.com/Qryptumorg/app/tree/main/src) + [`app/src/hooks/useVault.ts`](https://github.com/Qryptumorg/app/blob/main/src/hooks/useVault.ts) + [`app/src/lib/abi.ts`](https://github.com/Qryptumorg/app/blob/main/src/lib/abi.ts)**

**Onboarding:** Connect (MetaMask/WC v2) → pilih vault proof 6 char → `generateInitialChainHead` (H100) → `createQryptSafe(H100)` (~$1.20 @0.5 gwei) → `initChainState` (posisi=99).

**Shield:** approve ERC-20 → `Qrypt(token,amount,proof)` → qToken 1:1 muncul, atomic.

**Transfer QryptSafe (commit-reveal):** hitung `initHash` → `initTransfer(initHash)` (fase 1, mempool cuma lihat hash) → tunggu ≥1 block → dalam 10 menit `finalizeTransfer(...)` → burn qToken sender, kirim ERC-20 asli ke recipient.

**Transfer QryptShield (Railgun):** pipeline 5 langkah (`app/src/lib/railgun.ts`): prepare engine + privacy wallet (mnemonic = `keccak(solidityPacked(['address','bytes32'],[wallet,secret]))`) → `enterRailgun` burn qToken + deposit pool → build privacy index / tunggu POI (mainnet 5–90 mnt) → generate ZK unshield proof di browser → relay via broadcaster `QryptumSigner` (`POST /api/shield/broadcast`). Link sender↔recipient terputus.

**Transfer QryptAir (offline, PWA [`qryptair`](https://github.com/Qryptumorg/qryptair)):** `fundAirBags/mintOffToken` isi budget → sign EIP-712 Voucher **offline** (set transferCode) → encode QR. Kirim QR + transferCode via kanal terpisah. Penerima scan → masukkan transferCode → `claimAirVoucher(...)` broadcast sendiri. qryptair adalah PWA dengan service worker (`public/air-sw.js`) agar jalan offline.

**Exit/Recovery:** `unQrypt` (partial OK) · `emergencyWithdraw` (setelah 180 hr idle, tanpa proof).

---

## 8. Backend API (Railway) — endpoint & secret

**Sumber: [`api/src/routes/`](https://github.com/Qryptumorg/api/tree/main/src/routes), [`api/src/app.ts`](https://github.com/Qryptumorg/api/blob/main/src/app.ts), [`api/README.md`](https://github.com/Qryptumorg/api/blob/main/README.md)** · Base: `https://qryptum-api.up.railway.app/api` (CORS `*`).

| Endpoint | File | Fungsi |
|---|---|---|
| `GET /health` | `health.ts` | `{status:ok, db:connected}` ping DB |
| `POST /generate-h0` | [`proof.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/proof.ts) | PBKDF2 H0 (lihat §6) |
| `GET/POST /vaults`, `/vaults/:addr` | `vaults.ts` | index vault (Drizzle/Postgres) |
| `GET/POST /transactions(/:addr)` | `transactions.ts` | riwayat tx (50 terbaru) |
| `GET /portfolio/:addr?chainId` | `portfolio.ts` | saldo token |
| `POST /shield/broadcast` | [`shield.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/shield.ts) | relay unshield Railgun (lihat bawah) |
| `GET /shield/broadcaster-address` | `shield.ts` | alamat QryptumSigner |
| `.../railgun-pending/...` | `railgunPending.ts` | state deposit pending |
| `GET /rpc/:chainId` | `rpc.ts` | proxy RPC |
| `GET /config` | `config.ts` | `{wcProjectId}` (WalletConnect) |
| `POST /chat` | [`chat.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/chat.ts) | AI "Ask Qryptum" (Anthropic SDK) |
| `.../verify`, `/contest` | `verify.ts`, [`contest.ts`](https://github.com/Qryptumorg/api/blob/main/src/routes/contest.ts) | verifikasi kontrak + hack contest |
| WebSocket `/sync?address=` | [`lib/sync-ws.ts`](https://github.com/Qryptumorg/api/blob/main/src/lib/sync-ws.ts) | relay pesan antar device (room per alamat) |

**Broadcaster `shield.ts`:** signer `QRYPTUM_SIGNER_PK` mengirim unshield TX (gas gratis utk user). Whitelist ketat alamat Railgun proxy/relayAdapt (mainnet/arbitrum/sepolia/polygon/bnb) — tx ke alamat lain ditolak 403. Rate limit 5/menit/IP. RPC: dRPC (`DRPC_API_KEY`) → fallback llamarpc.

**Hack contest `contest.ts`:** memakai fork `PersonalQryptSafeExperiment` (bytecode inline) di mana **`unqrypt` TIDAK `onlyOwner`** — OTP proof jadi satu-satunya auth, dan menerima param recipient. Broadcast via **Flashbots Protect** (`rpc.flashbots.net/fast`) agar proof tak terlihat di mempool publik. Secret: `DEPLOYER_PRIVATE_KEY`, `QRYPTUM_SIGNER_PK`, `ADMIN_TOKEN`, `ETHERSCAN_API_KEY`.

**Env (`api/.env.example`):** `PORT`, `DATABASE_URL` (Postgres), `SESSION_SECRET`, `PROOF_SALT`. Tambahan (dari kode): `WALLETCONNECT_PROJECT_ID`, `DRPC_API_KEY`, `MAINNET_RPC_URL`, `DRPC_SEPOLIA_URL`, `QRYPTUM_SIGNER_PK`, `DEPLOYER_PRIVATE_KEY`, `ADMIN_TOKEN`, `ETHERSCAN_API_KEY`, `ANTHROPIC_API_KEY`, `CONTEST_VAULT_ADDRESS`.

DB: Drizzle ORM + Postgres (`lib/db.ts`, schema `vaults`/`transactions`). Build esbuild (`build.mjs`), deploy Railway (`nixpacks.toml`/`Dockerfile`).

---

## 9. Tokenomics ($QRYPT)

**Sumber: [`docs/src/pages/`](https://github.com/Qryptumorg/docs/tree/main/src/pages) (Tokenomics) + bundle `/docs`**
- Qryptum · **QRYPT** · ERC-20 · Ethereum Mainnet · total **100,000,000** · launch 20 Apr 2026 15:00 UTC.
- Distribusi: **78%** Uniswap Liquidity (protocol-owned, no presale/whitelist, tradeable hari-1) · **5%** Core Team & Dev · **7%** Ecosystem & Grants · **5%** Early Contributors · **5%** Reserve & Treasury.

---

## 10. Roadmap

**Sumber: [`docs/src/pages/roadmap/Phase{1..5}.tsx`](https://github.com/Qryptumorg/docs/tree/main/src/pages/roadmap)**
- **Phase 1 — Foundation (COMPLETE):** QryptSafe 6 versi, 270 tests, live mainnet. Dual-factor, qToken, QryptAir, QryptShield (Railgun), broadcaster `broadcaster.qryptum.eth`, docs di IPFS/ENS.
- **Phase 2 — Intelligence & Offline (NEXT):** AI assistant di UI + QryptOffline (sign tanpa internet, voucher single-use anti-replay, 3-mode toggle).
- **Phase 3 — Chain Expansion:** deploy L2 (Arbitrum/Base/Optimism) via EIP-1167 yang sama; native ETH shielding (tanpa WETH); LST/LP token; gasless meta-tx (gas dipotong dari shielded balance); QryptAir v2 batch multi-recipient.
- **Phase 4 — Post-Quantum Hardening:** ganti ECDSA wallet sig & broadcaster dengan skema post-quantum; audit pihak ketiga; migration path V6→PQ.
- **Phase 5 — Qrypt Chain:** blockchain khusus privasi; $QRYPT gas token (deflasioner, burn per-tx); auto-bridge ERC-20; private swap ZK-shielded AMM; community broadcaster (stake $QRYPT); two-factor di level konsensus.

---

## 11. Checklist Build (reproduksi penuh)

**Kontrak** — fork [`contracts-mainnet/`](https://github.com/Qryptumorg/contracts/tree/main/contracts-mainnet): deploy factory (impl auto di constructor), verifikasi Etherscan MIT (`scripts/verify-mit.js`), jalankan test E2E pola V6 (10 grup). Hardhat 0.8.34 runs=999.

**Frontend** (`app`): wagmi+viem+Reown AppKit (chain 1 & 11155111), modul OTP (`password.ts`), Railgun SDK + snarkjs, QryptAir PWA terpisah (`qryptair` repo, service worker), i18n en/ru/zh (`translations.ts`), build Vite `BASE_PATH=/app/`.

**Backend** (`api`): Express+TS, Drizzle+Postgres, route `generate-h0` (PBKDF2+PROOF_SALT), indexer vaults/transactions/portfolio, broadcaster Railgun (whitelist + Flashbots + QRYPTUM_SIGNER_PK), WebSocket `/sync`, AI chat (Anthropic). Deploy Railway.

**Infra:** tiap repo → GitHub Pages (base path) → IPFS (Pinata) → ENS `nama.eth` → `.eth.limo`. Token di Uniswap sbg protocol-owned liquidity.

---

## 12. Keputusan penting saat rebuild

1. **`/generate-h0` server-side** bikin keamanan OTP bergantung pada `PROOF_SALT` di server. Kalau server mati, user tak bisa menurunkan proof baru. Pertimbangkan derivasi H0 **100% client-side** (argon2id/PBKDF2 di browser dengan salt = vaultAddr + user-salt) agar benar-benar trustless.
2. **Vault proof 6 char (17.5M keyspace)** hanya aman karena pepper + biaya gas. Naikkan panjang/entropi untuk produk sendiri.
3. **Broadcaster = titik sentral** (`QRYPTUM_SIGNER_PK`, rate-limit 5/mnt). Phase 5 menjanjikan desentralisasi; untuk MVP, hati-hati biaya gas signer.
4. **Branding `Qryptum/$QRYPT` + domain** milik proyek asli (© wei-zuan, MIT di [`LICENSE`](https://github.com/Qryptumorg/contracts/blob/main/LICENSE)). Kontrak boleh di-fork; pakai nama, token, dan ENS sendiri.
5. **Railgun ketersediaan**: Sepolia pool bisa kosong; mainnet POI 5–90 menit → UX butuh status jelas.

---

### Lampiran — index file sumber per topik
- Kontrak mainnet: `contracts/contracts-mainnet/contracts/{QryptSafe,QryptSafeFactory,ShieldToken}.sol`
- Kontrak versi: `contracts/contracts/PersonalQryptSafe{,,V2,V3,V4,V5,V6}.sol` + `QryptSafeV{2..6}.sol`
- OTP klien: `app/src/lib/password.ts`, `app/src/lib/localDb.ts`
- ABI klien: `app/src/lib/abi.ts`; wallet: `app/src/lib/wagmi.ts`, `appkit.ts`; railgun: `app/src/lib/railgun.ts`
- Backend: `api/src/routes/{proof,shield,contest,chat,vaults,transactions,portfolio,rpc,config,verify,railgunPending,health}.ts`, `api/src/lib/{db,sync-ws,qtoken-autoverify}.ts`
- Docs konten: `docs/src/pages/{introduction,security,contracts,roadmap}/*.tsx`
- Landing: `site/src/pages/*.tsx`
