// Reference check for "Quantbit Safe Backup v1": derives the key, rebuilds the AAD,
// decrypts each vector and compares the seed. Clients must reproduce this result.
// Run: npm run verify:backups

import { readFileSync } from "node:fs";
import { argon2id } from "hash-wasm";
import { xchacha20poly1305 } from "@noble/ciphers/chacha.js";

const file = JSON.parse(readFileSync("spec/vectors/backup-v1.json", "utf8"));
const fromBase64 = (value) => Uint8Array.from(Buffer.from(value, "base64"));
const fromHex = (value) => Uint8Array.from(Buffer.from(value.replace(/^0x/, ""), "hex"));
const equal = (a, b) => a.length === b.length && a.every((byte, index) => byte === b[index]);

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

for (const vector of file.vectors) {
  const { header } = vector;

  if (aadFor(header) !== vector.aad) {
    throw new Error(`${vector.name}: AAD does not match the documented header`);
  }

  const keyHex = await argon2id({
    password: vector.passphrase.normalize("NFKC"),
    salt: fromBase64(header.kdf.salt),
    parallelism: header.kdf.parallelism,
    iterations: header.kdf.iterations,
    memorySize: header.kdf.memoryKiB,
    hashLength: header.kdf.keyLength,
    outputType: "hex",
  });

  if (`0x${keyHex}` !== vector.derivedKey) {
    throw new Error(`${vector.name}: derived key does not match the vector`);
  }

  const plaintext = xchacha20poly1305(
    fromHex(keyHex),
    fromBase64(header.cipher.nonce),
    new TextEncoder().encode(vector.aad),
  ).decrypt(fromBase64(vector.ciphertext));

  if (!equal(plaintext, fromHex(vector.seed))) {
    throw new Error(`${vector.name}: decrypted seed does not match`);
  }
}

console.log(`${file.vectors.length} backup vectors verified`);
