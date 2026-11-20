#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/env.sh
mkdir -p runtime
exec 9>runtime/run.lock
flock -n 9 || { echo 'HW5 is already running' >&2; exit 1; }
"$HADOOP_HOME/bin/hdfs" dfs -mkdir -p /user/team/hw5/input
"$HADOOP_HOME/bin/hdfs" dfs -put -f data/sales.csv /user/team/hw5/input/sales.csv
"$HADOOP_HOME/bin/hdfs" dfs -ls /user/team/hw5/input/sales.csv
