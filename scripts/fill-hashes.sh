#!/usr/bin/env bash
# Put the sha256 hashes of the raw keys in .env into config.yaml (replaces the TODO placeholders).
# The raw keys never go into config.yaml, only their hashes.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . ./.env; set +a
h() { printf %s "$1" | sha256sum | cut -d' ' -f1; }
: "${AGW_CLAUDE_KEY:?}" "${AGW_PI_KEY:?}" "${AGW_MCP_KEY:?}"
sed -i \
  -e "s/sha256:TODO_REPLACE_WITH_HASH_OF_CLAUDE_KEY/sha256:$(h "$AGW_CLAUDE_KEY")/" \
  -e "s/sha256:TODO_REPLACE_WITH_HASH_OF_PI_KEY/sha256:$(h "$AGW_PI_KEY")/" \
  -e "s/sha256:TODO_REPLACE_WITH_HASH_OF_MCP_KEY/sha256:$(h "$AGW_MCP_KEY")/" \
  config.yaml
grep -n "keyHash" config.yaml
grep -q TODO_REPLACE config.yaml && echo "WARNING: a TODO hash is still there" || echo "OK: all three hashes filled"
