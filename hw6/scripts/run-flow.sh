#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/env.sh
mkdir -p runtime
exec 9>runtime/run.lock
flock -n 9 || { echo 'HW5 is already running' >&2; exit 1; }
export PREFECT_HOME="$PWD/runtime/prefect"
mkdir -p "$PREFECT_HOME"
export PREFECT_MEMO_STORE_PATH="$PREFECT_HOME/memo_store.toml"
export PREFECT_SERVER_EPHEMERAL_ENABLED=true
export PREFECT_SERVER_EPHEMERAL_STARTUP_TIMEOUT_SECONDS=90
export PREFECT_SERVER_ANALYTICS_ENABLED=false
# Use the local API and SQLite even when another Prefect profile is configured.
unset PREFECT_API_URL PREFECT_API_KEY
export PREFECT_PROFILES_PATH=/dev/null
export PREFECT_PROFILE=ephemeral
.venv/bin/python flow.py 2>&1 | tee "runtime/flow-$(date -u +%Y%m%dT%H%M%SZ).log"
