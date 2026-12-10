// Exports ABIs and the deployment record after a successful broadcast.
// Usage: node script/export-deployment.mjs
// Reads the Foundry broadcast file, the chain and the deployed implementation. Never touches the private key.

import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const root = process.cwd();
const rpc = process.env.RPC_URL_46630 ?? "https://robinhood-sepolia-rpc.publicnode.com";
const contracts = ["QuantbitSafeFactory", "QuantbitSafe", "SafeReceiptToken"];

function run(command, args) {
  return execFileSync(command, args, { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] }).trim();
}

function asInt(value) {
  if (typeof value === "number") return value;
  if (typeof value === "string" && value.startsWith("0x")) return Number(BigInt(value));
  return Number(value);
}

const chainId = asInt(run("cast", ["chain-id", "--rpc-url", rpc]));
if (chainId !== 46630) {
  throw new Error(`expected chain 46630, got ${chainId}`);
}

const broadcastPath = join(root, "broadcast", "Deploy.s.sol", String(chainId), "run-latest.json");
if (!existsSync(broadcastPath)) {
  throw new Error(`missing broadcast file: ${broadcastPath}. Run script/deploy.sh first.`);
}
const broadcast = JSON.parse(readFileSync(broadcastPath, "utf8"));

const created = broadcast.transactions?.find(
  (tx) => tx.transactionType === "CREATE" && tx.contractName === "QuantbitSafeFactory",
);
if (!created || !created.contractAddress) {
  throw new Error("QuantbitSafeFactory deployment not found in the broadcast file");
}

const factory = created.contractAddress;
const implementation = run("cast", ["call", factory, "safeImplementation()(address)", "--rpc-url", rpc]);
const implementationCode = run("cast", ["code", implementation, "--rpc-url", rpc]);
if (implementationCode === "0x") {
  throw new Error(`no code at implementation ${implementation}`);
}

const config = JSON.parse(run("forge", ["config", "--json"]));
const gitCommit = run("git", ["rev-parse", "HEAD"]);
const forgeVersion = run("forge", ["--version"]).split("\n")[0];

mkdirSync(join(root, "abi"), { recursive: true });
for (const name of contracts) {
  const abi = JSON.parse(run("forge", ["inspect", name, "abi", "--json"]));
  writeFileSync(join(root, "abi", `${name}.json`), `${JSON.stringify(abi, null, 2)}\n`);
}

const receipt = broadcast.receipts?.find((item) => item.transactionHash === created.hash);
const deployment = {
  chainId,
  network: "Robinhood Chain Testnet",
  factory,
  implementation,
  deployBlock: asInt(created.blockNumber ?? receipt?.blockNumber),
  transactionHash: created.hash,
  deployer: created.from,
  compiler: {
    solc: config.solc,
    optimizer: config.optimizer,
    runs: config.optimizer_runs,
    evmVersion: config.evm_version,
  },
  forge: forgeVersion,
  gitCommit,
  deployedAt: new Date().toISOString(),
};

mkdirSync(join(root, "deployments"), { recursive: true });
writeFileSync(join(root, "deployments", `${chainId}.json`), `${JSON.stringify(deployment, null, 2)}\n`);

console.log(`factory:        ${factory}`);
console.log(`implementation: ${implementation}`);
console.log(`deploy block:   ${deployment.deployBlock}`);
console.log(`tx:             ${deployment.transactionHash}`);
console.log(`wrote abi/*.json and deployments/${chainId}.json`);
