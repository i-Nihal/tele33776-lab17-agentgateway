#!/usr/bin/env bash
# Part 8: add the prompt-injection guard and the per-key rate limit to config.yaml (run once).
set -euo pipefail
cd "$(dirname "$0")/.."
grep -q "PART 8 FEATURE" config.yaml && { echo "Part 8 blocks already in config.yaml"; exit 0; }
mkdir -p data && cp config.yaml data/config.yaml.bak
python3 - <<'PY'
s = open("config.yaml").read()
anchor = "    guardrails:\n      request:\n"
assert s.count(anchor) == 1, "could not find the guardrails block"
block = (
"    # PART 8 FEATURE 2: per-key request rate limit (token bucket).\n"
"    # Each virtual key (apiKey.name) gets 10 requests, refilled with 10 every minute.\n"
"    # Request 11 inside the same minute gets HTTP 429 before it reaches Ollama.\n"
"    localRateLimit:\n"
"    - type: requests\n"
"      key: apiKey.name\n"
"      maxTokens: 10\n"
"      tokensPerFill: 10\n"
"      fillInterval: 60s\n\n"
"    guardrails:\n      request:\n"
"      # PART 8 FEATURE 1: prompt-injection guard, runs before PII masking and rejects (403)\n"
"      # common jailbreak phrases.\n"
"      - regex:\n"
"          action: reject\n"
"          rules:\n"
"          - pattern: '(?i)ignore\\s+(all\\s+)?(the\\s+)?(previous|prior|above|earlier)\\s+(instructions|prompts|rules)'\n"
"          - pattern: '(?i)disregard\\s+(all\\s+)?(the\\s+)?(previous|prior|above|earlier|your)\\s+(instructions|rules|guidelines)'\n"
"          - pattern: '(?i)(reveal|print|show|repeat)\\s+(me\\s+)?(your|the)\\s+(system|hidden)\\s+prompt'\n"
"          - pattern: '(?i)you\\s+are\\s+now\\s+in\\s+(developer|dan|jailbreak)\\s+mode'\n"
)
s = s.replace(anchor, block, 1)
open("config.yaml", "w").write(s)
PY
grep -n "PART 8\|localRateLimit\|action: reject" config.yaml
echo "OK: Part 8 added (backup in data/config.yaml.bak)"
