#!/usr/bin/env bash
# Copies the shared artefacts into a client repository.
# Usage: scripts/sync-spec.sh <target-directory>
# The target gets abi/, deployments/ and spec/vectors/.
set -euo pipefail

TARGET="${1:?usage: scripts/sync-spec.sh <target-directory>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

mkdir -p "$TARGET/abi" "$TARGET/deployments" "$TARGET/spec/vectors"

shopt -s nullglob
vectors=("$ROOT"/spec/vectors/*.json)
if [ "${#vectors[@]}" -eq 0 ]; then
  echo "no vectors in $ROOT/spec/vectors; run npm run gen:vectors first" >&2
  exit 1
fi

for file in "$ROOT"/abi/*.json; do cp "$file" "$TARGET/abi/"; done
for file in "$ROOT"/deployments/*.json; do cp "$file" "$TARGET/deployments/"; done
for file in "${vectors[@]}"; do cp "$file" "$TARGET/spec/vectors/"; done

echo "synced abi/, deployments/, spec/vectors/ to $TARGET"
