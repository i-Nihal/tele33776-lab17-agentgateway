#!/usr/bin/env bash
# Hand-check one request's cost (Part 7.2 step 4).
# Usage: scripts/cost-calc.sh <input_tokens> <output_tokens> <input_price_per_1M> <output_price_per_1M>
# Example: scripts/cost-calc.sh 10234 187 0.40 1.20
set -euo pipefail
awk -v i="$1" -v o="$2" -v pi="$3" -v po="$4" 'BEGIN {
  ci = i * pi / 1000000; co = o * po / 1000000
  printf "input : %d tokens x %s USD / 1,000,000 = %.8f USD\n", i, pi, ci
  printf "output: %d tokens x %s USD / 1,000,000 = %.8f USD\n", o, po, co
  printf "total : %.8f USD\n", ci + co
}'
