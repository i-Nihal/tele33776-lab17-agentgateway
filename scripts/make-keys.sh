#!/usr/bin/env bash
# Create SESSION_KEY and the three raw virtual keys in .env (only if they are empty).
# Prints nothing secret. Run scripts/fill-hashes.sh afterwards.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -f .env ] || cp .env.example .env
setv() { # name value : set only if empty
  if grep -qE "^$1=.+" .env; then echo "$1 already set, kept"; return; fi
  if grep -qE "^$1=" .env; then sed -i "s|^$1=.*|$1=$2|" .env; else echo "$1=$2" >> .env; fi
  echo "$1 set"
}
setv SESSION_KEY "$(openssl rand -hex 32)"
setv GITHUB_MCP_PAT "placeholder-until-part-6"
setv AGW_CLAUDE_KEY "agw_claude-code_$(openssl rand -hex 16)"
setv AGW_PI_KEY "agw_pi_$(openssl rand -hex 16)"
setv AGW_MCP_KEY "agw_mcp_$(openssl rand -hex 16)"
chmod 600 .env
