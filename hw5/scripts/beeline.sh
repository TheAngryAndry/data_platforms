#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/env.sh
exec "$HIVE_HOME/bin/beeline" -u jdbc:hive2://127.0.0.1:10000/default -n team "$@"
