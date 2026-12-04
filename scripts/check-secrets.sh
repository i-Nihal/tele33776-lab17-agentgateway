#!/usr/bin/env bash
# Run before EVERY push and before you submit. Paste the output in the README "Secrets handling" section.
set -uo pipefail
cd "$(dirname "$0")/.."
echo "== 1. Whole git history scan (the handout's command)"
# The token prefixes are split in two on purpose so this file never matches its own search.
PATTERN="github""_pat_|gh""p_|agw_[a-z-]+_[0-9a-f]{32}"
git log --all -p | grep -nE "$PATTERN" || echo "clean"
echo "== 2. Files git tracks that must never be committed (expect nothing)"
git ls-files | grep -E '(^|/)\.env$|^data/|^logs/|\.db$|\.pem$|\.key$' || echo "none tracked"
echo "== 3. .gitignore covers .env, data/, logs/ (expect three ignored lines)"
mkdir -p data logs; touch data/.probe logs/.probe
git check-ignore -v .env data/.probe logs/.probe
rm -f data/.probe logs/.probe
echo "== 4. Staged changes about to be committed"
git status --short
