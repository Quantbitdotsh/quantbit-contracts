// Generates the shared test vectors for the Quantbit value layer.
// Run: npm run gen:vectors        (writes spec/vectors)
//      npm run check:vectors      (fails if committed vectors differ)

import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { argon2id } from "hash-wasm";
import { xchacha20poly1305 } from "@noble/ciphers/chacha.js";
import { encodeAbiParameters, hashTypedData, keccak256, parseAbiParameters } from "viem";
import { privateKeyToAccount } from "viem/accounts";

const root = process.cwd();
const outDir = join(root, "spec", "vectors");
const check = process.argv.includes("--check");

const hex = (bytes) => `0x${Buffer.from(bytes).toString("hex")}`;
const b64 = (bytes) => Buffer.from(bytes).toString("base64");
const bytes = (value) => {
  const clean = value.startsWith("0x") ? value.slice(2) : value;
  return Uint8Array.from(Buffer.from(clean, "hex"));
};
const repeat = (byte, length) => new Uint8Array(length).fill(byte);

function fixedBytes(start, length) {
  return Uint8Array.from({ length }, (_, index) => (start + index) & 0xff);
}

// ── OTP chain ────────────────────────────────────────────────────────────────

function otpVector(name, seed) {
  const chain = [seed];
  for (let i = 1; i <= 100; i += 1) chain.push(keccak256(chain[i - 1]));
  return { name, seed: chain[0], H0: chain[0], H1: chain[1], H99: chain[99], H100: chain[100] };
}

const otp = {
  chainDepth: 100,
  note: "H0 = 32-byte seed; Hn = keccak256(Hn-1); head = H100; proofs are consumed H99 down to H1; H0 is reserved for recharge.",
  vectors: [1, 2, 3, 4, 5].map((n) =>
    otpVector(`seed-${n}`, keccak256(new TextEncoder().encode(`quantbit otp vector ${n}`))),
  ),
};

// ── Commit hashes ────────────────────────────────────────────────────────────

const PROOF = `0x${"11".repeat(32)}`;
const NEW_HEAD = `0x${"44".repeat(32)}`;
const TOKEN = `0x${"22".repeat(20)}`;
const RECIPIENT = `0x${"33".repeat(20)}`;
const AMOUNT = 1_000_000n;
const NONCE = 7n;

const action = (name, actionType, types, values) => {
  const hash = keccak256(encodeAbiParameters(parseAbiParameters(types), values));
  return {
    name,
    actionType,
    types: types.split(",").map((item) => item.trim()),
    values: values.map((item) =>
      typeof item === "bigint" && item <= BigInt(Number.MAX_SAFE_INTEGER) ? Number(item) : item,
    ),
    hash,
  };
};

const commitHashes = {
  note: "Hash formulas must match QuantbitSafe.depositHash/withdrawHash/transferHash/rechargeHash/fundAirBudgetHash/reclaimAirBudgetHash.",
  actions: {
    deposit: action("deposit", 1, "uint8, bytes32, address, uint256", [1, PROOF, TOKEN, AMOUNT]),
    withdraw: action("withdraw", 2, "uint8, bytes32, address, uint256", [2, PROOF, TOKEN, AMOUNT]),
    transfer: action("transfer", 3, "uint8, bytes32, uint256, address, address, uint256", [
      3,
      PROOF,
      NONCE,
      TOKEN,
      RECIPIENT,
      AMOUNT,
    ]),
    recharge: action("recharge", 4, "uint8, bytes32, bytes32", [4, PROOF, NEW_HEAD]),
    fundAirBudget: action("fundAirBudget", 5, "uint8, bytes32, address, uint256", [5, PROOF, TOKEN, AMOUNT]),
    reclaimAirBudget: action("reclaimAirBudget", 6, "uint8, bytes32, address", [6, PROOF, TOKEN]),
  },
};

// ── EIP-712 voucher ──────────────────────────────────────────────────────────

const TEST_PRIVATE_KEY = "0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d";
const account = privateKeyToAccount(TEST_PRIVATE_KEY);

const domain = { name: "QuantbitVoucher", version: "1", chainId: 46630 };
const types = {
  Voucher: [
    { name: "token", type: "address" },
    { name: "amount", type: "uint256" },
    { name: "recipient", type: "address" },
    { name: "deadline", type: "uint256" },
    { name: "nonce", type: "bytes32" },
    { name: "transferCodeHash", type: "bytes32" },
  ],
};

async function eip712Vector(index, message) {
  const signature = await account.signTypedData({ domain, types, primaryType: "Voucher", message });
  const digest = hashTypedData({ domain, types, primaryType: "Voucher", message });
  return { index, message, digest, signature };
}

const eip712 = {
  note: "Domain has no verifyingContract. The signer is a public test key; never use it on mainnet.",
  domain,
  types,
  primaryType: "Voucher",
  signer: account.address,
  privateKey: TEST_PRIVATE_KEY,
  vectors: [
    await eip712Vector(0, {
      token: TOKEN,
      amount: AMOUNT,
      recipient: RECIPIENT,
      deadline: 1_900_000_000n,
      nonce: `0x${"55".repeat(32)}`,
      transferCodeHash: `0x${"66".repeat(32)}`,
    }),
    await eip712Vector(1, {
      token: `0x${"77".repeat(20)}`,
      amount: 42n,
      recipient: `0x${"88".repeat(20)}`,
      deadline: 1_800_000_000n,
      nonce: `0x${"99".repeat(32)}`,
      transferCodeHash: `0x${"aa".repeat(32)}`,
    }),
  ],
};

