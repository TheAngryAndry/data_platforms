#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
result=$(mktemp)
trap 'rm -f "$result"' EXIT
bash scripts/beeline.sh --silent=true --showHeader=false --outputformat=tsv2 \
  -e 'SELECT sale_date, orders, quantity, revenue FROM hw5.daily_sales ORDER BY sale_date;' > "$result"
diff -u data/expected.tsv "$result"
cat "$result"
