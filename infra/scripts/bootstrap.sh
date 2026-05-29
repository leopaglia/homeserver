#!/bin/bash
# bootstrap.sh — bring up homeserver stacks on a fresh box.
# SAFE BY DEFAULT: this only acts on stacks you list, and refuses to run if .env is missing.
# It does NOT touch Unraid host settings — do those manually (see docs/runbook.md).

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
STACKS_DIR="${REPO_DIR}/infra/stacks"

# Stacks to bring up, in order. Edit this list.
STACKS=(
  # "envhaven"
  # "homeassistant"
)

echo "Repo:   ${REPO_DIR}"
echo "Stacks: ${STACKS_DIR}"

if [ ${#STACKS[@]} -eq 0 ]; then
  echo "No stacks listed in bootstrap.sh. Edit the STACKS=() array and re-run."
  exit 0
fi

for stack in "${STACKS[@]}"; do
  dir="${STACKS_DIR}/${stack}"
  echo "=== ${stack} ==="

  if [ ! -d "$dir" ]; then
    echo "  ! missing stack dir: $dir — skipping"
    continue
  fi

  # Enforce the no-secrets-in-git rule at runtime: require a real .env if an example exists.
  if [ -f "${dir}/.env.example" ] && [ ! -f "${dir}/.env" ]; then
    echo "  ! ${stack} needs a .env. Run: cp ${dir}/.env.example ${dir}/.env  then fill it in."
    echo "  ! skipping ${stack} until secrets are provided."
    continue
  fi

  echo "  bringing up ${stack}..."
  ( cd "$dir" && docker compose up -d )
  echo "  ${stack} up."
done

echo "Done. Remember: host settings + appdata restore are manual (see docs/runbook.md)."