// ── Backup format v1 ─────────────────────────────────────────────────────────

const kdfDefaults = {
  algorithm: "argon2id",
  memoryKiB: 65536,
  iterations: 3,
  parallelism: 1,
  saltLength: 16,
  keyLength: 32,
};
const cipherDefaults = { algorithm: "xchacha20-poly1305", nonceLength: 24, tagLength: 16 };

function aadFor(header) {
  return [
    "quantbit-safe-backup-v1",
    String(header.chainId),
    header.safe.toLowerCase(),
    header.owner.toLowerCase(),
    header.kdf.algorithm,
    String(header.kdf.memoryKiB),
    String(header.kdf.iterations),
    String(header.kdf.parallelism),
    header.kdf.salt,
    header.cipher.algorithm,
    header.cipher.nonce,
  ].join("\n");
}

async function backupVector(name, passphrase, seed, safe, owner, salt, nonce) {
  const kdf = { ...kdfDefaults, salt: b64(salt) };
  const cipher = { ...cipherDefaults, nonce: b64(nonce) };
  const header = { version: 1, type: "quantbit-safe-backup", chainId: 46630, safe, owner, kdf, cipher };

  const keyHex = await argon2id({
    password: passphrase.normalize("NFKC"),
    salt,
    parallelism: kdf.parallelism,
    iterations: kdf.iterations,
    memorySize: kdf.memoryKiB,
    hashLength: kdf.keyLength,
    outputType: "hex",
  });
  const key = bytes(keyHex);
  const aad = aadFor(header);
  const ciphertext = xchacha20poly1305(key, nonce, new TextEncoder().encode(aad)).encrypt(seed);

  return {
    name,
    passphrase,
    seed: hex(seed),
    header,
    derivedKey: hex(key),
    aad,
    ciphertext: b64(ciphertext),
    ciphertextHex: hex(ciphertext),
  };
}

const backupV1 = {
  format: "quantbit-safe-backup-v1",
  note: "Passphrase is UTF-8 NFKC. Argon2id output is 32 bytes. XChaCha20-Poly1305 uses a 24-byte nonce and appends a 16-byte tag. AAD is the exact UTF-8 string shown in each vector; addresses are lowercase.",
  kdf: kdfDefaults,
  cipher: cipherDefaults,
  aadTemplate:
    "quantbit-safe-backup-v1\\n{chainId}\\n{safe}\\n{owner}\\nargon2id\\n{memoryKiB}\\n{iterations}\\n{parallelism}\\n{saltBase64}\\nxchacha20-poly1305\\n{nonceBase64}",
  vectors: [
    await backupVector(
      "backup-1",
      "correct horse battery staple",
      fixedBytes(0, 32),
      `0x${"11".repeat(20)}`,
      `0x${"22".repeat(20)}`,
      fixedBytes(0, 16),
      fixedBytes(0x10, 24),
    ),
    await backupVector(
      "backup-2",
      "quantbit test passphrase",
      fixedBytes(0xe0, 32),
      `0x${"33".repeat(20)}`,
      `0x${"44".repeat(20)}`,
      fixedBytes(0x20, 16),
      fixedBytes(0x30, 24),
    ),
    await backupVector(
      "backup-3",
      "pässphrase-Ω-2026",
      fixedBytes(0x5a, 32),
      `0x${"55".repeat(20)}`,
      `0x${"66".repeat(20)}`,
      fixedBytes(0x40, 16),
      fixedBytes(0x50, 24),
    ),
  ],
};

// ── Storage layout ───────────────────────────────────────────────────────────

const storageLayout = JSON.parse(
  execFileSync("forge", ["inspect", "QuantbitSafe", "storageLayout", "--json"], { encoding: "utf8" }),
);
const storageSlots = storageLayout.storage.map(({ label, slot, offset, type }) => ({
  label,
  slot,
  offset,
  type: type.replace(/t_struct\(([^)]+)\)\d+_storage/, "t_struct($1)_storage"),
}));

const files = {
  "otp-chain.json": otp,
  "commit-hashes.json": commitHashes,
  "eip712.json": eip712,
  "backup-v1.json": backupV1,
  "storage-layout.json": {
    note: "Generated with forge inspect QuantbitSafe storageLayout. The OTP head is the private bytes32 at slot 1; read it with eth_getStorageAt(safe, 0x01).",
    contract: "QuantbitSafe",
    storage: storageSlots,
  },
};

mkdirSync(outDir, { recursive: true });
let failed = false;

for (const [name, value] of Object.entries(files)) {
  const content = `${JSON.stringify(value, (_, item) => (typeof item === "bigint" ? item.toString() : item), 2)}\n`;
  const target = join(outDir, name);
  if (check) {
    const current = existsSync(target) ? readFileSync(target, "utf8").replace(/\r\n/g, "\n") : "";
    if (current !== content) {
      console.error(`vector drift: ${target}`);
      failed = true;
    }
  } else {
    writeFileSync(target, content);
    console.log(`wrote ${target}`);
  }
}

if (check && failed) process.exit(1);
